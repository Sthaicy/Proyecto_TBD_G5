const el = id => document.getElementById(id);
const formato = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
const fechaVisible = fecha => fecha?.replace('T', ' ').slice(0, 16);
const paginaTamano = 100;
const intervaloAlertasMs = 5000;
const intervaloDashboardMs = 60000;

const perfiles = {
  administrador: {
    nombre: 'Administrador',
    paneles: ['dashboard', 'cargas', 'inventario', 'estaciones', 'vehiculos', 'propietarios', 'alertas',
      'reportes', 'auditoria', 'accesos_web', 'reglas', 'precios', 'directorio'],
    resumen: 'Supervisa los abastecimientos y el seguimiento de alertas.',
  },
  operador: { nombre: 'Operador de estación', paneles: ['despacho', 'consulta-vehiculo', 'consulta-propietario', 'cargas'] },
  analista: {
    nombre: 'Analista',
    paneles: ['dashboard'],
    resumen: 'Consulta volúmenes, patrones de consumo e indicadores por estación.',
  },
  supervisor: {
    nombre: 'Auditor / fiscalizador',
    paneles: ['alertas', 'dashboard', 'cargas', 'accesos_web'],
    resumen: 'Consulta los indicadores para priorizar la revisión de alertas.',
  },
};
const transiciones = {
  PENDIENTE: ['EN_REVISION', 'CONFIRMADA', 'DESCARTADA'],
  EN_REVISION: ['CONFIRMADA', 'DESCARTADA'],
  CONFIRMADA: ['ATENDIDA', 'EN_REVISION'],
  DESCARTADA: ['EN_REVISION'],
  ATENDIDA: ['EN_REVISION'],
};
const etiquetas = {
  EN_REVISION: 'En revisión', PENDIENTE: 'Pendiente', CONFIRMADA: 'Confirmada',
  DESCARTADA: 'Descartada', ATENDIDA: 'Atendida', ALTO: 'Alto', MEDIO: 'Medio', BAJO: 'Bajo',
  DESPACHADA: 'Despachada', NO_DESPACHADA: 'Sin despacho', POR_CONFIRMAR: 'Por confirmar',
  ACTIVO: 'Activo', INACTIVO: 'Inactivo', BLOQUEADO: 'Bloqueado',
  ACTIVA: 'Activa', INACTIVA: 'Inactiva', VIGENTE: 'Vigente', PROGRAMADA: 'Programada',
  VENCIDA: 'Vencida', BAJA: 'Baja', MEDIA: 'Media', ALTA: 'Alta', CRITICA: 'Crítica',
  SIN_TITULARIDAD_VIGENTE: 'Sin titularidad vigente',
  LOGIN_SUCCESS: 'Inicio exitoso', LOGIN_FAILURE: 'Inicio fallido', LOGOUT: 'Cierre de sesión',
};
const tonos = {
  PENDIENTE: 'pending', POR_CONFIRMAR: 'pending', EN_REVISION: 'medium', MEDIO: 'medium', ALTO: 'high',
  CONFIRMADA: 'confirmed', ATENDIDA: 'confirmed', DESPACHADA: 'confirmed',
  ACTIVO: 'active', INACTIVO: 'inactive', DESCARTADA: 'inactive',
  ACTIVA: 'active', INACTIVA: 'inactive', VIGENTE: 'active', PROGRAMADA: 'pending',
  VENCIDA: 'inactive', BAJA: 'active', MEDIA: 'medium', ALTA: 'high', CRITICA: 'high',
  LOGIN_SUCCESS: 'confirmed', LOGIN_FAILURE: 'high', LOGOUT: 'neutral',
};
let usuarioActivo, panelActivo, alertaAbierta;
let consultaCargas = { q: '', campo: 'todos', offset: 0 };
let listaAlertas = [], offsetAlertas = 0, listaNoEvaluables = [], offsetNoEvaluables = 0;
let offsetDirectorio = 0;
let consultaUsuarios = {}, consultaAlertas = {};
let solicitudCargas = 0, solicitudAlertas = 0, solicitudDetalle = 0, solicitudDirectorio = 0,
  solicitudNoEvaluables = 0;
let proximoDashboard = 0;

const puedeRevisar = () => ['supervisor', 'administrador'].includes(usuarioActivo?.rol);

function mensaje(texto = '', error = false) {
  el('mensaje').textContent = texto;
  el('mensaje').dataset.error = String(error);
}

async function api(path, options = {}) {
  let response;
  try {
    response = await fetch('/api/' + path, {
      credentials: 'same-origin', ...options,
      headers: { 'Content-Type': 'application/json', 'X-Requested-With': 'fuel-app', ...options.headers },
    });
  } catch {
    options.signal?.throwIfAborted();
    throw new Error('No se pudo conectar con el servidor de la aplicación.');
  }
  const data = await response.json().catch(() => null);
  options.signal?.throwIfAborted();
  if (!response.ok) {
    if (response.status === 401) cerrarVista();
    const error = new Error(typeof data?.detail === 'string' ? data.detail : 'No se pudo completar la solicitud. Comprueba los datos e inténtalo de nuevo.');
    error.status = response.status;
    throw error;
  }
  return data;
}

