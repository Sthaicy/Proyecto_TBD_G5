const nombresCampos = {
  id: 'ID', fecha: 'Fecha y hora (Bolivia)', dia: 'Día (Bolivia)', nombre: 'Nombre',
  descripcion: 'Descripción', categoria_regla: 'Categoría de regla',
  estado: 'Estado', codigo: 'Código ANH', estacion: 'Estación', surtidor: 'Surtidor',
  surtidores: 'Surtidores', departamento: 'Departamento', municipio: 'Municipio',
  direccion: 'Dirección', latitud: 'Latitud', longitud: 'Longitud', placa: 'Placa',
  marca: 'Marca', modelo: 'Modelo', anio: 'Año', categoria: 'Categoría', uso: 'Tipo de uso',
  combustible: 'Combustible', cilindrada: 'Cilindrada (cc)', capacidad: 'Capacidad (L)',
  propietario: 'Propietario', documento: 'CI', ci: 'CI', titular: 'CI o propietario', telefono: 'Teléfono', email: 'Correo',
  vehiculos: 'Vehículos', placas: 'Placas vinculadas', volumen: 'Volumen acumulado',
  titular_desde: 'Titular desde', titular_hasta: 'Titular hasta', inscripcion: 'Inscripción RUAT',
  usuario: 'Usuario', rol: 'Rol', objeto: 'Qué se modificó', operacion: 'Operación', registro: 'ID del registro',
  resultado: 'Evento de acceso', direccion: 'Dirección IP',
  rol_actual: 'Rol actual', tabla_oracle: 'Tabla de Oracle',
  anterior: 'Valor anterior', nuevo: 'Valor nuevo', regla: 'Regla', tipo: 'Tipo',
  dias: 'Días transcurridos', nivel: 'Nivel', revisor: 'Analista', fecha_revision: 'Fecha de revisión',
  evidencia: 'Evidencia', origen: 'Origen de la evidencia', unidad: 'Unidad',
  valor_observado: 'Valor observado', valor_umbral_aplicado: 'Umbral aplicado',
  inicio_ventana: 'Inicio de la evaluación', fin_ventana: 'Fin de la evaluación',
  observacion_revision: 'Observación de revisión', id_referencia: 'ID de referencia',
  tarifa: 'Tarifa', precio_bs: 'Precio unitario (Bs)', precio_usd: 'Precio unitario (USD)',
  monto_bs: 'Monto (Bs)', cantidad: 'Cantidad', despacho: 'Despacho', actor: 'Cuenta del operador',
  trabajador: 'Operador', codigo_estacion: 'Código de estación', id_detalle: 'ID del detalle',
  origen_capacidad: 'Origen de la capacidad', vigente_desde: 'Vigente desde',
  vigente_hasta: 'Vigente hasta', vigencia: 'Vigencia', desde: 'Desde', hasta: 'Hasta',
  periodo: 'Período', alcance: 'Categoría / alcance', umbral: 'Valor límite',
  tipo_limite: 'Tipo de límite', accion: 'Acción', version: 'Versión',
  creador: 'Creada por', regla_anterior: 'Regla anterior', real: 'Cantidad despachada',
  real_comparable: 'Real con referencia', esperado: 'Esperado', sin_referencia: 'Real sin referencia',
  ventanas: 'Ventanas con referencia', q: 'Texto de búsqueda', nota: 'Observación',
  id_tanque: 'Tanque', fecha_hora: 'Fecha y hora (Bolivia)',
  diferencia: 'Diferencia físico - teórico (negativo = faltante)',
  saldo_teorico: 'Saldo teórico', ultima_medicion: 'Última medición', documento: 'N.º de documento',
  motivo: 'Motivo del ajuste', entidad: 'Proveedor', tanque: 'Código de tanque',
};
const etiquetaCampo = campo => nombresCampos[campo] ??
  campo.replaceAll('_', ' ').replace(/^./, letra => letra.toUpperCase());
