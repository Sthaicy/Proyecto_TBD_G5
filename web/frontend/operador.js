const columnasVehiculo = 'placa marca modelo anio categoria combustible cilindrada capacidad propietario ci estado'.split(' ');
const estadosOperador = new Map();
const formatoBs = new Intl.NumberFormat('es-BO', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const formatoPrecio = new Intl.NumberFormat('es-BO', { minimumFractionDigits: 2, maximumFractionDigits: 4 });
let vehiculoDespacho, ofertasDespacho = [], sugerenciaTimer, solicitudDespacho = 0, solicitudSugerencias = 0;
let guardandoDespacho = false;
let solicitudAlta = 0;
let totalCotizado = 0;
let solicitudCotizacion = 0, timerCotizacion, cotizacionDespacho;
const pendientesDespachoStorage = 'fuel-pending-dispatches-v1';

function huellaDespacho(cobro) {
  return `${usuarioActivo.id}:${cobro.vehiculo}:${cobro.surtidor}:${Number(cobro.cantidad).toFixed(2)}:${Boolean(cobro.huella_confirmada)}`;
}

function leerPendientesDespacho() {
  const pendientes = JSON.parse(localStorage.getItem(pendientesDespachoStorage) || '{}');
  if (!pendientes || typeof pendientes !== 'object' || Array.isArray(pendientes)) {
    throw new Error('El registro de reintentos está dañado; no se enviará el despacho.');
  }
  return pendientes;
}

function claveIdempotencia(cobro) {
  try {
    const pendientes = leerPendientesDespacho();
    const huella = huellaDespacho(cobro);
    if (pendientes[huella] !== undefined) {
      if (typeof pendientes[huella] !== 'string' || !/^[a-f0-9]{32}$/.test(pendientes[huella])) {
        throw new Error('La clave guardada para reintentar no es válida.');
      }
      return pendientes[huella];
    }
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    const clave = [...bytes].map(byte => byte.toString(16).padStart(2, '0')).join('');
    pendientes[huella] = clave;
    localStorage.setItem(pendientesDespachoStorage, JSON.stringify(pendientes));
    return clave;
  } catch {
    throw new Error('No se pudo guardar una clave segura para reintentar sin duplicar la venta.');
  }
}

function quitarClaveIdempotencia(cobro) {
  const pendientes = leerPendientesDespacho();
  delete pendientes[huellaDespacho(cobro)];
  if (Object.keys(pendientes).length) {
    localStorage.setItem(pendientesDespachoStorage, JSON.stringify(pendientes));
  } else {
    localStorage.removeItem(pendientesDespachoStorage);
  }
}

function placaNormalizada(placa) {
  return placa.trim().toUpperCase().replace(/[ -]/g, '');
}

function fichaVehiculoOperador(fila) {
  const { id, propietario_id, ...datos } = fila;
  return datos;
}

function limpiarDespacho(limpiarPlaca = true) {
  ++solicitudDespacho;
  ++solicitudSugerencias;
  clearTimeout(sugerenciaTimer);
  if (limpiarPlaca) {
    el('buscar-despacho').reset();
  }
  el('placas-sugeridas').replaceChildren();
  el('registro').reset();
  el('campos-despacho').disabled = true;
  el('oferta').replaceChildren(new Option('Busca un vehículo', ''));
  actualizarMonto();
  el('ficha-despacho').replaceChildren();
  el('estado-despacho').textContent = '';
  el('monto-despacho').textContent = '';
  el('resultado-despacho').textContent = '';
  el('indicacion-despacho').textContent = '';
  vehiculoDespacho = null;
  ofertasDespacho = [];
}

function sugerirPlacas() {
  limpiarDespacho(false);
  const q = placaNormalizada(el('placa-despacho').value);
  if (q.length < 2) return;
  const solicitud = solicitudSugerencias;
  const sesion = usuarioActivo;
  sugerenciaTimer = setTimeout(async () => {
    const vigente = () => solicitud === solicitudSugerencias && sesion === usuarioActivo
      && panelActivo === 'despacho';
    try {
      const datos = await api(`operador/placas?${new URLSearchParams({ q })}`);
      if (vigente()) el('placas-sugeridas').replaceChildren(...datos.map(({ placa }) => new Option(placa)));
    } catch (error) {
      if (vigente()) el('estado-despacho').textContent = `${error.message} Pulsa Buscar para reintentar.`;
    }
  }, 240);
}

async function buscarDespacho(placa) {
  if (guardandoDespacho) return;
  limpiarDespacho(false);
  const solicitud = solicitudDespacho;
  const sesion = usuarioActivo;
  const vigente = () => solicitud === solicitudDespacho && sesion === usuarioActivo && panelActivo === 'despacho';
  el('estado-despacho').textContent = 'Consultando vehículo y tarifas…';
  try {
    const { vehiculo, ofertas } = await api(`operador/despacho?${new URLSearchParams({ placa })}`);
    if (!vigente()) return;
    vehiculoDespacho = vehiculo;
    ofertasDespacho = [...new Map(ofertas.map(oferta => [oferta.surtidor, oferta])).values()];
    el('placa-despacho').value = vehiculo.placa;
    el('ficha-despacho').replaceChildren(imagenVehiculo(vehiculo), fichaDetalle(fichaVehiculoOperador(vehiculo)));
    el('estado-despacho').textContent = '';
    if (!ofertas.length) {
      el('indicacion-despacho').textContent = vehiculo.estado !== 'ACTIVO' ? 'El vehículo está inactivo.'
        : !vehiculo.propietario_id ? 'El vehículo requiere titularidad vigente en RUAT.'
        : 'La estación no tiene un surtidor compatible con precio vigente para este vehículo.';
      return;
    }
    el('indicacion-despacho').textContent = '';
    el('oferta').replaceChildren(...(ofertasDespacho.length > 1 ? [new Option('Selecciona surtidor', '')] : []),
      ...ofertasDespacho.map(o => new Option(`${o.codigo} · ${o.combustible}`, o.surtidor)));
    el('campos-despacho').disabled = false;
    actualizarMonto();
    (ofertasDespacho.length === 1 ? el('registro').elements.cantidad : el('oferta')).focus();
  } catch (error) {
    if (!vigente()) return;
    el('estado-despacho').textContent = error.message;
    if (error.status === 404) {
      el('estado-despacho').textContent = 'Placa no registrada. Solicita el registro al administrador.';
    }
  }
}

function ofertaSeleccionada() {
  return ofertasDespacho.find(o => String(o.surtidor) === el('oferta').value);
}

function actualizarMonto() {
  const solicitud = ++solicitudCotizacion;
  clearTimeout(timerCotizacion);
  cotizacionDespacho = null;
  const oferta = ofertaSeleccionada();
  const input = el('registro').elements.cantidad;
  const cantidad = input.valueAsNumber;
  el('unidad-oferta').textContent = oferta ? `Unidad: ${oferta.unidad}` : '';
  const aviso = oferta?.capacidad && cantidad > oferta.capacidad
    ? `La cantidad supera la capacidad registrada de ${formato.format(oferta.capacidad)} L. Puedes registrar la venta. El exceso será evaluado por las reglas activas de alertas.` : '';
  el('alerta-capacidad').textContent = aviso;
  const boton = el('registro').querySelector('[type="submit"]');
  boton.disabled = true;
  const monto = el('monto-despacho');
  const tramos = el('tramos-despacho');
  monto.textContent = '';
  tramos.hidden = true;
  tramos.replaceChildren();
  if (!vehiculoDespacho || !oferta || !input.validity.valid || guardandoDespacho || el('campos-despacho').disabled) return;
  const sesion = usuarioActivo;
  const body = { vehiculo: vehiculoDespacho.id, surtidor: oferta.surtidor, cantidad: input.value, huella_confirmada: el('huella-confirmada').checked };
  monto.textContent = 'Calculando el cobro…';
  timerCotizacion = setTimeout(async () => {
    const vigente = () => sesion === usuarioActivo && solicitud === solicitudCotizacion;
    try {
      const resultado = await api('cargas/cotizacion', { method: 'POST', body: JSON.stringify(body),
        signal: AbortSignal.timeout(20000) });
      if (!vigente()) return;
      cotizacionDespacho = { ...body, cotizacion: resultado.cotizacion };
      totalCotizado = resultado.total_bs;
      const totalEtiqueta = document.createElement('span');
      totalEtiqueta.textContent = 'Total a cobrar';
      const totalValor = document.createElement('strong');
      totalValor.textContent = `${formatoBs.format(resultado.total_bs)} Bs`;
      monto.replaceChildren(totalEtiqueta, totalValor);
      const tarjeta = (titulo, valor, detalle, clase = '') => {
        const card = document.createElement('div');
        card.className = `cobro-tarjeta ${clase}`;
        const label = document.createElement('span'); label.textContent = titulo;
        const importe = document.createElement('strong'); importe.textContent = valor;
        const nota = document.createElement('small'); nota.textContent = detalle;
        card.append(label, importe, nota);
        return card;
      };
      tramos.replaceChildren(...['SUBVENCIONADO', 'INTERNACIONAL'].map(codigo => {
        const tramo = resultado.tramos.find(t => t.codigo === codigo);
        return tarjeta(codigo === 'SUBVENCIONADO' ? 'Subvencionado' : 'Internacional',
          `${formatoBs.format(tramo?.monto_bs ?? 0)} Bs`,
          tramo ? `${formato.format(tramo.cantidad)} ${resultado.unidad} · ${formatoPrecio.format(tramo.precio_bs)} Bs/${resultado.unidad}` : 'Sin importe en esta tarifa');
      }));
      if (resultado.limite_subvencionado !== null && resultado.limite_subvencionado !== undefined) {
        const cupo = document.createElement('section'); cupo.className = 'cupo-resumen';
        const titulo = document.createElement('h3'); titulo.textContent = 'Cupo semanal';
        const tarjetas = document.createElement('div'); tarjetas.className = 'cupo-tarjetas';
        tarjetas.append(
          tarjeta('Límite', `${formato.format(resultado.limite_subvencionado)} L`, 'Lunes a domingo'),
          tarjeta('Utilizado', `${formato.format(resultado.consumido_subvencionado)} L`, 'A precio subvencionado'),
          tarjeta('Disponible', `${formato.format(resultado.disponible_subvencionado)} L`, 'Antes de esta venta', 'cupo-disponible')
        );
        cupo.append(titulo, tarjetas); tramos.append(cupo);
      }
      tramos.hidden = false;
      boton.disabled = false;
    } catch (error) {
      if (vigente()) monto.textContent = error.name === 'TimeoutError' ? 'El cálculo tardó demasiado. Pulsa Actualizar cobro.' : error.message;
    }
  }, 220);
}

async function registrarDespacho() {
  if (guardandoDespacho || !cotizacionDespacho || el('campos-despacho').disabled) return;
  const sesion = usuarioActivo;
  const cobro = cotizacionDespacho;
  if (!window.confirm(`¿Confirmas haber cobrado ${formatoBs.format(totalCotizado)} Bs? Se registrará la venta y descontará el inventario.`)) return;
  let idempotencyKey;
  try {
    idempotencyKey = claveIdempotencia(cobro);
  } catch (error) {
    const estado = el('resultado-despacho');
    estado.dataset.aviso = 'true';
    estado.textContent = error.message;
    return;
  }
  guardandoDespacho = true;
  el('buscar-despacho').toggleAttribute('inert', true);
  el('registro').toggleAttribute('inert', true);
  el('resultado-despacho').textContent = '';
  try {
    const resultado = await api('cargas', {
      method: 'POST',
      body: JSON.stringify({ ...cobro, cobro_confirmado: true, idempotency_key: idempotencyKey }),
    });
    if (sesion !== usuarioActivo) return;
    quitarClaveIdempotencia(cobro);
    const estado = el('resultado-despacho');
    estado.dataset.aviso = 'false';
    const capacidad = resultado.alerta_capacidad
      ? 'Exceso de capacidad aceptado y marcado para fiscalización.'
      : resultado.exceso_capacidad
        ? 'Exceso de capacidad aceptado, pero la regla activa no generó alerta de fiscalización.'
        : '';
    const tipos = (resultado.alertas || []).map(a => `${a.tipo} (${a.nivel})`).join(', ');
    const pendientes = (resultado.no_evaluables || []).map(a => `${a.tipo}: ${a.motivo}`).join(' · ');
    estado.textContent = `Cobro confirmado por el operador. Venta ${resultado.id} guardada. ${capacidad} Total: ${formatoBs.format(resultado.monto_bs)} Bs. Alertas: ${resultado.alertas_generadas ?? 0}. `
      + (tipos ? `Detectadas: ${tipos}. ` : 'Sin alertas en esta venta. ')
      + (pendientes ? `Reglas sin evaluar: ${pendientes}` : '');
    el('registro').elements.cantidad.value = '';
    actualizarMonto();
  } catch (error) {
    if (sesion !== usuarioActivo) return;
    if (!error.status || error.status >= 500) {
      const estado = el('resultado-despacho');
      estado.dataset.aviso = 'true';
      estado.textContent = `${error.message} Consulta el historial antes de volver a enviar el despacho.`;
      el('campos-despacho').disabled = true;
      return;
    }
    const estado = el('resultado-despacho');
    estado.dataset.aviso = 'true';
    estado.textContent = `Intento rechazado: ${error.message}`;
    cotizacionDespacho = null;
    el('registro').querySelector('[type="submit"]').disabled = true;
  } finally {
    guardandoDespacho = false;
    el('buscar-despacho').removeAttribute('inert');
    el('registro').removeAttribute('inert');
  }
}

async function cargarOpcionesAlta() {
  const solicitud = ++solicitudAlta;
  const sesion = usuarioActivo;
  const form = el('form-alta-vehiculo');
  const status = el('estado-alta-vehiculo');
  const boton = form.querySelector('[type="submit"]');
  boton.disabled = true;
  status.textContent = 'Cargando opciones…';
  try {
    const opciones = await api('admin/alta-vehiculo/opciones');
    if (solicitud !== solicitudAlta || sesion !== usuarioActivo) return;
    for (const [campo, filas] of Object.entries(opciones)) {
      const select = form.elements[campo];
      const anterior = select.value;
      select.replaceChildren(new Option('Selecciona', ''), ...filas.map(f => new Option(f.nombre, f.id)));
      if (filas.some(f => String(f.id) === anterior)) select.value = anterior;
    }
    const disponibles = Object.values(opciones).every(filas => filas.length);
    status.textContent = disponibles ? '' : 'Faltan opciones de catálogo.';
    boton.disabled = !disponibles;
  } catch (error) {
    if (solicitud === solicitudAlta && sesion === usuarioActivo) status.textContent = error.message;
  }
}

async function guardarVehiculoNuevo(data) {
  const sesion = usuarioActivo;
  const status = el('estado-alta-vehiculo');
  status.textContent = 'Guardando vehículo…';
  try {
    const body = Object.fromEntries([...data].filter(([, valor]) => valor.trim()));
    const resultado = await api('admin/alta-vehiculo', { method: 'POST', body: JSON.stringify(body) });
    if (sesion !== usuarioActivo) return;
    el('form-alta-vehiculo').reset();
    status.textContent = `Vehículo ${resultado.placa} registrado correctamente.`;
    await cargarAdmin('vehiculos', {}, 0);
  } catch (error) {
    if (sesion === usuarioActivo) status.textContent = error.message;
  }
}

async function iniciarConPlaca(placa) {
  if (guardandoDespacho) return;
  el('detalle-fila').close();
  limpiarDespacho();
  el('placa-despacho').value = placa;
  await mostrarPanel('despacho', true);
  await buscarDespacho(placa);
}

function verVehiculoOperador(fila) {
  const acciones = fila.estado === 'ACTIVO' && fila.propietario_id
    ? [imagenVehiculo(fila), botonAdmin('Registrar abastecimiento', () => ejecutar(() => iniciarConPlaca(fila.placa)))] : [imagenVehiculo(fila)];
  abrirFicha(`Vehículo · ${fila.placa}`, fichaVehiculoOperador(fila), acciones);
}

async function verPropietarioOperador(fila) {
  const sesion = usuarioActivo;
  const contenido = document.createElement('div');
  contenido.innerHTML = '<h3>Vehículos con titularidad vigente</h3><div id="vehiculos-vinculados-operador" role="status">Consultando vehículos…</div>';
  abrirFicha(fila.propietario, { ci: fila.ci, vehiculos: fila.vehiculos }, [contenido]);
  try {
    const datos = await api(`operador/propietarios/${fila.id}/vehiculos`);
    if (sesion !== usuarioActivo || !contenido.isConnected || !el('detalle-fila').open) return;
    const claves = ['placa', 'categoria', 'combustible', 'capacidad', 'titular_desde', 'titular_hasta', 'estado'];
    tabla('vehiculos-vinculados-operador', claves.map(etiquetaCampo),
      datos.map(v => claves.map(clave => valorDetalle(clave, v[clave]))),
      'Sin vehículos vigentes en el alcance de esta estación.', i => verVehiculoOperador(datos[i]));
  } catch (error) {
    if (contenido.isConnected) contenido.lastElementChild.textContent = error.message;
  }
}

async function consultarOperador(id, consulta = estadosOperador.get(id).consulta, offset = estadosOperador.get(id).offset) {
  const estado = estadosOperador.get(id);
  const solicitud = ++estado.solicitud;
  const sesion = usuarioActivo;
  const status = el(`estado-${id}`);
  const lista = `lista-${id}`;
  const propietario = id === 'consulta-propietario';
  const claves = propietario ? ['propietario', 'ci', 'vehiculos'] : columnasVehiculo;
  if (!Object.keys(consulta).length) {
    status.textContent = propietario ? 'Ingresa un CI, nombre o placa.' : 'Ingresa una placa o selecciona un filtro.';
    el(lista).replaceChildren();
    Object.assign(estado, { consulta, offset });
    return;
  }
  status.textContent = 'Buscando…';
  try {
    const datos = await api(`operador/${propietario ? 'propietarios' : 'vehiculos'}?${new URLSearchParams({ ...consulta, offset })}`);
    if (solicitud !== estado.solicitud || sesion !== usuarioActivo) return;
    Object.assign(estado, { consulta, offset });
    status.textContent = '';
    tabla(lista, claves.map(etiquetaCampo), datos.map(fila => claves.map(clave => valorDetalle(clave, fila[clave]))),
      'Sin coincidencias para tu estación.', i => propietario ? verPropietarioOperador(datos[i]) : verVehiculoOperador(datos[i]));
    paginacion(lista, offset, datos.length, delta => consultarOperador(id, consulta, offset + delta * paginaTamano));
  } catch (error) {
    if (solicitud === estado.solicitud && sesion === usuarioActivo) {
      status.textContent = `${error.message} Pulsa Buscar para reintentar.`;
    }
  }
}

function prepararOperador() {
  for (const [id, titulo, filtros] of [
    ['consulta-vehiculo', 'Consultar vehículo', ['placa', 'marca', 'categoria', 'combustible', 'estado']],
    ['consulta-propietario', 'Consultar propietario', ['q']],
  ]) {
    const section = document.createElement('section');
    section.id = id;
    section.hidden = true;
    section.setAttribute('aria-labelledby', `titulo-${id}`);
    section.innerHTML = `
      <div class="section-head"><h1 id="titulo-${id}" tabindex="-1">${titulo}</h1></div>
      <article class="card">
        <form id="filtros-${id}"><div class="fields"></div>
          <div class="filter-actions"><button type="submit" class="primary">Buscar</button>
          <button id="limpiar-${id}" type="button">Limpiar</button></div></form>
        <p id="estado-${id}" class="muted" role="status"></p><div id="lista-${id}"></div>
      </article>`;
    el('despacho').after(section);
    const form = el(`filtros-${id}`);
    form.querySelector('.fields').append(...filtros.map(clave => filtroCampo(clave, '', id)));
    if (id === 'consulta-propietario') {
      form.elements.q.minLength = 2;
      form.elements.q.required = true;
    }
    estadosOperador.set(id, { consulta: {}, offset: 0, solicitud: 0 });
    submit(form.id, () => consultarOperador(id, valoresFiltro(form), 0));
    el(`limpiar-${id}`).onclick = () => {
      form.reset();
      consultarOperador(id, {}, 0);
    };
  }
  el('campos-historial').append(...['desde', 'hasta', 'placa', 'titular', 'combustible', 'estado']
    .map(campo => filtroCampo(campo, '', 'historial-operador')));
  el('placa-despacho').oninput = sugerirPlacas;
  el('limpiar-despacho').onclick = () => { limpiarDespacho(); el('placa-despacho').focus(); };
  el('oferta').onchange = actualizarMonto;
  el('huella-confirmada').onchange = actualizarMonto;
  el('registro').elements.cantidad.oninput = () => {
    el('resultado-despacho').textContent = '';
    actualizarMonto();
  };
  const altaAdmin = document.createElement('article');
  altaAdmin.className = 'card';
  altaAdmin.append(el('plantilla-alta-vehiculo').content.cloneNode(true));
  el('vehiculos').insertBefore(altaAdmin, el('vehiculos').querySelector('.card'));
  el('alta-vehiculo-admin').ontoggle = () => {
    if (el('alta-vehiculo-admin').open) {
      cargarOpcionesAlta();
    }
  };
  el('recargar-alta-vehiculo').onclick = cargarOpcionesAlta;
  submit('form-alta-vehiculo', guardarVehiculoNuevo);
  submit('buscar-despacho', data => buscarDespacho(data.get('placa').trim()));
  el('actualizar-cobro').onclick = actualizarMonto;
  el('registro').onsubmit = event => {
    event.preventDefault();
    registrarDespacho();
  };
}