function insignia(valor) {
  const badge = document.createElement('span');
  badge.className = 'badge';
  badge.dataset.tone = tonos[valor] ?? 'neutral';
  badge.textContent = etiquetas[valor] ?? valor ?? '—';
  return badge;
}

const paginasTabla = new Map();

function tabla(id, columnas, filas, vacio = 'Sin registros para mostrar.', abrir = null) {
  const destino = el(id);
  const desplazamiento = destino.querySelector?.('.table-wrap')?.scrollLeft ?? 0;
  const wrapper = document.createElement('div');
  wrapper.className = 'table-wrap';
  wrapper.tabIndex = 0;
  wrapper.setAttribute('aria-label', 'Tabla de ' + columnas.slice(0, 2).join(' y ').toLowerCase());
  const table = document.createElement('table');
  const head = table.createTHead().insertRow();
  const body = table.createTBody();
  const ordenadas = filas.map((fila, indice) => ({ fila, indice }));
  const collation = new Intl.Collator('es-BO', { numeric: true, sensitivity: 'base' });
  const tamano = 10;
  const firma = String(filas[0]?.[0] instanceof Node ? filas[0][0].textContent : filas[0]?.[0]);
  const anteriorEstado = paginasTabla.get(id);
  let pagina = anteriorEstado?.firma === firma ? anteriorEstado.pagina : 0;
  pagina = Math.min(pagina, Math.max(0, Math.floor((filas.length - 1) / tamano)));
  const controles = document.createElement('nav');
  controles.className = 'pagination table-pagination';
  controles.setAttribute('aria-label', 'Páginas de la tabla');
  const info = document.createElement('span'); info.setAttribute('aria-live', 'polite');
  let navegando = false;
  const cambiar = async delta => {
    if (navegando) return;
    const destinoPagina = pagina + delta;
    if (destinoPagina >= 0 && destinoPagina * tamano < filas.length) {
      pagina = destinoPagina; mostrar(); return;
    }
    const remoto = estadoTabla.remoto;
    if (!remoto || !(delta > 0 ? remoto.siguiente : remoto.anterior)) return;
    navegando = true; mostrar();
    const sesion = usuarioActivo;
    try {
      await remoto.cargar(delta);
      if (usuarioActivo !== sesion) return;
      const nuevo = paginasTabla.get(id);
      if (nuevo && nuevo !== estadoTabla) nuevo.ir(delta < 0 ? Infinity : remoto.acumulada ? pagina + 1 : 0);
    } catch (error) { mensaje(error.message, true); }
    finally { navegando = false; mostrar(); }
  };
  const anterior = botonAdmin('Anterior', () => cambiar(-1));
  const siguiente = botonAdmin('Siguiente', () => cambiar(1));
  controles.append(anterior, info, siguiente);
  let orden, ascendente;
  const anteriorOrden = anteriorEstado?.orden;
  const anteriorAscendente = anteriorEstado?.ascendente;
  const mostrar = () => {
    estadoTabla.pagina = pagina;
    const remoto = estadoTabla.remoto;
    anterior.disabled = navegando || (pagina === 0 && !remoto?.anterior);
    siguiente.disabled = navegando || ((pagina + 1) * tamano >= filas.length && !remoto?.siguiente);
    const inicio = (remoto?.acumulada ? 0 : remoto?.offset ?? 0) + pagina * tamano;
    info.textContent = filas.length ? `Registros ${inicio + 1}–${inicio + Math.min(tamano, filas.length - pagina * tamano)}` : 'Sin registros';
    controles.hidden = filas.length <= tamano && !remoto?.anterior && !remoto?.siguiente;
    body.replaceChildren();
    for (const { fila, indice } of ordenadas.slice(pagina * tamano, (pagina + 1) * tamano)) {
      const tr = body.insertRow();
      const abrirFila = () => {
        if (abrir) return abrir(indice);
        abrirFicha('Detalle de la fila', Object.fromEntries(columnas.map((columna, i) => [columna, fila[i]])));
      };
      tr.className = 'table-row-detail';
      tr.onclick = event => {
        if (!event.target.closest('button,a,input,select,textarea') && !window.getSelection()?.toString()) {
          tr.querySelector('.table-link')?.focus();
          abrirFila();
        }
      };
      for (const [i, value] of fila.entries()) {
        const cell = tr.insertCell();
        if (i === 0 && !(value instanceof Node)) {
          const link = botonAdmin(String(value ?? '—'), abrirFila);
          link.className = 'table-link';
          link.setAttribute('aria-label', `Ver detalle de la fila ${String(value ?? indice + 1)}`);
          cell.append(link);
        } else {
          cell.append(value instanceof Node ? value : String(value ?? '—'));
        }
      }
    }
  };
  for (const [indice, text] of columnas.entries()) {
    const th = document.createElement('th');
    th.scope = 'col';
    if (['Acción', 'Acciones'].includes(text)) {
      th.textContent = text;
    } else {
      const button = botonAdmin(text, () => {
        ascendente = orden === indice ? !ascendente : true;
        orden = indice;
        estadoTabla.orden = orden; estadoTabla.ascendente = ascendente;
        for (const header of head.cells) header.removeAttribute('aria-sort');
        th.setAttribute('aria-sort', ascendente ? 'ascending' : 'descending');
        ordenadas.sort((a, b) => {
          const izquierda = a.fila[indice];
          const derecha = b.fila[indice];
          const texto = v => v instanceof Node ? v.textContent : String(v ?? '');
          const orden = typeof izquierda === 'number' && typeof derecha === 'number'
            ? izquierda - derecha : collation.compare(texto(izquierda), texto(derecha));
          return (ascendente ? 1 : -1) * orden || a.indice - b.indice;
        });
        pagina = 0;
        mostrar();
      });
      button.className = 'table-sort';
      th.append(button);
    }
    head.append(th);
  }
  const estadoTabla = { pagina, firma, remoto: null, actualizar: mostrar,
    ir: destino => { pagina = Math.max(0, Math.min(destino, Math.max(0, Math.floor((filas.length - 1) / tamano)))); mostrar(); } };
  paginasTabla.set(id, estadoTabla);
  if (anteriorOrden !== undefined && anteriorOrden < head.cells.length) {
    head.cells[anteriorOrden].children[0]?.onclick();
    if (!anteriorAscendente) head.cells[anteriorOrden].children[0]?.onclick();
    pagina = Math.min(anteriorEstado.pagina, Math.max(0, Math.floor((filas.length - 1) / tamano)));
  }
  mostrar();
  wrapper.append(table);
  if (!filas.length) {
    const aviso = document.createElement('p'); aviso.className = 'empty'; aviso.textContent = vacio;
    destino.replaceChildren(aviso, controles);
  } else destino.replaceChildren(wrapper, controles);
  wrapper.scrollLeft = desplazamiento;
}