const campos = texto => texto.split(' ');
const configAdmin = {
  estaciones: ['Estaciones', 'q departamento municipio estado combustible', 'id codigo nombre departamento municipio surtidores combustible estado', 'Nombre o código ANH'],
  vehiculos: ['Vehículos', 'q categoria combustible cilindrada estado', 'placa marca modelo anio categoria combustible cilindrada capacidad propietario estado', 'Placa, marca, modelo o propietario'],
  propietarios: ['Propietarios', 'q', 'propietario documento telefono vehiculos volumen estado', 'Ej. María Pérez o 1234567'],
  reportes: ['Reportes', 'desde hasta combustible nivel estacion', 'dia cilindrada combustible unidad real vehiculos'],
  auditoria: ['Auditoría', 'q desde hasta usuario objeto operacion', 'fecha usuario rol_actual objeto operacion anterior nuevo', 'Ej. Usuarios, actualización o código de operación'],
  accesos_web: ['Accesos web', 'desde hasta usuario resultado', 'fecha usuario resultado direccion', 'Usuario o dirección IP'],
  reglas: ['Reglas', 'q tipo combustible alcance estado vigencia fecha', 'id descripcion tipo combustible alcance umbral periodo vigente_desde vigente_hasta vigencia', 'Identificador, descripción o tipo de regla'],
  precios: ['Precios', 'q combustible tarifa vigencia fecha', 'id combustible tarifa precio_bs unidad vigente_desde vigente_hasta vigencia', 'Combustible o tarifa'],
};
const estadosAdmin = {};
const intervaloCampos = new Set(['desde', 'hasta', 'fecha']);
const camposInsignia = new Set(['estado', 'vigencia', 'despacho', 'nivel', 'resultado']);
const estadosFiltro = {
  estaciones: ['ACTIVA', 'INACTIVA'],
  vehiculos: ['ACTIVO', 'INACTIVO', 'BLOQUEADO'],
  'consulta-vehiculo': ['ACTIVO', 'INACTIVO', 'BLOQUEADO'],
  reglas: ['ACTIVA', 'INACTIVA'],
  accesos_web: ['LOGIN_SUCCESS', 'LOGIN_FAILURE', 'LOGOUT'],
};
const rotulosInforme = {
  cilindrada: 'Consumo diario por cilindrada',
  esperado: 'Consumo real frente al esperado por categoría',
};
const tiposInventario = {
  recepciones: 'Recepciones',
  mediciones: 'Mediciones',
  ajustes: 'Ajustes',
};
const singularInventario = { recepciones: 'recepción', mediciones: 'medición', ajustes: 'ajuste' };
let opcionesInventario = null;
let estadoInventario = { tipo: 'recepciones', tanque: '', offset: 0, solicitud: 0 };

const catalogosPorModulo = {
  cargas: ['combustible','categoria','estado'],
  estaciones: ['departamento','municipio','combustible'],
  vehiculos: ['categoria','combustible'],
  'consulta-vehiculo': ['categoria','combustible'],
  alertas: ['tipo','departamento','municipio'],
  reportes: ['combustible'], auditoria: ['objeto','operacion'],
  reglas: ['combustible'], precios: ['combustible'],
};

function llenarSelector(select, opciones, vacio = 'Sin opciones disponibles') {
  const anterior = select.value;
  select.replaceChildren(new Option(opciones.length ? 'Todos' : vacio, ''),
    ...opciones.map(v => new Option(v, v)));
  if (opciones.includes(anterior)) select.value = anterior;
  select.disabled = !opciones.length;
}

let sesionCatalogo, consultaCatalogo;
async function cargarFiltros(modulo) {
  const sesion = usuarioActivo;
  if (!catalogosPorModulo[modulo] || (modulo === 'cargas' && sesion.rol !== 'administrador')) return;
  const form = el('filtros-' + modulo);
  const selects = [...form.querySelectorAll('select[data-catalogo]')];
  if (sesion !== sesionCatalogo || !consultaCatalogo) {
    sesionCatalogo = sesion;
    consultaCatalogo = api('filtros');
  }
  try {
    const opciones = await consultaCatalogo;
    if (sesion !== usuarioActivo) return;
    for (const select of selects) {
      if (select.name !== 'municipio') llenarSelector(select, opciones[select.name] ?? []);
    }
    const departamento = form.elements.departamento;
    if (departamento) {
      const municipio = form.elements.municipio;
      const actualizar = () => llenarSelector(municipio, (opciones.municipio ?? [])
        .filter(m => m.departamento === departamento.value).map(m => m.nombre),
        departamento.value ? 'Sin municipios registrados' : 'Elige un departamento');
      departamento.onchange = () => { municipio.value = ''; actualizar(); };
      form.onreset = () => queueMicrotask(actualizar);
      actualizar();
    }
  } catch (error) {
    if (sesion !== usuarioActivo) return;
    consultaCatalogo = null;
    for (const select of selects) llenarSelector(select, [], 'Error de carga · Actualizar datos');
    if (panelActivo === modulo) mensaje(error.message, true);
  }
}

function filtroCampo(campo, placeholder, modulo) {
  const label = document.createElement('label');
  const etiquetasModulo = {
    propietarios: { q: 'Nombre o CI' },
    'consulta-propietario': { q: 'CI, nombre o placa' },
    auditoria: { q: 'Buscar en los cambios', usuario: 'Cuenta que hizo el cambio' },
  };
  label.textContent = etiquetasModulo[modulo]?.[campo] ??
    (campo === 'fecha' ? 'Vigente en la fecha' : etiquetaCampo(campo));
  if (catalogosPorModulo[modulo]?.includes(campo)) {
    const select = document.createElement('select');
    select.name = campo;
    select.dataset.catalogo = campo;
    llenarSelector(select, [], 'Cargando…');
    label.append(select);
    return label;
  }
  const opciones = {
    estado: estadosFiltro[modulo],
    vigencia: ['VIGENTE', 'PROGRAMADA', 'VENCIDA', ...(modulo === 'reglas' ? ['INACTIVA'] : [])],
    nivel: ['BAJA', 'MEDIA', 'ALTA', 'CRITICA'],
  }[campo];
  if (opciones) {
    const select = document.createElement('select');
    select.name = campo;
    select.append(new Option('Todos', ''), ...opciones.map(valor => new Option(etiquetas[valor] ?? valor, valor)));
    label.append(select);
    return label;
  }
  const input = document.createElement('input');
  input.name = campo;
  input.maxLength = campo === 'placa' ? 20 : campo === 'marca' ? 60 : campo === 'combustible' ? 30 : 120;
  input.type = intervaloCampos.has(campo) ? 'datetime-local'
    : ['cilindrada', 'dias'].includes(campo) ? 'number' : 'search';
  if (input.type === 'number') input.min = 0;
  if (placeholder) input.placeholder = placeholder;
  label.append(input);
  const ayuda = campo === 'dias'
    ? 'Busca una cantidad exacta de días desde la alerta. El conteo se detiene al atenderla o descartarla.' : '';
  if (ayuda) {
    const texto = document.createElement('small');
    texto.textContent = ayuda;
    label.append(texto);
  }
  return label;
}

