'use strict';

const territorio = (() => {
  const nodo = id => document.getElementById(id);
  const colores = { alta: '#B91C1C', media: '#B45309', normal: '#15803D' };
  const riesgo = e => e.alta ? 'alta' : e.alertas ? 'media' : 'normal';
  const validas = (lat, lon) => Number.isFinite(lat) && Number.isFinite(lon) &&
    Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
  function ubicacion(e) {
    if (validas(e.latitud, e.longitud)) return [e.latitud, e.longitud];
    if (validas(e.latitud_municipio, e.longitud_municipio)) return [e.latitud_municipio, e.longitud_municipio];
    return null;
  }
  const etiqueta = e => e.nombre + ' · ' + e.municipio + ' · ' + e.codigo;
  const fecha = d => d.toISOString().slice(0, 10);
  const inicio = [[-22.9, -69.7], [-9.6, -57.4]];
  let seguirHoy = true, mapaCentrado = false;
  let firmaDatos;
  let mapa, puntos, estaciones = [], estacion, bomba = '', datos, ultimaConsulta, version = 0, versionMapa = 0;
  const opcion = (nombre, valor) => new Option(nombre, valor);

  function iniciarMapa() {
    if (!mapa) {
      mapa = L.map('mapa-bolivia', { scrollWheelZoom: true }).fitBounds(inicio);
      const base = L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
        maxZoom: 19, attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
      }).addTo(mapa);
      base.on('tileerror', () => {
        nodo('mapa-aviso').textContent = 'El mapa de fondo no está disponible. Puedes seleccionar una estación en la lista.';
      });
      puntos = L.layerGroup().addTo(mapa);
    }
    mapa.invalidateSize();
  }

  function dibujarMapa() {
    const texto = nodo('mapa-buscar').value.trim().toLocaleLowerCase();
    const nivel = nodo('mapa-riesgo').value;
    const visibles = estaciones.filter(e => (!nivel || riesgo(e) === nivel) &&
      (etiqueta(e) + ' ' + e.departamento).toLocaleLowerCase().includes(texto));
    puntos.clearLayers();
    const selector = nodo('mapa-estacion');
    const opciones = visibles.includes(estacion) || !estacion ? visibles : [estacion, ...visibles];
    selector.replaceChildren(opcion('Vista general', ''), ...opciones.map(e => opcion(etiqueta(e), e.id)));
    selector.value = estacion?.id ?? '';
    const grupos = new Map();
    for (const e of visibles) {
      const coords = ubicacion(e);
      if (!coords) continue;
      const clave = coords.join(',');
      if (!grupos.has(clave)) grupos.set(clave, []);
      grupos.get(clave).push(e);
    }
    if (!mapaCentrado && grupos.size) {
      mapa.fitBounds([...grupos.values()].map(grupo => ubicacion(grupo[0])), {padding: [25, 25], maxZoom: 13});
      mapaCentrado = true;
    }
    for (const grupo of grupos.values()) {
      const e = grupo[0];
      const elegido = grupo.some(s => s.id === estacion?.id);
      const nivelGrupo = grupo.some(s => s.alta) ? 'alta' : grupo.some(s => s.alertas) ? 'media' : 'normal';
      const aproximada = grupo.some(s => !validas(s.latitud, s.longitud) || s.origen_ubicacion !== 'VERIFICADA');
      const marca = L.circleMarker(ubicacion(e), {
        radius: elegido ? 10 : 7, color: elegido ? '#082844' : '#fff', weight: 2,
        fillColor: colores[nivelGrupo], fillOpacity: 1, dashArray: aproximada ? '3 2' : undefined
      }).addTo(puntos);
      const ayuda = document.createElement('span');
      ayuda.textContent = grupo.map(s => s.nombre + ' · ' + s.departamento + ' / ' + s.municipio +
        ' · ' + s.alertas + ' alertas activas · ' + s.observados + ' surtidores con alerta').join('\n');
      ayuda.style.whiteSpace = 'pre-line';
      marca.bindTooltip(ayuda);
      if (grupo.length === 1) marca.on('click', () => seleccionar(e));
      else {
        const lista = document.createElement('div');
        lista.className = 'estaciones-en-punto';
        for (const s of grupo) {
          const boton = document.createElement('button');
          boton.textContent = s.nombre + ' · ' + s.alertas + ' alertas';
          boton.onclick = () => { mapa.closePopup(); seleccionar(s); };
          lista.append(boton);
        }
        marca.bindPopup(lista);
      }
      marca.on('mouseover', () => marca.setRadius(11)).on('mouseout', () => marca.setRadius(elegido ? 10 : 7));
    }
    nodo('mapa-resumen').textContent = visibles.length + ' estaciones · Verde: sin alertas activas. Ámbar: otras activas. Rojo: altas o críticas.';
  }

  function seleccionar(e) {
    estacion = e;
    bomba = '';
    if (e && ubicacion(e)) mapa.setView(ubicacion(e), validas(e.latitud, e.longitud) ? 13 : 10);
    else mapa.fitBounds(inicio);
    dibujarMapa();
    cargarDetalle();
  }

  function serie() {
    const unidad = nodo('mapa-unidad').value;
    const filas = datos.volumen.filter(v => v.unidad === unidad);
    const grafico = nodo('comparativa');
    grafico.replaceChildren();
    const previas = filas.filter(v => v.dia.slice(0, 10) < datos.desde);
    const normal = previas.length ? previas.reduce((s, v) => s + v.real, 0) / 28 : null;
    const reales = new Map(filas.map(v => [v.dia.slice(0, 10), v.real]));
    const alertas = new Map(datos.dias_alerta.map(v => [v.dia.slice(0, 10), v.total]));
    const dias = [];
    for (let d = new Date(datos.desde); fecha(d) <= datos.hasta; d.setUTCDate(d.getUTCDate() + 1)) {
      const dia = fecha(d);
      dias.push([dia, reales.get(dia) ?? 0, normal, alertas.get(dia) ?? 0]);
    }
    tabla('serie-tabla', ['Día', 'Abastecido (' + unidad + ')', 'Promedio previo (' + unidad + '/día)', 'Alertas del ámbito'], filas.length ?
      dias.map(([d, r, n, a]) => [d, formato.format(r), n === null ? 'Sin referencia' : formato.format(n), a]) : []);
    if (!filas.length) { grafico.textContent = 'Sin despachos para comparar.'; return; }
    const max = Math.max(1, normal ?? 0, ...dias.map(d => d[1]));
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 740 170');
    svg.setAttribute('role', 'img');
    svg.setAttribute('aria-label', 'Serie de despachos en ' + unidad + '. Valores disponibles en la tabla diaria.');
    const x = i => 65 + i * 655 / Math.max(1, dias.length - 1);
    const y = v => 138 - 120 * v / max;
    function trazo(tag, attrs, texto) {
      const p = document.createElementNS(svg.namespaceURI, tag);
      for (const [k, v] of Object.entries(attrs)) p.setAttribute(k, v);
      if (texto) p.textContent = texto;
      svg.append(p);
    }
    for (const v of [0, max / 2, max]) {
      trazo('line', {x1: 65, x2: 720, y1: y(v), y2: y(v), stroke: '#DCE3EC'});
      trazo('text', {x: 58, y: y(v) + 4, 'text-anchor': 'end'}, formato.format(v));
    }
    trazo('polyline', {points: dias.map((d,i) => x(i) + ',' + y(d[1])).join(' '), fill: 'none', stroke: '#088779', 'stroke-width': 3});
    if (normal !== null) trazo('line', {x1: 65, x2: 720, y1: y(normal), y2: y(normal), stroke: '#B45309', 'stroke-width': 2, 'stroke-dasharray': '6 4'});
    dias.forEach((d,i) => { if (d[3]) trazo('circle', {cx: x(i), cy: y(d[1]), r: 3, fill: '#B91C1C'}); });
    trazo('text', {x: 65, y: 162}, datos.desde);
    trazo('text', {x: 720, y: 162, 'text-anchor': 'end'}, datos.hasta);
    const leyenda = document.createElement('p');
    leyenda.className = 'muted';
    leyenda.textContent = 'Verde turquesa: abastecido (' + unidad + '). Rojo: días con alertas en la selección. ' +
      (normal === null ? 'Sin historial previo para calcular la referencia.' : 'Ámbar: promedio previo de ' + formato.format(normal) + ' ' + unidad + '.');
    grafico.append(svg, leyenda);
  }

  function render() {
    const pendientes = datos.alertas.filter(a => ['PENDIENTE','EN_REVISION','CONFIRMADA'].includes(a.estado))
      .reduce((s,a) => s+a.total,0);
    const kpis = [['Despachos del período', datos.kpis.despachos], ['Alertas del período aún activas', pendientes],
      ['Despachos con alerta', datos.kpis.observadas]];
    nodo('resumen-metricas').textContent = `${estacion?.nombre || 'Todas las estaciones'} · ${datos.desde} a ${datos.hasta} (Bolivia)` + (bomba ? ' · surtidor seleccionado' : '') + '. Una operación puede tener varias alertas; sus fechas de generación pueden diferir de la fecha del despacho.';
    nodo('totales').replaceChildren(...kpis.map(([nombre, valor]) => {
      const card = document.createElement('div');
      card.className = 'card metric';
      const label = document.createElement('span');
      label.textContent = nombre;
      const numero = document.createElement('strong');
      numero.textContent = formato.format(valor);
      card.append(label,numero);
      return card;
    }));
    const anterior = nodo('mapa-unidad').value;
    const unidades = [...new Set(datos.volumen.map(v => v.unidad))].sort();
    nodo('mapa-unidad').replaceChildren(...unidades.map(u => opcion(u,u)));
    if (unidades.includes(anterior)) nodo('mapa-unidad').value = anterior;
    serie();
    nodo('mapa-bomba').replaceChildren(opcion('Todos los surtidores',''), ...datos.surtidores.map(b => opcion(b.codigo,b.id)));
    nodo('mapa-bomba').value = bomba;
    nodo('titulo-alertas-mapa').textContent = datos.alertas.reduce((s,a) => s+a.total,0) + ' alertas en el período';
    tabla('mapa-desglose', ['Tipo','Regla','Nivel','Estado','Alertas'], datos.alertas.map(a =>
      [a.tipo,a.descripcion || a.regla,insignia(a.nivel),insignia(a.estado),a.total]));
    tabla('indicador-propietarios', ['Propietario','Vehículos','Volumen acumulado','Unidad','Operaciones'],
      datos.propietarios.map(p => [p.nombre,p.vehiculos,formato.format(p.volumen),p.unidad,p.operaciones]));
    renderReglas();
    tabla('indicador-volumen-estaciones', ['Estación','Combustible','Volumen','Unidad','Operaciones'],
      datos.volumen_estaciones.map(v => [v.estacion,v.combustible,formato.format(v.volumen),v.unidad,v.operaciones]));
    tabla('indicador-inventario', ['Estación','Tanque','Combustible','Recibido','Vendido','Saldo estimado','Unidad'],
      datos.inventario.map(i => [i.estacion,i.tanque,i.combustible,formato.format(i.recibidos),
        formato.format(i.vendidos),formato.format(i.saldo_estimado),i.unidad]));
    const diasSemana = ['', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    tabla('indicador-actividad', ['Día','Hora','Operaciones despachadas'],
      datos.actividad.map(a => [diasSemana[Number(a.dia_semana)] ?? a.dia_semana,
        String(a.hora).padStart(2, '0') + ':00',a.operaciones]));
    tabla('indicador-vehiculos', ['Placa','Categoría','Volumen abastecido','Unidad','Operaciones'],
      datos.vehiculos.map(v => [v.placa,v.categoria,formato.format(v.volumen),v.unidad,v.operaciones]));
    tabla('indicador-capacidad-doble', ['Placa','Categoría','Combustible','Capacidad (L)',
      'Máximo en menos de 24 h (L)','Veces la capacidad','Operaciones excedidas'],
      datos.capacidad_doble.map(v => [v.placa,v.categoria,v.combustible,formato.format(v.capacidad),
        formato.format(v.litros_maximos),formato.format(v.factor) + '×',v.operaciones_excedidas]));
    tabla('mapa-bombas', ['Surtidor','Combustible','Estado','Alertas activas'], datos.surtidores.map(b =>
      [b.codigo,b.combustible,insignia(b.estado),b.alertas]), undefined, i => elegirBomba(datos.surtidores[i].id));
    nodo('mapa-recientes').hidden = usuarioActivo.rol === 'analista';
    tabla('mapa-operaciones', ['Fecha','Operación','Surtidor','Combustible','Despacho','Alertas'], datos.operaciones.map(o =>
      [fechaVisible(o.fecha),o.id,o.surtidor,o.combustible,insignia(o.estado),o.alertas]));
    tabla('mapa-cilindradas',['Día','Categoría','Cilindrada (cc)','Abastecido','Unidad'],datos.cilindradas.map(c =>
      [c.dia.slice(0,10),c.categoria,c.cilindrada,formato.format(c.real),c.unidad]));
    tabla('mapa-categorias',['Categoría','Combustible','Unidad','Abastecido comparable','Referencia','Abastecido sin referencia'],
      datos.categorias.map(c => [c.categoria,c.combustible,c.unidad,
        formato.format(c.real_comparable ?? 0),formato.format(c.esperado ?? 0),formato.format(c.sin_referencia ?? 0)]));
    nodo('mapa-ver-alertas').hidden = !estacion || usuarioActivo.rol === 'analista';
    nodo('analitica-periodo').textContent = `Del ${datos.desde} al ${datos.hasta}, ambos incluidos (Bolivia). Los indicadores marcados como nacionales incluyen todas las estaciones, incluso al seleccionar una en el mapa.`;
    nodo('analitica-datos').hidden = false;
  }

  function renderReglas() {
    if (!datos) return;
    const todas = nodo('regla-operaciones-modo').value === 'todas';
    const titulo = todas ? 'Operaciones principales y vinculadas únicas' : 'Operaciones principales únicas';
    tabla('indicador-reglas', ['Regla','Alertas','Operaciones principales únicas',
      'Operaciones vinculadas como evidencia únicas',titulo],
    datos.reglas.map(r => [r.regla || `Regla ${r.id_regla}`,r.alertas,r.operaciones_principales,
      r.operaciones_vinculadas,r[todas ? 'operaciones_todas' : 'operaciones_principales']]));
  }

  function elegirBomba(id) { bomba = String(id); cargarDetalle(); }

  async function cargarDetalle() {
    const turno = ++version;
    nodo('analitica-reintentar').hidden = true;
    nodo('analitica-aviso').textContent = 'Consultando Oracle…';
    nodo('historico-periodo').hidden = nodo('historico-titulo').hidden = nodo('historico-nacional').hidden = Boolean(estacion);
    nodo('analisis-dashboard').hidden = Boolean(estacion) || usuarioActivo.rol !== 'administrador';
    nodo('volver-mapa').hidden = nodo('mapa-local').hidden = nodo('selector-bomba').hidden = !estacion;
    nodo('alcance-mapa').textContent = estacion?.nombre || 'Análisis nacional';
    nodo('ficha-mapa').textContent = estacion ? [estacion.codigo,estacion.departamento,estacion.municipio,estacion.estado,
      estacion.alertas + ' alertas activas'].join(' · ') : '';
    const params = new URLSearchParams({dias: nodo('mapa-dias').value});
    if (!seguirHoy && nodo('mapa-hasta').value) params.set('hasta',nodo('mapa-hasta').value);
    if (estacion) params.set('estacion',estacion.id);
    if (bomba) params.set('surtidor',bomba);
    const consulta = params.toString();
    const sesion = usuarioActivo;
    if (consulta !== ultimaConsulta) {
      firmaDatos = undefined;
      nodo('analitica-datos').hidden = true;
      nodo('totales').replaceChildren();
    }
    try {
      const result = await api('dashboard/analisis?' + params);
      if (turno !== version || sesion !== usuarioActivo || panelActivo !== 'dashboard') return;
      const firma = JSON.stringify(result);
      const cambiado = firma !== firmaDatos || consulta !== ultimaConsulta;
      datos = result;
      nodo('mapa-hasta').value = datos.hasta;
      ultimaConsulta = consulta;
      if (cambiado) conservarLectura(render);
      firmaDatos = firma;
      nodo('analitica-aviso').textContent = '';
    } catch (error) {
      if (turno !== version || sesion !== usuarioActivo) return;
      // Retain the last successful result and say that it could not be refreshed.
      nodo('analitica-aviso').textContent = 'No se pudo actualizar; los resultados visibles conservan el último corte. ' + error.message;
      nodo('analitica-reintentar').hidden = false;
    }
  }

  async function cargar() {
    const turno = ++versionMapa;
    try {
      const result = await api('dashboard/estaciones');
      if (turno !== versionMapa || panelActivo !== 'dashboard') return;
      const cambioMapa = !mapa || JSON.stringify(estaciones) !== JSON.stringify(result);
      estaciones = result;
      estacion = estaciones.find(e => e.id === estacion?.id);
      if (!estacion) bomba = '';
      iniciarMapa();
      if (cambioMapa) dibujarMapa();
      await cargarDetalle();
    } catch (e) {
      if (turno !== versionMapa) return;
      nodo('mapa-resumen').textContent = 'No se pudo actualizar el mapa. ' + e.message + ' Usa Actualizar datos para reintentar; se conserva la última consulta disponible.';
    }
  }

  function limpiarFiltroAlertas() {
    const label = nodo('alertas-estacion-elegida');
    label.hidden = true;
    label.querySelector('select').replaceChildren();
  }
  function limpiar() {
    ampliar(false);
    version++; versionMapa++; seguirHoy = true; firmaDatos = undefined;
    estacion = datos = ultimaConsulta = undefined; estaciones = []; bomba = '';
    mapa?.remove(); mapa = puntos = null;
    nodo('mapa-buscar').value = nodo('mapa-riesgo').value = nodo('mapa-hasta').value = '';
    nodo('mapa-dias').value = '30';
    nodo('analitica-datos').hidden = true;
    nodo('mapa-estacion').replaceChildren();
    for (const id of ['totales','por-tipo','por-propietario','por-regla','grafica-estados','grafica-tipo',
      'grafica-propietario','grafica-regla','comparativa','serie-tabla','mapa-bomba','mapa-desglose',
      'indicador-propietarios','indicador-reglas','indicador-volumen-estaciones','indicador-inventario',
      'indicador-actividad','indicador-vehiculos','indicador-capacidad-doble',
      'mapa-bombas','mapa-operaciones','mapa-cilindradas','mapa-categorias']) nodo(id).replaceChildren();
    nodo('regla-operaciones-modo').value = 'principal';
    nodo('resumen-metricas').textContent = '';
    nodo('alcance-mapa').textContent = 'Análisis nacional';
    for (const id of ['ficha-mapa','analitica-aviso','mapa-resumen','mapa-aviso']) nodo(id).textContent = '';
    limpiarFiltroAlertas();
  }
  nodo('mapa-buscar').oninput = nodo('mapa-riesgo').onchange = () => { if (puntos) dibujarMapa(); };
  nodo('mapa-estacion').onchange = e => seleccionar(estaciones.find(s => String(s.id) === e.target.value));
  nodo('mapa-bomba').onchange = e => elegirBomba(e.target.value);
  nodo('regla-operaciones-modo').onchange = renderReglas;
  nodo('mapa-dias').onchange = nodo('analitica-reintentar').onclick = cargarDetalle;
  nodo('mapa-hasta').onchange = () => { seguirHoy = !nodo('mapa-hasta').value; cargarDetalle(); };
  nodo('mapa-unidad').onchange = serie;
  nodo('centrar-mapa').onclick = () => mapa?.fitBounds(inicio);
  function ampliar(activo) {
    nodo('territorio').classList.toggle('mapa-ampliado', activo);
    nodo('ampliar-mapa').textContent = activo ? 'Reducir mapa' : 'Ampliar mapa';
    nodo('ampliar-mapa').setAttribute('aria-expanded', String(activo));
    requestAnimationFrame(() => mapa?.invalidateSize());
  }
  nodo('ampliar-mapa').onclick = () => ampliar(!nodo('territorio').classList.contains('mapa-ampliado'));
  document.addEventListener('keydown', e => {
    if (e.key === 'Escape' && nodo('territorio').classList.contains('mapa-ampliado')) ampliar(false);
  });
  nodo('volver-mapa').onclick = () => seleccionar(undefined);
  nodo('mapa-ver-alertas').onclick = () => ejecutar(async () => {
    const label = nodo('alertas-estacion-elegida');
    nodo('filtros-alertas').reset();
    label.querySelector('select').replaceChildren(opcion(etiqueta(estacion), estacion.id));
    label.hidden = false;
    consultaAlertas = {estacion_id: estacion.id};
    await mostrarPanel('alertas', true);
  });
  return { cargar, limpiar, limpiarFiltroAlertas };
})();