function paginacion(id, offset, cantidad, cargar, acumulada = false) {
  const estado = paginasTabla.get(id);
  if (!estado) return;
  estado.remoto = { offset, anterior: !acumulada && offset > 0,
    siguiente: cantidad === paginaTamano, cargar, acumulada };
  estado.actualizar();
}

function cerrarDetalle() {
  solicitudDetalle++;
  alertaAbierta = null;
  if (el('detalle').open) el('detalle').close();
  el('revision').reset();
}

function cerrarVista() {
  territorio.limpiar();
  indicadoresEstaciones.limpiar();
  usuarioActivo = null;
  panelActivo = null;
  limpiarDespacho();
  el('aplicacion').hidden = true;
  el('acceso').hidden = false;
  cerrarDetalle();
  if (el('detalle-fila').open) el('detalle-fila').close();
  el('login').reset();
}

async function mostrarPanel(panel, enfocar = false) {
  const permitido = perfiles[usuarioActivo?.rol]?.paneles.includes(panel);
  if (!permitido) return;
  panelActivo = panel;
  mensaje();
  for (const button of document.querySelectorAll('[data-panel]')) {
    const nombre = button.dataset.panel;
    const activo = nombre === panel;
    button.hidden = !perfiles[usuarioActivo.rol].paneles.includes(nombre);
    button.setAttribute('aria-current', activo ? 'page' : 'false');
    el(nombre).hidden = !activo;
  }
  if (enfocar) el(panel).querySelector('h1').focus();
  await cargarPanel();
}