function valoresFiltro(form) {
  return Object.fromEntries([...new FormData(form)]
    .map(([clave, valor]) => [clave, valor.trim()]).filter(([, valor]) => valor));
}

function valorDetalle(campo, valor) {
  if (valor === undefined || valor === null || valor === '') return '—';
  if (camposInsignia.has(campo)) return insignia(valor);
  if (typeof valor === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(valor)) return valor.replace('T', ' ');
  if (typeof valor === 'number' && !Number.isInteger(valor)) {
    return new Intl.NumberFormat('es-BO', { maximumFractionDigits: 8 }).format(valor);
  }
  return String(valor);
}

function fichaDetalle(datos) {
  const dl = document.createElement('dl');
  dl.className = 'detail-grid';
  for (const [clave, valor] of Object.entries(datos)) {
    const grupo = document.createElement('div');
    if (String(valor ?? '').length > 100) grupo.className = 'detail-long';
    const dt = document.createElement('dt');
    dt.textContent = etiquetaCampo(clave);
    const dd = document.createElement('dd');
    dd.append(valor instanceof Node ? valor.cloneNode(true) : valorDetalle(clave, valor));
    grupo.append(dt, dd);
    dl.append(grupo);
  }
  return dl;
}

function abrirFicha(titulo, datos, acciones = []) {
  const dialog = el('detalle-fila');
  el('titulo-fila').textContent = titulo;
  const contenido = el('contenido-fila');
  contenido.replaceChildren(...(datos ? [fichaDetalle(datos)] : []), ...acciones);
  if (!dialog.open) dialog.showModal();
  el('titulo-fila').focus();
}

function botonAdmin(texto, accion) {
  const button = document.createElement('button');
  button.type = 'button';
  button.textContent = texto;
  button.onclick = accion;
  return button;
}

function prepararAdmin() {
  for (const [id, [titulo, filtros, , placeholder]] of Object.entries(configAdmin)) {
    const section = document.createElement('section');
    section.id = id;
    section.hidden = true;
    section.setAttribute('aria-labelledby', 'titulo-' + id);
    section.innerHTML = `<div class="section-head"><h1 id="titulo-${id}" tabindex="-1">${titulo}</h1></div>
      <article class="card">
        <form id="filtros-${id}"><div class="fields"></div><div class="filter-actions">
          <button type="submit" class="primary">Buscar</button><button type="button" id="limpiar-${id}">Limpiar</button>
        </div></form>
        <p id="nota-${id}" class="muted"></p>
        <p id="estado-${id}" role="status"></p><div id="lista-${id}"></div>
        <div class="pagination"><button type="button" id="anterior-${id}">Anterior</button>
        <span id="pagina-${id}" aria-live="polite"></span><button type="button" id="siguiente-${id}">Siguiente</button></div>
      </article>`;
    el('alertas').parentNode.append(section);
    const form = el('filtros-' + id);
    form.querySelector('.fields').append(...campos(filtros).map(campo => filtroCampo(campo, campo === 'q' ? placeholder : '', id)));
    estadosAdmin[id] = { consulta: {}, offset: 0, solicitud: 0, filas: [] };
    submit(form.id, () => cargarAdmin(id, valoresFiltro(form), 0));
    el('limpiar-' + id).onclick = () => ejecutar(() => {
      const vista = form.elements.vista?.value;
      form.reset();
      if (vista) form.elements.vista.value = vista;
      return cargarAdmin(id, valoresFiltro(form), 0);
    });
    for (const [boton, delta] of [['anterior', -paginaTamano], ['siguiente', paginaTamano]]) {
      el(boton + '-' + id).onclick = () => ejecutar(() => cargarAdmin(id, estadosAdmin[id].consulta,
        Math.max(0, estadosAdmin[id].offset + delta)));
    }
    const acciones = form.querySelector('.filter-actions');
    if (['reglas', 'precios'].includes(id)) {
      const nuevo = { reglas: 'Crear regla', precios: 'Registrar precio' }[id];
      acciones.append(botonAdmin(nuevo, () => ejecutar(() => editarAdmin(id))));
    }
    if (id === 'reportes') {
      const label = document.createElement('label');
      label.textContent = 'Informe';
      const vista = document.createElement('select');
      vista.name = 'vista';
      vista.append(...Object.entries(rotulosInforme).map(([clave, titulo]) => new Option(titulo, clave)));
      label.append(vista);
      form.querySelector('.fields').prepend(label);
      acciones.append(botonAdmin('Exportar página CSV', exportarInforme));
    }
  }
  el('campos-cargas').append(...campos('desde hasta combustible categoria estado').map(c => filtroCampo(c, '', 'cargas')));
  el('campos-alertas').append(...campos('q desde hasta tipo nivel departamento municipio placa estacion revisor dias').map(c => filtroCampo(c, '', 'alertas')));
  el('cerrar-fila').onclick = () => el('detalle-fila').close();
  prepararInventario();
  document.querySelectorAll('[data-informe]').forEach(button => {
    button.onclick = () => ejecutar(() => {
      const form = el('filtros-reportes');
      form.elements.vista.value = button.dataset.informe;
      estadosAdmin.reportes.consulta = valoresFiltro(form);
      estadosAdmin.reportes.offset = 0;
      return mostrarPanel('reportes', true);
    });
  });
}

