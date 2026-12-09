const el = id => document.getElementById(id);
const formato = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
const fechaVisible = fecha => fecha?.replace('T', ' ').slice(0, 16);
const paginaTamano = 100;

const perfiles = {
  administrador: {
    nombre: 'Administrador',
    paneles: ['dashboard', 'cargas', 'alertas', 'directorio'],
    resumen: 'Supervisa la operación y gestiona el estado de las cuentas desde Directorios.',
  },
  operador: { nombre: 'Operador de estación', paneles: ['cargas'] },
  analista: {
    nombre: 'Analista',
    paneles: ['dashboard', 'cargas', 'alertas'],
    resumen: 'Consulta indicadores, abastecimientos y evidencia de alertas.',
  },
  supervisor: {
    nombre: 'Supervisor / fiscalizador',
    paneles: ['alertas', 'dashboard', 'cargas'],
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
};
const tonos = {
  PENDIENTE: 'pending', POR_CONFIRMAR: 'pending', EN_REVISION: 'medium', MEDIO: 'medium', ALTO: 'high',
  CONFIRMADA: 'confirmed', ATENDIDA: 'confirmed', DESPACHADA: 'confirmed',
  ACTIVO: 'active', INACTIVO: 'inactive', DESCARTADA: 'inactive',
};
const directorios = {
  usuarios: ['Usuario', 'Nombre', 'Rol', 'Estado', 'Estación', 'Acción'],
  propietarios: ['Propietario', 'Vehículos activos'],
  vehiculos: ['Placa', 'Propietario vigente', 'Estado'],
};

let usuarioActivo, panelActivo, alertaAbierta;
let catalogos;
let consultaCargas = { q: '', campo: 'todos', offset: 0 };
let listaAlertas = [], offsetAlertas = 0;
let offsetDirectorio = 0;
let solicitudCargas = 0, solicitudAlertas = 0, solicitudDetalle = 0, solicitudDirectorio = 0;

const puedeRegistrar = () => ['operador', 'administrador'].includes(usuarioActivo?.rol);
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

function tabla(id, columnas, filas, vacio = 'Sin registros para mostrar.') {
  const destino = el(id);
  if (!filas.length) {
    const estado = document.createElement('p');
    estado.className = 'empty';
    estado.textContent = vacio;
    destino.replaceChildren(estado);
    return;
  }
  const wrapper = document.createElement('div');
  wrapper.className = 'table-wrap';
  wrapper.tabIndex = 0;
  wrapper.setAttribute('aria-label', 'Tabla de ' + columnas.slice(0, 2).join(' y ').toLowerCase());
  const table = document.createElement('table');
  const head = table.createTHead().insertRow();
  for (const text of columnas) {
    const th = document.createElement('th');
    th.scope = 'col';
    th.textContent = text;
    head.append(th);
  }
  const body = table.createTBody();
  for (const fila of filas) {
    const tr = body.insertRow();
    for (const value of fila) tr.insertCell().append(value instanceof Node ? value : String(value ?? '—'));
  }
  wrapper.append(table);
  destino.replaceChildren(wrapper);
}

function paginacion(pagina, anterior, siguiente, offset, cantidad) {
  el(pagina).textContent = `Página ${offset / paginaTamano + 1}`;
  el(anterior).disabled = offset === 0;
  el(siguiente).disabled = cantidad < paginaTamano;
}

function cerrarDetalle() {
  solicitudDetalle++;
  alertaAbierta = null;
  el('detalle').hidden = true;
  el('revision').reset();
}

function cerrarVista() {
  usuarioActivo = null;
  panelActivo = null;
  catalogos = null;
  el('aplicacion').hidden = true;
  el('acceso').hidden = false;
  cerrarDetalle();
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

function opcionesVehiculos() {
  if (!catalogos) return;
  const list = catalogos.vehiculos.filter(v => String(v.propietario_id) === el('propietario').value);
  const unique = [...new Map(list.map(v => [v.id, v])).values()];
  el('vehiculo').replaceChildren(new Option('Selecciona el vehículo', ''), ...unique.map(v => new Option(v.placa, v.id)));
  opcionesOfertas();
}

function opcionesOfertas() {
  const combustibles = catalogos.vehiculos.filter(v => String(v.id) === el('vehiculo').value).map(v => v.combustible);
  const ofertas = catalogos.ofertas.filter(o => combustibles.includes(o.combustible));
  const indicacion = ofertas.length ? 'Selecciona el surtidor y la tarifa' : 'Sin surtidor y precio compatible';
  el('oferta').replaceChildren(new Option(indicacion, ''), ...ofertas.map(o => new Option(
    `${o.estacion} · ${o.codigo} · ${o.combustible_nombre} · ${o.tarifa} · ${formato.format(o.precio_bs)} Bs/${o.unidad}`,
    `${o.surtidor}:${o.precio}`,
  )));
  mostrarUnidad();
}

function mostrarUnidad() {
  const oferta = catalogos?.ofertas.find(o => `${o.surtidor}:${o.precio}` === el('oferta').value);
  el('unidad-oferta').textContent = oferta ? `Unidad del combustible: ${oferta.unidad}` : '';
}

async function cargarCatalogos() {
  const sesion = usuarioActivo;
  const result = await api('catalogos');
  if (sesion !== usuarioActivo) return;
  catalogos = result;
  const people = [...new Map(catalogos.vehiculos.map(v => [v.propietario_id, v])).values()];
  const anterior = el('propietario').value;
  const repeticiones = new Map();
  for (const persona of people) repeticiones.set(persona.propietario, (repeticiones.get(persona.propietario) ?? 0) + 1);
  el('propietario').replaceChildren(new Option('Selecciona el propietario', ''), ...people.map(v => {
    const nombre = repeticiones.get(v.propietario) > 1 ? `${v.propietario} (#${v.propietario_id})` : v.propietario;
    return new Option(nombre, v.propietario_id);
  }));
  if (people.some(p => String(p.propietario_id) === anterior)) el('propietario').value = anterior;
  opcionesVehiculos();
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
    tabla('lista-cargas', ['Placa', 'Propietario registrado', 'Gasolinera', 'Trabajador', 'Cantidad', 'Despacho', 'Fecha (Bolivia)', 'ID'],
      datos.map(c => [c.placa, c.propietario, c.estacion, c.trabajador || c.actor, `${formato.format(c.cantidad)} ${c.unidad}`,
        insignia(c.despacho), fechaVisible(c.fecha), c.id]),
      consulta.q ? 'No encontramos abastecimientos que coincidan con tu búsqueda.' : 'No hay abastecimientos para mostrar.');
    paginacion('pagina', 'anterior', 'siguiente', consulta.offset, datos.length);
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

async function cargarAlertas(agregar = false) {
  const solicitud = ++solicitudAlertas;
  const sesion = usuarioActivo;
  const offset = agregar ? offsetAlertas + paginaTamano : 0;
  const parametros = new URLSearchParams({ offset, estado: el('estado').value });
  const datos = await api(`alertas?${parametros}`);
  if (solicitud !== solicitudAlertas || sesion !== usuarioActivo) return;
  offsetAlertas = offset;
  if (!agregar) cerrarDetalle();
  listaAlertas = agregar ? listaAlertas.concat(datos) : datos;
  el('alertas-mas').hidden = datos.length < paginaTamano;
  tabla('lista-alertas', ['Placa', 'Regla', 'Nivel', 'Estado', 'Fecha (Bolivia)', 'Detalle'],
    listaAlertas.map(a => {
      const button = document.createElement('button');
      button.type = 'button';
      button.textContent = 'Ver alerta';
      button.setAttribute('aria-label', `Ver alerta ${a.id}`);
      button.onclick = () => ejecutar(() => mostrarDetalle(a));
      return [a.placa, a.regla, insignia(a.nivel), insignia(a.estado), fechaVisible(a.fecha), button];
    }));
}

async function mostrarDetalle(alerta) {
  const solicitud = ++solicitudDetalle;
  const sesion = usuarioActivo;
  const historial = await api(`alertas/${alerta.id}/historial`);
  if (solicitud !== solicitudDetalle || sesion !== usuarioActivo || panelActivo !== 'alertas') return;
  alertaAbierta = alerta.id;
  el('detalle').hidden = false;
  el('titulo-alerta').textContent = `Alerta ${alerta.id} · ${etiquetas[alerta.estado] ?? alerta.estado}`;
  el('evidencia').textContent = [
    `Operación ${alerta.operacion}`, alerta.placa, alerta.regla, alerta.evidencia, alerta.origen,
  ].filter(Boolean).join(' · ');
  el('revision').reset();
  const permitidas = transiciones[alerta.estado] ?? [];
  el('revision').hidden = !puedeRevisar() || !permitidas.length;
  el('decision').replaceChildren(...permitidas.map(estado => new Option(etiquetas[estado] ?? estado, estado)));
  tabla('historial', ['Fecha (Bolivia)', 'Usuario', 'Estado', 'Observación'],
    historial.map(h => [fechaVisible(h.fecha), h.actor, insignia(h.estado), h.nota]));
  el('titulo-alerta').focus();
}

async function cargarDashboard() {
  const sesion = usuarioActivo;
  const datos = await api('dashboard');
  if (sesion !== usuarioActivo) return;
  const valores = [
    ['Abastecimientos', datos.totales.cargas],
    ['Alertas pendientes', datos.totales.pendientes],
    ['Operaciones con alerta', datos.totales.operaciones],
  ];
  el('totales').replaceChildren(...valores.map(([nombre, valor]) => {
    const card = document.createElement('div');
    card.className = 'card metric';
    const label = document.createElement('span');
    label.textContent = nombre;
    const valorVisible = document.createElement('strong');
    valorVisible.textContent = formato.format(valor);
    card.append(label, valorVisible);
    return card;
  }));
  tabla('por-tipo', ['Tipo', 'Nivel', 'Estado', 'Alertas'],
    datos.tipos.map(([tipo, nivel, estado, total]) => [tipo, insignia(nivel), insignia(estado), formato.format(total)]));
  tabla('por-propietario', ['Propietario', 'Vehículos abastecidos', 'Volumen', 'Unidad'],
    datos.propietarios.map(([nombre, vehiculos, volumen, unidad]) => [nombre, vehiculos, formato.format(volumen), unidad]));
  tabla('por-regla', ['Regla', 'Alertas', 'Operaciones distintas'], datos.reglas);
  renderizarGraficas(datos);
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
      if (sesion !== usuarioActivo || el('recurso').value !== 'usuarios') return;
      mostrarEstadoCuenta(`La cuenta ${fila.usuario} quedó ${activar ? 'activa' : 'inactiva'}.`);
      if (panelActivo === 'directorio') await cargarDirectorio();
    } catch (error) {
      if (sesion !== usuarioActivo || el('recurso').value !== 'usuarios') return;
      mostrarEstadoCuenta(guardado
        ? 'Se guardó el cambio. Pulsa Actualizar datos para ver el estado nuevo.'
        : error.message, true);
    } finally {
      boton.disabled = guardado;
    }
  };
  return boton;
}

async function cargarDirectorio(offset = offsetDirectorio) {
  const solicitud = ++solicitudDirectorio;
  const sesion = usuarioActivo;
  const recurso = el('recurso').value;
  const datos = await api(`directorio/${recurso}?offset=${offset}`);
  if (solicitud !== solicitudDirectorio || sesion !== usuarioActivo) return;
  offsetDirectorio = offset;
  const filas = datos.map(fila => {
    if (recurso === 'usuarios') {
      return [fila.usuario, fila.nombre, fila.rol, insignia(fila.estado), fila.estacion, accionEstadoCuenta(fila)];
    }
    if (recurso === 'propietarios') return [fila.nombre, formato.format(fila.vehiculos)];
    return [fila.placa, fila.propietario, insignia(fila.estado)];
  });
  tabla('lista-directorio', directorios[recurso], filas);
  paginacion('directorio-pagina', 'directorio-anterior', 'directorio-siguiente', offset, datos.length);
}

async function cargarPanel() {
  switch (panelActivo) {
    case 'dashboard': return cargarDashboard();
    case 'cargas':
      if (puedeRegistrar() && !catalogos) return Promise.all([cargarCatalogos(), cargarCargas()]);
      return cargarCargas();
    case 'alertas': return cargarAlertas();
    case 'directorio': return cargarDirectorio();
  }
}

async function iniciar() {
  const cuenta = await api('me');
  const perfil = perfiles[cuenta.rol];
  usuarioActivo = cuenta;
  consultaCargas = { q: '', campo: 'todos', offset: 0 };
  offsetDirectorio = 0;
  el('filtros-cargas').reset();
  el('registro').reset();
  el('estado').value = '';
  el('recurso').value = 'usuarios';
  mostrarEstadoCuenta();
  el('acceso').hidden = true;
  el('aplicacion').hidden = false;
  el('usuario-activo').textContent = cuenta.usuario;
  el('iniciales').textContent = cuenta.usuario.slice(0, 2).toUpperCase();
  el('rol-activo').textContent = perfil.nombre;
  el('contexto').textContent = cuenta.rol === 'operador' ? 'Operación de estación' : 'Control de abastecimiento';
  el('resumen-perfil').textContent = perfil.resumen ?? '';
  el('alcance-cargas').textContent = cuenta.rol === 'operador'
    ? 'Registro y consulta de las cargas de tu estación.'
    : 'Busca en el historial por placa, propietario, gasolinera o trabajador.';
  el('alcance-alertas').textContent = puedeRevisar()
    ? 'Consulta la evidencia y da seguimiento a las alertas de Oracle.'
    : 'Consulta la evidencia y el historial de las alertas.';
  el('alta-carga').hidden = !puedeRegistrar();
  el('alta-carga').open = cuenta.rol === 'operador';
  await mostrarPanel(perfil.paneles[0], true);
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
    const button = event.currentTarget.querySelector('button[type="submit"]');
    if (button.disabled) return;
    button.disabled = true;
    mensaje();
    try {
      await action(new FormData(event.currentTarget));
    } catch (error) {
      if (id === 'login' && el('aplicacion').hidden) el('error-acceso').textContent = error.message;
      else mensaje(error.message, true);
    } finally {
      button.disabled = false;
    }
  });
}