async function cargarCargas(consulta = consultaCargas) {
  const solicitud = ++solicitudCargas;
  const sesion = usuarioActivo;
  const vigente = () => solicitud === solicitudCargas && sesion === usuarioActivo;
  const estado = el('estado-busqueda');
  const lista = el('lista-cargas');
  estado.dataset.error = 'false';
  estado.textContent = consulta.q ? 'Buscando abastecimientos…' : 'Cargando abastecimientos…';
  lista.setAttribute('aria-busy', 'true');
  try {
    const datos = await api(`cargas?${new URLSearchParams(consulta)}`, { signal: AbortSignal.timeout(20000) });
    if (!vigente()) return;
    if (!Array.isArray(datos)) throw new Error('El servidor devolvió una respuesta inesperada.');
    consultaCargas = consulta;
    if (sesion.rol === 'operador') {
      tabla('lista-cargas', ['Fecha (Bolivia)', 'ID', 'Placa', 'Propietario registrado', 'CI', 'Combustible',
        'Tarifa', 'Cantidad', 'Monto (Bs)', 'Surtidor', 'Estado', 'Despacho'],
        datos.map(c => [fechaVisible(c.fecha), c.id, c.placa, c.propietario, c.ci, c.combustible,
          c.tarifa, String(c.cantidad) + ' ' + c.unidad, c.monto_bs, c.surtidor, insignia(c.estado), insignia(c.despacho)]),
        'No hay abastecimientos para mostrar.', i => abrirFicha('Abastecimiento ' + datos[i].id, datos[i]));
    } else tabla('lista-cargas', ['Fecha (Bolivia)', 'ID', 'Placa', 'Categoría', 'Combustible', 'Cantidad', 'Monto (Bs)',
      'Estación', 'Surtidor', 'Operador', 'Propietario registrado', 'Estado', 'Despacho'],
      datos.map(c => [fechaVisible(c.fecha), c.id, c.placa, c.categoria, c.combustible,
        `${formato.format(c.cantidad)} ${c.unidad}`, c.monto_bs, c.estacion, c.surtidor,
        c.trabajador || c.actor, c.propietario, insignia(c.estado), insignia(c.despacho)]),
      'No hay abastecimientos para mostrar.',
      i => abrirFicha(`Abastecimiento ${datos[i].id} · ${datos[i].placa}`, datos[i]));
    paginacion('lista-cargas', consulta.offset, datos.length, delta => cargarCargas({ ...consulta, offset: consulta.offset + delta * paginaTamano }));
    estado.textContent = datos.length ? `${datos.length} ${datos.length === 1 ? 'resultado' : 'resultados'} en esta página.` : '';
  } catch (error) {
    if (!vigente()) return;
    estado.dataset.error = 'true';
    estado.textContent = error.name === 'TimeoutError'
      ? 'La búsqueda tardó demasiado. Comprueba el túnel y vuelve a intentarlo.'
      : error.message;
  } finally {
    if (vigente()) lista.setAttribute('aria-busy', 'false');
  }
}

async function cargarAlertas(agregar = false, consulta = consultaAlertas, automatico = false) {
  const solicitud = ++solicitudAlertas;
  const sesion = usuarioActivo;
  const offset = agregar ? offsetAlertas + paginaTamano : 0;
  const parametros = new URLSearchParams({ ...consulta, offset });
  const datos = await api(`alertas?${parametros}`);
  if (solicitud !== solicitudAlertas || sesion !== usuarioActivo) return;
  offsetAlertas = offset;
  consultaAlertas = consulta;
  if (!agregar && !automatico) cerrarDetalle();
  listaAlertas = agregar ? listaAlertas.concat(datos) : datos;
  tabla('lista-alertas', ['Fecha (Bolivia)', 'ID', 'Tipo', 'Nivel', 'Estado', 'Placa', 'Estación', 'Departamento', 'Municipio', 'Analista', 'Responsable', 'Días transcurridos'],
    listaAlertas.map(a => [fechaVisible(a.fecha), a.id, a.tipo, insignia(a.nivel), insignia(a.estado),
      a.placa, a.estacion, a.departamento, a.municipio, a.revisor, a.responsable, a.dias]), undefined, i => mostrarDetalle(listaAlertas[i]));
  paginacion('lista-alertas', 0, datos.length, () => cargarAlertas(true), true);
  await cargarNoEvaluables(false, automatico);
}

async function cargarNoEvaluables(agregar = false, automatico = false) {
  const solicitud = ++solicitudNoEvaluables;
  const sesion = usuarioActivo;
  const offset = agregar ? offsetNoEvaluables : 0;
  // En un refresco, conserva las páginas que el usuario ya abrió.
  const limite = automatico ? Math.max(paginaTamano, offsetNoEvaluables) : paginaTamano;
  const resultados = [];
  for (let inicio = offset; inicio < offset + limite; inicio += paginaTamano) {
    const pagina = await api(`alertas/no-evaluables?offset=${inicio}`);
    resultados.push(...pagina);
    if (pagina.length < paginaTamano) break;
  }
  if (solicitud !== solicitudNoEvaluables || sesion !== usuarioActivo) return;
  listaNoEvaluables = agregar ? listaNoEvaluables.concat(resultados) : resultados;
  offsetNoEvaluables = offset + resultados.length;
  tabla('lista-no-evaluables', ['Fecha (Bolivia)', 'Operación', 'Regla', 'Tipo', 'Placa', 'Estación', 'Motivo'],
    listaNoEvaluables.map(r => [fechaVisible(r.fecha), r.operacion, r.regla, r.tipo, r.placa, r.estacion, r.motivo]),
    'No hay reglas no evaluables para mostrar.');
  paginacion('lista-no-evaluables', 0, resultados.length % paginaTamano === 0 && resultados.length ? paginaTamano : resultados.length % paginaTamano, () => cargarNoEvaluables(true), true);
}