function prepararInventario() {
  const section = document.createElement('section');
  section.id = 'inventario';
  section.hidden = true;
  section.setAttribute('aria-labelledby', 'titulo-inventario');
  section.innerHTML = `
    <div class="section-head"><h1 id="titulo-inventario" tabindex="-1">Inventario de tanques</h1></div>
    <article class="card">
      <h2>Existencias y conciliación</h2>
      <p class="muted">La diferencia es físico menos teórico a la fecha de medición: negativo indica faltante y positivo sobrante.</p>
      <div id="inventario-tanques"></div>
    </article>
    <article class="card">
      <h2>Historial de movimientos</h2>
      <form id="filtros-inventario" class="filter-form">
        <label>Tipo de movimiento<select name="tipo">
          <option value="recepciones">Recepciones</option>
          <option value="mediciones">Mediciones</option>
          <option value="ajustes">Ajustes</option>
        </select></label>
        <label>Tanque<select name="tanque"><option value="">Todos los tanques</option></select></label>
        <div class="filter-actions"><button class="primary" type="submit">Consultar</button>
          <button id="actualizar-inventario" type="button">Actualizar</button></div>
      </form>
      <div class="filter-actions">
        <button id="nuevo-movimiento-inventario" type="button">Registrar movimiento</button>
      </div>
      <p id="estado-inventario" class="muted" role="status"></p>
      <div id="lista-inventario-movimientos"></div>
      <div class="pagination"><button id="inventario-anterior" type="button">Anterior</button>
        <span id="inventario-pagina" aria-live="polite"></span>
        <button id="inventario-siguiente" type="button">Siguiente</button></div>
    </article>`;
  el('alertas').parentNode.append(section);
  const form = el('filtros-inventario');
  form.addEventListener('submit', event => {
    event.preventDefault();
    estadoInventario.tipo = form.elements.tipo.value;
    estadoInventario.tanque = form.elements.tanque.value;
    ejecutar(() => cargarInventario(0));
  });
  el('actualizar-inventario').onclick = () => ejecutar(() => cargarInventario(estadoInventario.offset));
  el('nuevo-movimiento-inventario').onclick = () => ejecutar(() => registrarMovimientoInventario());
  el('inventario-anterior').onclick = () => ejecutar(() =>
    cargarInventario(Math.max(0, estadoInventario.offset - paginaTamano)));
  el('inventario-siguiente').onclick = () => ejecutar(() =>
    cargarInventario(estadoInventario.offset + paginaTamano));
}

function reiniciarInventario() {
  estadoInventario = { tipo: 'recepciones', tanque: '', offset: 0, solicitud: estadoInventario.solicitud + 1 };
  opcionesInventario = null;
  if (!el('inventario')) return;
  el('filtros-inventario').reset();
  el('inventario-tanques').replaceChildren();
  el('lista-inventario-movimientos').replaceChildren();
  el('estado-inventario').textContent = '';
  el('inventario-pagina').textContent = '';
  el('inventario-anterior').disabled = true;
  el('inventario-siguiente').disabled = true;
}

function cantidadInventario(cantidad, unidad) {
  return cantidad === null || cantidad === undefined ? '—' : `${formato.format(cantidad)} ${unidad}`;
}