submit('login', async data => {
  await api('login', { method: 'POST', body: JSON.stringify({ usuario: data.get('usuario'), clave: data.get('clave') }) });
  el('login').reset();
  el('error-acceso').textContent = '';
  await iniciar();
});
submit('filtros-cargas', async data => {
  await cargarCargas({ q: data.get('q').trim(), campo: data.get('campo'), offset: 0 });
});
submit('registro', async data => {
  const [surtidor, precio] = data.get('oferta').split(':').map(Number);
  const result = await api('cargas', {
    method: 'POST',
    body: JSON.stringify({ vehiculo: Number(data.get('vehiculo')), surtidor, precio, cantidad: data.get('cantidad') }),
  });
  mensaje(`La carga ${result.id} se guardó en Oracle.`);
  el('filtros-cargas').reset();
  el('registro').elements.cantidad.value = '';
  await ejecutar(() => cargarCargas({ q: '', campo: 'todos', offset: 0 }));
});
submit('revision', async data => {
  await api(`alertas/${alertaAbierta}/revision`, {
    method: 'POST', body: JSON.stringify({ estado: data.get('decision'), observacion: data.get('observacion') }),
  });
  mensaje('La revisión se guardó en Oracle.');
  cerrarDetalle();
  await ejecutar(() => cargarAlertas());
});