async function mostrarDetalle(alerta) {
  const solicitud = ++solicitudDetalle;
  const sesion = usuarioActivo;
  alertaAbierta = alerta.id;
  el('titulo-alerta').textContent = `Alerta ${alerta.id} · ${etiquetas[alerta.estado] ?? alerta.estado}`;
  el('evidencia').replaceChildren(fichaDetalle(alerta));
  el('error-alerta').textContent = '';
  el('historial').textContent = 'Cargando historial…';
  el('revision').reset();
  el('asignacion-responsable').hidden = !puedeRevisar();
  el('responsable-alerta').replaceChildren(new Option('Sin responsable', ''));
  el('responsable-alerta').value = '';
  const permitidas = transiciones[alerta.estado] ?? [];
  el('revision').hidden = !puedeRevisar() || !permitidas.length;
  el('decision').replaceChildren(...permitidas.map(estado => new Option(etiquetas[estado] ?? estado, estado)));
  if (!el('detalle').open) el('detalle').showModal();
  el('titulo-alerta').focus();
  const vigente = () => solicitud === solicitudDetalle && sesion === usuarioActivo && el('detalle').open;
  try {
    if (puedeRevisar()) {
      const responsables = await api('alertas/responsables');
      if (!vigente()) return;
      const select = el('responsable-alerta');
      select.replaceChildren(new Option('Sin responsable', ''),
        ...responsables.map(r => new Option(r.username, String(r.id_usuario))));
      select.value = alerta.id_responsable === null || alerta.id_responsable === undefined
        ? '' : String(alerta.id_responsable);
    }
    el('operaciones-alerta').textContent = 'Cargando operaciones…';
    let evidenciaOffset = 0;
    let evidenciaFilas = [];
    const cargarEvidencia = async () => {
      const operaciones = await api(`alertas/${alerta.id}/operaciones?offset=${evidenciaOffset}`);
      if (!vigente()) return;
      evidenciaFilas = evidenciaFilas.concat(operaciones);
      tabla('operaciones-alerta', ['ID', 'Fecha', 'Placa', 'Estación', 'Cantidad', 'Unidad'],
        evidenciaFilas.map(o => [o.id, fechaVisible(o.fecha), o.placa, o.estacion, formato.format(o.cantidad), o.unidad]));
      evidenciaOffset += operaciones.length;
      paginacion('operaciones-alerta', 0, operaciones.length, cargarEvidencia, true);
    };
    await cargarEvidencia();
    const historial = await api(`alertas/${alerta.id}/historial`);
    if (vigente()) tabla('historial', ['Fecha (Bolivia)', 'Usuario', 'Estado', 'Observación'],
      historial.map(h => [fechaVisible(h.fecha), h.actor, insignia(h.estado), h.nota]),
      'Sin cambios de estado registrados.', i => {
        const h = historial[i];
        abrirFicha('Detalle de la revisión', { fecha: h.fecha, usuario: h.actor, estado: h.estado, nota: h.nota });
      });
  } catch (error) {
    if (vigente()) el('historial').textContent = error.message;
  }
}

// Compensate only a synchronous render: never restore an old scroll position
// after a network wait, when the reader may already have moved somewhere else.
function conservarLectura(actualizar) {
  if (panelActivo !== 'dashboard') return actualizar();
  const limite = Math.max(0, document.querySelector('.top')?.getBoundingClientRect().bottom ?? 0) + 12;
  const candidatos = [...document.querySelectorAll('#dashboard .card, #dashboard [id]')]
    .filter(n => n.getClientRects().length && n.getBoundingClientRect().bottom > limite);
  const ancla = candidatos.filter(n => n.getBoundingClientRect().top <= limite).sort((a,b) => b.getBoundingClientRect().top - a.getBoundingClientRect().top)[0] || candidatos[0];
  const arriba = ancla?.getBoundingClientRect().top;
  actualizar();
  if (ancla?.isConnected && ancla.getClientRects().length) {
    const cambio = ancla.getBoundingClientRect().top - arriba;
    if (Math.abs(cambio) > 1) window.scrollBy({top: cambio, behavior: 'instant'});
  }
}

async function cargarDashboard() {
  proximoDashboard = Date.now() + intervaloDashboardMs;
  await Promise.all([cargarHistorico(), territorio.cargar(), indicadoresEstaciones.cargar()]);
}