async function cargarInventario(offset = estadoInventario.offset) {
  const solicitud = ++estadoInventario.solicitud;
  const sesion = usuarioActivo;
  const tipo = el('filtros-inventario').elements.tipo.value;
  const tanque = el('filtros-inventario').elements.tanque.value;
  estadoInventario.tipo = tipo;
  estadoInventario.tanque = tanque;
  estadoInventario.offset = offset;
  const vigente = () => solicitud === estadoInventario.solicitud && sesion === usuarioActivo;
  const estado = el('estado-inventario');
  estado.dataset.error = 'false';
  estado.textContent = 'Cargando inventario…';
  try {
    const consulta = new URLSearchParams({ offset: String(offset) });
    if (tanque) consulta.set('id_tanque', tanque);
    const [opciones, registros] = await Promise.all([
      api('admin/inventario/opciones'),
      api(`admin/inventario/${tipo}?${consulta}`),
    ]);
    if (!vigente()) return;
    opcionesInventario = opciones;
    const selectorTanques = el('filtros-inventario').elements.tanque;
    const anterior = selectorTanques.value;
    selectorTanques.replaceChildren(new Option('Todos los tanques', ''),
      ...opciones.tanques.map(t => new Option(
        `${t.estacion} · ${t.tanque} · ${t.combustible}`, t.id)));
    if (opciones.tanques.some(t => String(t.id) === anterior)) selectorTanques.value = anterior;
    const tanques = opciones.tanques;
    tabla('inventario-tanques',
      ['Estación', 'Código ANH', 'Tanque', 'Combustible', 'Saldo teórico', 'Capacidad',
        'Última medición', 'Diferencia físico - teórico (negativo = faltante)'],
      tanques.map(t => [t.estacion, t.codigo_estacion, t.tanque, t.combustible,
        cantidadInventario(t.saldo_teorico, t.unidad), cantidadInventario(t.capacidad, t.unidad),
        fechaVisible(t.fecha_ultima_medicion), cantidadInventario(t.diferencia, t.unidad)]),
      'No hay tanques registrados.');
    const columnas = {
      recepciones: ['id', 'fecha_hora', 'estacion', 'tanque', 'combustible', 'entidad', 'tarifa', 'cantidad', 'unidad', 'documento'],
      mediciones: ['id', 'fecha_hora', 'estacion', 'tanque', 'combustible', 'cantidad', 'unidad', 'observacion'],
      ajustes: ['id', 'fecha_hora', 'estacion', 'tanque', 'combustible', 'cantidad', 'unidad', 'motivo', 'actor'],
    }[tipo];
    tabla('lista-inventario-movimientos', columnas.map(etiquetaCampo), registros.map(fila => [
      fila.id, fechaVisible(fila.fecha_hora), fila.estacion, fila.tanque, fila.combustible,
      ...(tipo === 'recepciones' ? [fila.entidad, fila.tarifa] : []),
      cantidadInventario(fila.cantidad, fila.unidad),
      ...(tipo === 'recepciones' ? [fila.unidad, fila.documento]
        : tipo === 'mediciones' ? [fila.unidad, fila.observacion] : [fila.unidad, fila.motivo, fila.actor]),
    ]), `No hay ${tiposInventario[tipo].toLowerCase()} registradas para mostrar.`,
    indice => abrirFicha(`${tiposInventario[tipo]} · ${registros[indice].id}`, registros[indice]));
    paginacion('inventario-pagina', 'inventario-anterior', 'inventario-siguiente', offset, registros.length);
    estado.textContent = `${registros.length} ${registros.length === 1 ? 'registro' : 'registros'} en esta página.`;
  } catch (error) {
    if (!vigente()) return;
    estado.dataset.error = 'true';
    estado.textContent = error.message;
  }
}

async function registrarMovimientoInventario() {
  const tipo = el('filtros-inventario').elements.tipo.value;
  const sesion = usuarioActivo;
  const opciones = await api('admin/inventario/opciones');
  if (sesion !== usuarioActivo) return;
  opcionesInventario = opciones;
  const form = document.createElement('form');
  const grid = document.createElement('div');
  grid.className = 'fields';
  const campo = (nombre, etiqueta, tipoCampo, lista = null, { requerido = true, min = null, max = null } = {}) => {
    const label = document.createElement('label');
    label.textContent = etiqueta;
    const input = document.createElement(tipoCampo === 'select' ? 'select' : 'input');
    input.name = nombre;
    input.required = requerido;
    if (input instanceof HTMLInputElement) {
      input.type = tipoCampo;
      if (min !== null) input.min = String(min);
      if (max !== null) {
        if (tipoCampo === 'text') input.maxLength = max;
        else input.max = String(max);
      }
    }
    if (lista) input.append(new Option('Selecciona', ''), ...lista.map(item =>
      new Option(item.nombre, item.id)));
    if (nombre === 'fecha_hora') input.step = '1';
    if (nombre === 'cantidad') input.step = '.01';
    label.append(input);
    grid.append(label);
  };
  const tanques = opciones.tanques.map(t => ({
    id: t.id,
    nombre: `${t.estacion} · ${t.tanque} · ${t.combustible} · saldo ${formato.format(t.saldo_teorico)} ${t.unidad}`,
  }));
  campo('tanque', 'Tanque', 'select', tanques);
  if (tipo === 'recepciones') {
    campo('entidad', 'Proveedor', 'select', opciones.entidades);
    campo('tarifa', 'Tarifa', 'select', opciones.tarifas);
    campo('cantidad', 'Cantidad recibida', 'number', null, { min: '.01' });
    campo('nro_documento', 'N.º de documento', 'text', null, { requerido: false, max: 30 });
  } else if (tipo === 'mediciones') {
    campo('cantidad', 'Cantidad medida', 'number', null, { min: 0 });
    campo('observacion', 'Observación', 'text', null, { requerido: false, max: 250 });
  } else {
    campo('cantidad', 'Ajuste (positivo o negativo)', 'number');
    campo('motivo', 'Motivo', 'text', null, { max: 250 });
  }
  campo('fecha_hora', 'Fecha y hora (vacío usa la hora actual)', 'datetime-local', null, { requerido: false });
  const error = document.createElement('p');
  error.className = 'error';
  error.setAttribute('role', 'status');
  const guardar = document.createElement('button');
  guardar.type = 'submit';
  guardar.className = 'primary';
  guardar.textContent = 'Guardar movimiento';
  form.append(grid, error, guardar);
  form.onsubmit = async event => {
    event.preventDefault();
    if (guardar.disabled) return;
    guardar.disabled = true;
    error.textContent = '';
    const body = Object.fromEntries(new FormData(form));
    if (!body.fecha_hora) delete body.fecha_hora;
    try {
      const resultado = await api(`admin/inventario/${tipo}`, { method: 'POST', body: JSON.stringify(body) });
      if (sesion !== usuarioActivo) return;
      el('detalle-fila').close();
      mensaje(resultado.mensaje);
      await cargarInventario(0);
    } catch (e) {
      error.textContent = e.message;
    } finally {
      guardar.disabled = false;
    }
  };
  abrirFicha(`Registrar ${singularInventario[tipo]}`, null, [form]);
}