el('salir').onclick = () => ejecutar(async () => {
  await api('logout', { method: 'POST' });
  cerrarVista();
  el('login').elements.usuario.focus();
});
el('recargar').onclick = () => ejecutar(async () => {
  mensaje();
  if (panelActivo === 'cargas') catalogos = null;
  await cargarPanel();
});
el('propietario').onchange = opcionesVehiculos;
el('vehiculo').onchange = opcionesOfertas;
el('oferta').onchange = mostrarUnidad;
el('limpiar-cargas').onclick = () => ejecutar(async () => {
  el('filtros-cargas').reset();
  mensaje();
  await cargarCargas({ q: '', campo: 'todos', offset: 0 });
});
el('anterior').onclick = () => ejecutar(() => cargarCargas({ ...consultaCargas, offset: Math.max(0, consultaCargas.offset - paginaTamano) }));
el('siguiente').onclick = () => ejecutar(() => cargarCargas({ ...consultaCargas, offset: consultaCargas.offset + paginaTamano }));
el('estado').onchange = () => ejecutar(() => cargarAlertas());
el('alertas-mas').onclick = () => ejecutar(() => cargarAlertas(true));
el('recurso').onchange = () => ejecutar(() => {
  mostrarEstadoCuenta();
  return cargarDirectorio(0);
});
el('directorio-anterior').onclick = () => ejecutar(() => cargarDirectorio(Math.max(0, offsetDirectorio - paginaTamano)));
el('directorio-siguiente').onclick = () => ejecutar(() => cargarDirectorio(offsetDirectorio + paginaTamano));
document.querySelectorAll('[data-panel]').forEach(button => {
  button.onclick = () => ejecutar(() => mostrarPanel(button.dataset.panel, true));
});
iniciar().catch(error => {
  if (usuarioActivo) mensaje(error.message, true);
  else if (error.status !== 401) el('error-acceso').textContent = error.message;
});