let historicoSesion, historicoFirma, historicoVersion = 0;
async function cargarHistorico() {
  const solicitud = ++historicoVersion;
  const sesion = usuarioActivo;
  const datos = await api('dashboard');
  if (solicitud !== historicoVersion || sesion !== usuarioActivo || panelActivo !== 'dashboard') return;
  const firma = JSON.stringify(datos);
  if (sesion === historicoSesion && firma === historicoFirma) return;
  conservarLectura(() => {
    const dia = fecha => fecha ? fecha.slice(0,10).split('-').reverse().join('/') : '—';
    const periodo = datos.periodo;
    el('historico-periodo').textContent = periodo?.desde && periodo?.hasta
      ? `Todo el historial nacional. Abastecimientos registrados del ${dia(periodo.desde)} al ${dia(periodo.hasta)} (Bolivia). Las alertas y reglas incluyen todo su historial. Estos bloques no usan los filtros superiores.`
      : 'Todo el historial nacional. Sin abastecimientos despachados registrados.';
    el('propietarios-periodo').textContent = 'Cada fila indica primera y última carga, operaciones y promedio por día calendario entre ambas fechas. Un volumen alto requiere revisar vehículos, fechas y operaciones; por sí solo no demuestra una irregularidad.';
    tabla('por-tipo', ['Tipo', 'Nivel', 'Estado', 'Alertas'],
      datos.tipos.map(([tipo, nivel, estado, total]) => [tipo, insignia(nivel), insignia(estado), total]));
    tabla('por-propietario', ['Propietario', 'Vehículos abastecidos', 'Categorías de vehículos', 'Volumen acumulado', 'Unidad', 'Operaciones', 'Primera carga', 'Última carga', 'Promedio diario (unidad/día)'],
      datos.propietarios.map(([nombre, vehiculos, volumen, unidad, operaciones, primera, ultima, categorias]) => {
        const dias = primera && ultima ? Math.round((Date.parse(ultima.slice(0,10)) - Date.parse(primera.slice(0,10))) / 86400000) + 1 : 0;
        return [nombre, vehiculos, categorias || 'Sin categoría registrada', volumen, unidad, operaciones ?? '—', dia(primera), dia(ultima), dias ? Number((volumen / dias).toFixed(2)) : '—'];
      }));
    tabla('por-regla', ['Regla', 'Alertas', 'Operaciones distintas'], datos.reglas);
    renderizarGraficas(datos);
  });
  historicoSesion = sesion; historicoFirma = firma;
}

function mostrarEstadoCuenta(texto = '', error = false) {
  const estado = el('estado-cuenta');
  estado.textContent = texto;
  estado.dataset.error = String(error);
}

function accionEstadoCuenta(fila) {
  const id = Number(fila.id_usuario);
  if (!Number.isSafeInteger(id) || id <= 0) return '—';
  if (id === Number(usuarioActivo.id)) return 'Tu cuenta';
  if (!['ACTIVO', 'INACTIVO'].includes(fila.estado)) return '—';

  const activar = fila.estado === 'INACTIVO';
  const estado = activar ? 'ACTIVO' : 'INACTIVO';
  const accion = activar ? 'Activar' : 'Desactivar';
  const boton = document.createElement('button');
  boton.type = 'button';
  boton.textContent = accion;
  boton.setAttribute('aria-label', `${accion} cuenta de ${fila.usuario}`);
  if (!activar) boton.className = 'desactivar-cuenta';

  boton.onclick = async () => {
    const detalle = activar ? '' : ' Se cerrarán sus sesiones en la aplicación.';
    if (!window.confirm(`¿${accion} la cuenta ${fila.usuario}?${detalle}`)) return;

    const sesion = usuarioActivo;
    boton.disabled = true;
    let guardado = false;
    mostrarEstadoCuenta('Guardando el estado de la cuenta…');
    try {
      await api(`usuarios/${id}/estado`, { method: 'PATCH', body: JSON.stringify({ estado }) });
      guardado = true;
      if (sesion !== usuarioActivo) return;
      mostrarEstadoCuenta(`La cuenta ${fila.usuario} quedó ${activar ? 'activa' : 'inactiva'}.`);
      if (panelActivo === 'directorio') await cargarDirectorio();
    } catch (error) {
      if (sesion !== usuarioActivo) return;
      mostrarEstadoCuenta(guardado
        ? 'Se guardó el cambio. Pulsa Actualizar datos para ver el estado nuevo.'
        : error.message, true);
    } finally {
      boton.disabled = guardado;
    }
  };
  return boton;
}

async function cargarDirectorio(offset = offsetDirectorio, consulta = consultaUsuarios) {
  const solicitud = ++solicitudDirectorio;
  const sesion = usuarioActivo;
  const datos = await api(`directorio/usuarios?${new URLSearchParams({ ...consulta, offset })}`);
  if (solicitud !== solicitudDirectorio || sesion !== usuarioActivo) return;
  offsetDirectorio = offset;
  consultaUsuarios = consulta;
  const filas = datos.map(fila => [fila.usuario, fila.nombre, fila.rol, insignia(fila.estado), fila.estacion, accionEstadoCuenta(fila)]);
  tabla('lista-directorio', ['Usuario', 'Nombre', 'Rol', 'Estado', 'Estación', 'Acción'], filas,
    undefined, i => abrirFicha(`Usuario · ${datos[i].usuario}`, datos[i]));
  paginacion('lista-directorio', offset, datos.length, delta => cargarDirectorio(offset + delta * paginaTamano, consulta));
}