async function cargarAdmin(id, consulta = estadosAdmin[id].consulta, offset = estadosAdmin[id].offset) {
  const estado = estadosAdmin[id];
  const solicitud = ++estado.solicitud;
  const sesion = usuarioActivo;
  const [titulo, , columnas] = configAdmin[id];
  const { vista = 'cilindrada', ...filtros } = consulta;
  const path = id === 'reportes' ? 'reportes/' + vista : 'listados/' + id;
  const aviso = el('estado-' + id);
  aviso.textContent = 'Cargando…';
  try {
    const filas = await api(`admin/${path}?${new URLSearchParams({ ...filtros, offset })}`);
    if (solicitud !== estado.solicitud || usuarioActivo !== sesion) return;
    const claves = campos(id === 'reportes' && vista === 'esperado'
      ? 'categoria combustible unidad real real_comparable esperado sin_referencia ventanas' : columnas);
    Object.assign(estado, { consulta, offset, filas, claves });
    el('nota-' + id).textContent = id === 'reportes' && vista === 'esperado'
      ? 'El esperado suma una referencia por vehículo y ventana con cargas filtradas. Las ventanas parciales conservan el valor completo de referencia.'
      : '';
    const editar = ['reglas', 'precios', 'estaciones', 'vehiculos'].includes(id);
    tabla('lista-' + id, [...claves.map(etiquetaCampo), ...(editar ? ['Acciones'] : [])], filas.map(fila => [
      ...claves.map(clave => ['anterior', 'nuevo'].includes(clave) && fila[clave]?.length > 55
        ? fila[clave].slice(0, 55) + '…' : valorDetalle(clave, fila[clave])),
      ...(editar ? [accionFilaAdmin(id, fila)] : []),
    ]), undefined, posicion => {
      const fila = filas[posicion];
      abrirFicha(`${titulo} · ${fila.id ?? fila.placa ?? fila.codigo ?? fila.nombre ?? fila.categoria ?? fila.dia?.slice(0, 10)}`,
        Object.fromEntries(Object.entries(fila).filter(([clave]) => !['id_tipo_regla', 'id_tipo_periodo',
          'id_tipo_vehiculo', 'id_tipo_uso', 'id_departamento', 'id_tipo_tarifa', 'id_combustible', 'combustibles_asociados'].includes(clave))),
        [...(editar ? [accionFilaAdmin(id, fila)] : []),
          ...(id === 'reglas'
            ? [botonAdmin('Nueva versión', () => ejecutar(() => editarAdmin(id, fila, true)))] : [])]);
    });
    paginacion('pagina-' + id, 'anterior-' + id, 'siguiente-' + id, offset, filas.length);
  } finally {
    if (solicitud === estado.solicitud && usuarioActivo === sesion) aviso.textContent = '';
  }
}

function accionFilaAdmin(id, fila) {
  if (id === 'precios' && fila.vigencia === 'VENCIDA') return 'Histórico';
  const etiqueta = { reglas: 'Editar', precios: 'Reemplazar' }[id];
  if (etiqueta) {
    const grupo = document.createElement('span');
    grupo.append(botonAdmin(etiqueta, () => ejecutar(() => editarAdmin(id, fila))));
    if (id === 'reglas' && fila.estado === 'ACTIVA') grupo.append(botonAdmin('Pausar', () => ejecutar(async () => {
      if (!confirm('¿Pausar esta regla? Las alertas existentes se conservarán.')) return;
      await api(`admin/reglas/${fila.id}/pausa`, { method: 'PATCH' });
      el('detalle-fila').close();
      await cargarAdmin('reglas');
    })));
    return grupo;
  }
  const estados = id === 'estaciones' ? ['ACTIVA', 'INACTIVA'] : ['ACTIVO', 'INACTIVO'];
  if (!estados.includes(fila.estado)) return '—';
  const activo = fila.estado === estados[0];
  return botonAdmin(activo ? 'Desactivar' : 'Activar', () => ejecutar(async () => {
    if (!confirm(`¿${activo ? 'Desactivar' : 'Activar'} este registro?`)) return;
    await api(`admin/${id}/${fila.id}/estado?estado=${estados[Number(activo)]}`, { method: 'PATCH' });
    el('detalle-fila').close();
    await cargarAdmin(id);
  }));
}