async function cargarPanel() {
  cargarFiltros(panelActivo);
  switch (panelActivo) {
    case 'dashboard': return cargarDashboard();
    case 'cargas': return cargarCargas();
    case 'consulta-vehiculo':
    case 'consulta-propietario': return consultarOperador(panelActivo);
    case 'alertas': return cargarAlertas();
    case 'inventario': return cargarInventario();
    case 'directorio': return cargarDirectorio();
    default: if (configAdmin[panelActivo]) return cargarAdmin(panelActivo);
  }
}

async function iniciar() {
  const cuenta = await api('me');
  const perfil = perfiles[cuenta.rol];
  usuarioActivo = cuenta;
  paginasTabla.clear();
  el('form-alta-vehiculo').reset();
  el('alta-vehiculo-admin').open = false;
  el('estado-alta-vehiculo').textContent = '';
  ++solicitudAlta;
  territorio.limpiar();
  indicadoresEstaciones.limpiar();
  consultaCargas = { q: '', campo: 'todos', offset: 0 };
  offsetDirectorio = 0;
  consultaAlertas = {};
  consultaUsuarios = {};
  for (const [id, estado] of Object.entries(estadosAdmin)) {
    Object.assign(estado, { consulta: {}, offset: 0, filas: [] });
    el('filtros-' + id).reset();
    el('lista-' + id).replaceChildren();
  }
  reiniciarInventario();
  el('filtros-cargas').reset();
  limpiarDespacho();
  for (const [id, estado] of estadosOperador) {
    Object.assign(estado, { consulta: {}, offset: 0 });
    el('filtros-' + id).reset();
    el('lista-' + id).replaceChildren();
  }
  el('filtros-alertas').reset();
  el('filtros-usuarios').reset();
  el('analisis-dashboard').hidden = cuenta.rol !== 'administrador';
  el('campos-cargas').hidden = cuenta.rol !== 'administrador';
  const operador = cuenta.rol === 'operador';
  for (const id of ['campo-historial', 'texto-historial']) el(id).hidden = operador;
  el('campos-historial').hidden = !operador;
  el('titulo-cargas').textContent = operador ? 'Historial de estación' : 'Abastecimientos';
  document.querySelector('[data-panel="cargas"]').textContent = el('titulo-cargas').textContent;
  el('lista-cargas').replaceChildren();
  mostrarEstadoCuenta();
  el('acceso').hidden = true;
  el('aplicacion').hidden = false;
  el('usuario-activo').textContent = cuenta.usuario;
  el('iniciales').textContent = cuenta.usuario.slice(0, 2).toUpperCase();
  el('rol-activo').textContent = perfil.nombre;
  el('contexto').textContent = cuenta.rol === 'operador' ? 'Operación de estación' : 'Control de abastecimiento';
  el('resumen-perfil').textContent = perfil.resumen ?? '';
  el('alcance-cargas').textContent = cuenta.rol === 'operador'
    ? 'Consulta las operaciones registradas en tu estación.'
    : 'Busca en el historial por placa, propietario, gasolinera o trabajador.';
  el('alcance-alertas').textContent = puedeRevisar()
    ? 'Consulta la evidencia y da seguimiento a las alertas de Oracle.'
    : 'Consulta la evidencia y el historial de las alertas.';
  await mostrarPanel(perfil.paneles[0], true);
  if (operador) await actualizarEstacion(cuenta);
}

async function actualizarEstacion(cuenta) {
  const estacion = await api('operador/estacion');
  if (cuenta === usuarioActivo) el('contexto').textContent = estacion.nombre + ' · ' + estacion.codigo;
}

async function ejecutar(action) {
  try {
    await action();
  } catch (error) {
    mensaje(error.message, true);
  }
}

function submit(id, action) {
  el(id).addEventListener('submit', async event => {
    event.preventDefault();
    const form = event.currentTarget;
    const button = form.querySelector('button[type="submit"]');
    if (button.disabled) return;
    const originalLabel = button.textContent;
    button.disabled = true;
    button.setAttribute('aria-busy', 'true');
    form.setAttribute('aria-busy', 'true');
    button.textContent = id === 'login' ? 'Ingresando…' : 'Procesando…';
    mensaje();
    try {
      await action(new FormData(event.currentTarget));
    } catch (error) {
      if (id === 'login' && el('aplicacion').hidden) el('error-acceso').textContent = error.message;
      else if (id === 'revision' && el('detalle').open) el('error-alerta').textContent = error.message;
      else mensaje(error.message, true);
    } finally {
      button.disabled = false;
      button.removeAttribute('aria-busy');
      form.removeAttribute('aria-busy');
      button.textContent = originalLabel;
    }
  });
}