function exportarInforme() {
  const { filas, claves, consulta } = estadosAdmin.reportes;
  if (!filas.length) return;
  const csv = valor => {
    const texto = String(valor ?? '');
    const seguro = typeof valor === 'string' && /^[\s]*[=+\-@]/.test(texto) ? "'" + texto : texto;
    return '"' + seguro.replaceAll('"', '""') + '"';
  };
  const blob = new Blob(['\uFEFF', [claves.map(etiquetaCampo), ...filas.map(fila => claves.map(clave => fila[clave]))]
    .map(fila => fila.map(csv).join(';')).join('\r\n')], { type: 'text/csv;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = (consulta.vista ?? 'cilindrada') + '.csv';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

async function editarAdmin(id, fila, versionar = false) {
  const sesion = usuarioActivo;
  const panel = panelActivo;
  const opciones = await api('admin/opciones');
  if (sesion !== usuarioActivo || panel !== panelActivo) return;
  const form = document.createElement('form');
  const grid = document.createElement('div');
  grid.className = 'fields';
  const campo = (clave, tipo, valor, { requerido = true, max, step, lista, label = etiquetaCampo(clave) } = {}) => {
    const group = document.createElement('label');
    group.textContent = label;
    const input = document.createElement(tipo === 'select' ? tipo : 'input');
    input.name = clave;
    input.required = requerido;
    if (input instanceof HTMLInputElement) {
      input.type = tipo;
      if (step) input.step = step;
    }
    if (max) input.maxLength = max;
    if (lista) input.append(new Option(requerido ? (lista.length ? 'Selecciona' : 'Sin opciones disponibles')
      : clave === 'combustible' ? 'Todos los combustibles' : 'Todos / sin valor', ''),
      ...lista.map(o => new Option(o.nombre ?? o, o.id ?? o)));
    if (tipo === 'datetime-local') input.step = 1;
    input.value = valor ?? '';
    group.append(input);
    grid.append(group);
  };
  let endpoint = 'admin/' + id;
  let method = 'POST';
  const datetimeLocal = clave => fila?.[clave]?.slice(0, 19);
  const ahoraBolivia = new Date(Date.now() - 4 * 3600000 - 60000).toISOString().slice(0, 19);
  if (id === 'reglas') {
    if (fila) { endpoint += '/' + fila.id; method = 'PUT'; }
    campo('descripcion', 'text', fila?.descripcion, { max: 250, requerido: false });
    campo('tipo', 'select', fila?.id_tipo_regla, { lista: opciones.tipo });
    if (fila?.combustibles_asociados > 1) {
      const resumen = document.createElement('p');
      resumen.textContent = 'Combustibles asociados: ' + fila.combustible;
      grid.append(resumen);
    } else {
      campo('combustible', 'select', fila?.id_combustible, { lista: opciones.combustible, requerido: false });
    }
    campo('categoria', 'select', fila?.id_tipo_vehiculo, { lista: opciones.categoria, requerido: false });
    campo('periodo', 'select', fila?.id_tipo_periodo, { lista: opciones.periodo, requerido: false });
    campo('uso', 'select', fila?.id_tipo_uso, { lista: opciones.uso, requerido: false });
    campo('departamento', 'select', fila?.id_departamento, { lista: opciones.departamento, requerido: false });
    campo('zona', 'select', fila?.zona, { lista: [...new Set(['URBANA', 'RURAL', ...(fila?.zona ? [fila.zona] : [])])], requerido: false });
    campo('umbral', 'number', fila?.umbral, { step: '.01' });
    campo('tipo_limite', 'select', fila?.tipo_limite ?? 'INDIVIDUAL', { lista: ['INDIVIDUAL'] });
    campo('accion', 'select', fila?.accion ?? 'GENERAR_ALERTA', { lista: ['GENERAR_ALERTA', 'COBRAR_EXCEDENTE'] });
    const ayuda = document.createElement('p');
    ayuda.className = 'muted';
    ayuda.textContent = 'Alertas: GENERAR_ALERTA conserva la venta y notifica. Volumen: litros; frecuencia/estaciones/vehículos: conteo; capacidad: porcentaje (200 = doble); consumo esperado: porcentaje adicional (50 = +50%); geolocalización: factor del tiempo mínimo (1 = 100%). Selecciona período para reglas temporales. CUPO_SUBVENCIONADO usa COBRAR_EXCEDENTE y período de 7 días; si no hay regla particular se aplica el cupo por tipo y cilindrada.';
    grid.append(ayuda);
    const politicas = {
      CAPACIDAD_TANQUE: ['Porcentaje de capacidad por carga', 'Ejemplo: 80 alerta por encima del 80%. Superar el 100% se bloquea antes de despachar.', false],
      LIMITE_VOLUMEN: ['Litros acumulados', 'Ejemplo: 40 L en 24 horas; alerta al superar 40, no al igualarlo.', true],
      LIMITE_FRECUENCIA: ['Número de cargas', 'Ejemplo: 1; la segunda carga en la ventana genera alerta.', true],
      MAX_VEHICULOS: ['Número de vehículos del titular', 'Cuenta titularidades vigentes, no vehículos utilizados durante un período.', false],
      GEOLOCALIZACION: ['Factor del tiempo mínimo', 'Ejemplo: 1 compara con el 100% del tiempo mínimo del trayecto.', true],
      CAPACIDAD_ACUMULADA: ['Porcentaje de capacidad acumulada', 'Ejemplo: 200 y período 24 horas. Alerta cuando la suma supera dos capacidades.', true],
      CONSUMO_ESPERADO: ['Porcentaje adicional al esperado', 'Ejemplo: 50 alerta por encima de 1,5 veces la referencia vigente.', true],
      CONCENTRACION_PROPIETARIO: ['Litros entre varios vehículos', 'Acumula adquisiciones de vehículos pertenecientes al mismo titular en la fecha de la carga.', true],
      MULTIPLES_ESTACIONES: ['Número de estaciones distintas', 'Ejemplo: 1; una segunda estación en la ventana genera alerta.', true],
      CUPO_SUBVENCIONADO: ['Litros subvencionados', 'Divide el cobro; no genera una alerta por sí sola.', true],
    };
    const configurarTipo = () => {
      const nombre = opciones.tipo.find(t => String(t.id) === grid.querySelector('[name=tipo]').value)?.nombre;
      const [rotulo, texto, temporal] = politicas[nombre] || ['Umbral', 'Selecciona un tipo de regla.', false];
      const umbral = grid.querySelector('[name=umbral]');
      umbral.parentNode.firstChild.textContent = rotulo;
      const conteo = ['LIMITE_FRECUENCIA','MAX_VEHICULOS','MULTIPLES_ESTACIONES'].includes(nombre);
      umbral.min = conteo ? '1' : '.01';
      umbral.step = conteo ? '1' : '.01';
      const periodo = grid.querySelector('[name=periodo]');
      periodo.required = temporal;
      periodo.disabled = !temporal;
      if (!temporal) periodo.value = '';
      const accion = grid.querySelector('[name=accion]');
      const valor = nombre === 'CUPO_SUBVENCIONADO' ? 'COBRAR_EXCEDENTE' : 'GENERAR_ALERTA';
      accion.replaceChildren(new Option(valor, valor));
      ayuda.textContent = texto + ' La fecha y hora se interpretan en Bolivia (UTC−04:00).';
    };
    grid.querySelector('[name=tipo]').addEventListener('change', configurarTipo);
    configurarTipo();
    campo('estado', 'select', fila?.estado ?? 'ACTIVA', { lista: ['ACTIVA', 'INACTIVA'] });
  } else {
    campo('combustible', 'select', fila?.id_combustible, { lista: opciones.combustible });
    campo('tarifa', 'select', fila?.id_tipo_tarifa, { lista: opciones.tarifa });
    campo('precio_bs', 'number', fila?.precio_bs, { step: '.0001' });
  }
  campo('desde', 'datetime-local', id === 'reglas' && !versionar ? (datetimeLocal('vigente_desde') || ahoraBolivia) : new Date(Date.now() - 4 * 3600000 + 60000).toISOString().slice(0, 19));
  campo('hasta', 'datetime-local', id === 'reglas' && !versionar ? datetimeLocal('vigente_hasta') : null, { requerido: false });
  const error = document.createElement('p');
  error.className = 'error';
  error.setAttribute('role', 'status');
  const guardar = document.createElement('button');
  guardar.type = 'submit';
  guardar.className = 'primary';
  guardar.textContent = 'Guardar';
  form.append(grid, error, guardar);
  form.onsubmit = async event => {
    event.preventDefault();
    if (guardar.disabled) return;
    guardar.disabled = true;
    error.textContent = '';
    const body = valoresFiltro(form);
    if (id === 'reglas') for (const clave of ['combustible','categoria','periodo','uso','departamento','zona']) {
      if (form.elements[clave]) body[clave] = body[clave] || null;
    }
    if (versionar) body.versionar = true;
    if (id === 'precios' && fila) body.reemplaza = fila.id;
    try {
      const resultado = await api(endpoint, { method, body: JSON.stringify(body) });
      if (usuarioActivo !== sesion) return;
      if (form.isConnected) el('detalle-fila').close();
      mensaje(resultado.mensaje);
      if (panelActivo === panel) await ejecutar(() => cargarAdmin(id));
    } catch (e) {
      error.textContent = e.message;
    } finally {
      guardar.disabled = false;
    }
  };
  abrirFicha(({ reglas: versionar ? 'Nueva versión de regla' : fila ? 'Editar regla' : 'Crear regla',
    precios: fila ? 'Reemplazar precio' : 'Registrar precio' })[id], null, [form]);
}