submit('login', async data => {
  await api('login', { method: 'POST', body: JSON.stringify({ usuario: data.get('usuario'), clave: data.get('clave') }) });
  el('login').reset();
  el('error-acceso').textContent = '';
  await iniciar();
});
submit('filtros-cargas', async () => {
  await cargarCargas({ ...valoresFiltro(el('filtros-cargas')), offset: 0 });
});
submit('filtros-alertas', () => cargarAlertas(false, valoresFiltro(el('filtros-alertas'))));
submit('filtros-usuarios', () => cargarDirectorio(0, valoresFiltro(el('filtros-usuarios'))));
submit('revision', async data => {
  const id = alertaAbierta;
  const sesion = usuarioActivo;
  el('error-alerta').textContent = '';
  await api(`alertas/${id}/revision`, {
    method: 'POST', body: JSON.stringify({ estado: data.get('decision'), observacion: data.get('observacion') }),
  });
  if (usuarioActivo !== sesion) return;
  mensaje('La revisión se guardó en Oracle.');
  cerrarDetalle();
  await ejecutar(() => cargarAlertas());
});
submit('asignacion-responsable', async data => {
  const id = alertaAbierta;
  const sesion = usuarioActivo;
  el('error-alerta').textContent = '';
  const idUsuario = data.get('id_usuario');
  await api(`alertas/${id}/responsable`, {
    method: 'PUT', body: JSON.stringify({ id_usuario: idUsuario ? Number(idUsuario) : null }),
  });
  if (usuarioActivo !== sesion) return;
  mensaje('El responsable de revisión se guardó en Oracle.');
  cerrarDetalle();
  await cargarAlertas();
});

el('salir').onclick = () => ejecutar(async () => {
  await api('logout', { method: 'POST' });
  cerrarVista();
  el('login').elements.usuario.focus();
});
el('recargar').onclick = () => ejecutar(async () => {
  mensaje();
  consultaCatalogo = null;
  if (panelActivo === 'despacho') {
    await actualizarEstacion(usuarioActivo);
    if (el('placa-despacho').value.trim()) await buscarDespacho(el('placa-despacho').value.trim());
    return;
  }
  await cargarPanel();
});
el('limpiar-cargas').onclick = () => ejecutar(async () => {
  el('filtros-cargas').reset();
  mensaje();
  await cargarCargas({ q: '', campo: 'todos', offset: 0 });
});
el('cerrar-alerta').onclick = cerrarDetalle;
el('detalle').addEventListener('cancel', event => { event.preventDefault(); cerrarDetalle(); });
el('limpiar-alertas').onclick = () => ejecutar(() => {
  territorio.limpiarFiltroAlertas();
  el('filtros-alertas').reset();
  return cargarAlertas(false, {});
});
el('limpiar-usuarios').onclick = () => ejecutar(() => {
  mostrarEstadoCuenta();
  el('filtros-usuarios').reset();
  return cargarDirectorio(0, {});
});
prepararAdmin();
prepararOperador();
document.querySelectorAll('[data-panel]').forEach(button => {
  button.onclick = () => ejecutar(() => mostrarPanel(button.dataset.panel, true));
});
iniciar().catch(error => {
  if (usuarioActivo) mensaje(error.message, true);
  else if (error.status !== 401) el('error-acceso').textContent = error.message;
});

// Poll only the active alert/dashboard panel; preserve the reviewer modal and filters.
let actualizandoAutomatico = false;
setInterval(async () => {
  const sesion = usuarioActivo;
  if (!sesion || document.hidden || actualizandoAutomatico ||
      !['supervisor', 'analista', 'administrador'].includes(sesion.rol)) return;
  if (!['alertas', 'dashboard'].includes(panelActivo)) return;
  const panel = panelActivo;
  if (panel === 'dashboard' && (Date.now() < proximoDashboard ||
      document.activeElement?.matches('input,select,textarea') ||
      document.activeElement?.closest('.table-wrap,.table-pagination') || document.querySelector('dialog[open]'))) return;
  actualizandoAutomatico = true;
  try {
    if (panel === 'alertas') await cargarAlertas(false, consultaAlertas, true);
    else await cargarDashboard();
    if (sesion === usuarioActivo) {
      const estado = el(panel === 'dashboard' ? 'actualizacion-dashboard' : 'actualizacion-alertas');
      if (estado) estado.textContent = '';
    }
  } catch (error) {
    if (sesion === usuarioActivo) {
      const estado = el(panel === 'dashboard' ? 'actualizacion-dashboard' : 'actualizacion-alertas');
      if (estado) estado.textContent = 'No se pudo actualizar: ' + error.message;
    }
  } finally { actualizandoAutomatico = false; }
}, intervaloAlertasMs);
