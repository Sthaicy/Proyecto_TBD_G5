const el = id => document.getElementById(id);
const formato = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
let usuarioActivo, catalogos = { vehiculos: [], ofertas: [] }, cargas = [], alertas = [];
let alertaAbierta, offset = 0, alertOffset = 0;
const panelesPorRol = {
  administrador: ['dashboard', 'cargas', 'alertas'], operador: ['cargas'],
  analista: ['dashboard', 'cargas', 'alertas'], supervisor: ['alertas', 'dashboard', 'cargas'],
};
const transiciones = { PENDIENTE: ['EN_REVISION', 'CONFIRMADA', 'DESCARTADA'],
  EN_REVISION: ['CONFIRMADA', 'DESCARTADA'], CONFIRMADA: ['ATENDIDA', 'EN_REVISION'],
  DESCARTADA: ['EN_REVISION'], ATENDIDA: ['EN_REVISION'] };
async function api(path, options = {}) {
  const response = await fetch('/api/' + path, { credentials: 'same-origin', ...options,
    headers: { 'Content-Type': 'application/json', 'X-Requested-With': 'fuel-app', ...options.headers } });
  const data = await response.json();
  if (!response.ok) {
    if (response.status === 401) cerrarVista();
    throw new Error(typeof data.detail === 'string' ? data.detail : 'Comprueba los campos del formulario.');
  }
  return data;
}
function tabla(id, columnas, filas) {
  const destino = el(id);
  if (!filas.length) { destino.textContent = 'Sin registros para mostrar.'; return; }
  const wrapper = document.createElement('div'); wrapper.className = 'table-wrap';
  const table = document.createElement('table');
  const head = table.createTHead().insertRow();
  columnas.forEach(text => { const th = document.createElement('th'); th.scope = 'col'; th.textContent = text; head.append(th); });
  const body = table.createTBody();
  filas.forEach(fila => { const tr = body.insertRow(); fila.forEach(value => tr.insertCell().append(value instanceof Node ? value : String(value ?? '—'))); });
  wrapper.append(table); destino.replaceChildren(wrapper);
}
function mostrarPanel(panel) {
  document.querySelectorAll('[data-panel]').forEach(button => {
    const nombre = button.dataset.panel;
    button.hidden = !panelesPorRol[usuarioActivo.rol].includes(nombre);
    button.setAttribute('aria-current', nombre === panel ? 'page' : 'false');
    el(nombre).hidden = nombre !== panel;
  });
}
function cerrarVista() {
  usuarioActivo = null; alertaAbierta = null; cargas = []; alertas = [];
  el('sesion').hidden = true; el('aplicacion').hidden = true; el('acceso').hidden = false;
  el('detalle').hidden = true; el('login').reset();
}
function opcionesVehiculos() {
  const list = catalogos.vehiculos.filter(v => String(v.propietario_id) === el('propietario').value);
  const unique = [...new Map(list.map(v => [v.id, v])).values()];
  el('vehiculo').replaceChildren(...unique.map(v => new Option(v.placa, v.id)));
  opcionesOfertas();
}
function opcionesOfertas() {
  const combustibles = catalogos.vehiculos.filter(v => String(v.id) === el('vehiculo').value).map(v => v.combustible);
  el('oferta').replaceChildren(...catalogos.ofertas.filter(o => combustibles.includes(o.combustible)).map(o =>
    new Option(`${o.estacion} · ${o.codigo} · ${o.combustible_nombre} · ${o.tarifa} · ${o.precio_bs} Bs/${o.unidad}`, `${o.surtidor}:${o.precio}`)));
  if (!el('oferta').options.length) el('oferta').append(new Option('Sin surtidor y precio vigente compatibles', ''));
}
function pintarCargas() {
  const buscado = el('buscar').value.trim();
  tabla('lista-cargas', ['ID', 'Fecha (Bolivia)', 'Estación', 'Propietario', 'Vehículo', 'Cantidad', 'Unidad', 'Despacho', 'Usuario'],
    cargas.filter(c => !buscado || String(c.id) === buscado).map(c => [c.id, c.fecha?.replace('T', ' '), c.estacion, c.propietario, c.placa, formato.format(c.cantidad), c.unidad, c.despacho, c.actor]));
  el('pagina').textContent = `Página ${offset / 100 + 1} · búsqueda en esta página`;
  el('anterior').disabled = offset === 0; el('siguiente').disabled = cargas.length < 100;
}
async function cargarCargas() { cargas = await api(`cargas?offset=${offset}`); pintarCargas(); }
function pintarAlertas() {
  tabla('lista-alertas', ['ID', 'Operación', 'Regla', 'Nivel', 'Estado', 'Origen', 'Detalle'], alertas.map(a => {
    const button = document.createElement('button'); button.textContent = 'Ver alerta';
    button.onclick = () => ejecutar(() => mostrarDetalle(a));
    return [a.id, a.operacion, a.regla, a.nivel, a.estado, a.origen, button];
  }));
}
async function cargarAlertas(append = false) {
  if (!append) alertOffset = 0;
  const list = await api(`alertas?offset=${alertOffset}&estado=${encodeURIComponent(el('estado').value)}`);
  alertas = append ? alertas.concat(list) : list;
  el('alertas-mas').disabled = list.length < 100; pintarAlertas();
}
async function mostrarDetalle(a) {
  const history = await api(`alertas/${a.id}/historial`);
  alertaAbierta = a.id; el('detalle').hidden = false;
  el('titulo-alerta').textContent = `Alerta ${a.id} · ${a.estado}`;
  el('evidencia').textContent = `${a.regla ?? ''}. ${a.evidencia ?? ''}`;
  el('revision').reset();
  el('revision').hidden = !['supervisor', 'administrador'].includes(usuarioActivo.rol);
  el('decision').replaceChildren(...(transiciones[a.estado] || []).map(s => new Option(s, s)));
  tabla('historial', ['Fecha (Bolivia)', 'Usuario', 'Estado', 'Observación'], history.map(h => [h.fecha?.replace('T', ' '), h.actor, h.estado, h.nota]));
}
async function actualizar() {
  const tasks = [cargarCargas()];
  if (usuarioActivo.rol !== 'operador') {
    tasks.push(cargarAlertas());
    tasks.push(api('dashboard').then(data => {
      const values = [['Abastecimientos', data.totales.cargas], ['Alertas pendientes', data.totales.pendientes], ['Operaciones con alerta', data.totales.operaciones]];
      el('totales').replaceChildren(...values.map(([name, value]) => {
        const card = document.createElement('div'); card.className = 'card';
        const strong = document.createElement('strong'); strong.textContent = value;
        card.append(name, strong); return card;
      }));
      tabla('por-tipo', ['Tipo', 'Nivel', 'Estado', 'Alertas'], data.tipos);
      tabla('por-propietario', ['Comprador', 'Vehículos abastecidos', 'Volumen', 'Unidad'], data.propietarios);
      tabla('por-regla', ['Regla', 'Alertas', 'Operaciones distintas'], data.reglas);
      renderizarGraficas(data);
    }));
  }
  await Promise.all(tasks);
}
async function iniciar() {
  usuarioActivo = await api('me'); catalogos = await api('catalogos'); offset = 0;
  el('acceso').hidden = true; el('aplicacion').hidden = false; el('sesion').hidden = false;
  el('usuario-activo').textContent = usuarioActivo.usuario; el('rol-activo').textContent = usuarioActivo.rol;
  el('registro').hidden = !['operador', 'administrador'].includes(usuarioActivo.rol);
  const people = [...new Map(catalogos.vehiculos.map(v => [v.propietario_id, v])).values()];
  el('propietario').replaceChildren(...people.map(v => new Option(`${v.propietario} (#${v.propietario_id})`, v.propietario_id)));
  opcionesVehiculos(); mostrarPanel(panelesPorRol[usuarioActivo.rol][0]); await actualizar();
}
async function ejecutar(action) {
  try { await action(); } catch (error) { el('mensaje').textContent = error.message; }
}
function submit(id, action) {
  el(id).addEventListener('submit', async event => {
    event.preventDefault(); const button = event.currentTarget.querySelector('button'); button.disabled = true;
    try { await action(new FormData(event.currentTarget)); }
    catch (error) {
      const target = id === 'login' && el('aplicacion').hidden ? 'error-acceso' : 'mensaje';
      el(target).textContent = error.message;
    }
    finally { button.disabled = false; }
  });
}
submit('login', async data => {
  await api('login', { method: 'POST', body: JSON.stringify({ usuario: data.get('usuario'), clave: data.get('clave') }) });
  el('login').reset(); el('error-acceso').textContent = ''; await iniciar();
});
submit('registro', async data => {
  const [surtidor, precio] = data.get('oferta').split(':').map(Number);
  const result = await api('cargas', { method: 'POST', body: JSON.stringify({ vehiculo: Number(data.get('vehiculo')), surtidor, precio, cantidad: data.get('cantidad') }) });
  el('mensaje').textContent = `Carga ${result.id} guardada en Oracle. La detección automática de nuevas alertas está pendiente del motor de reglas.`;
  offset = 0; el('buscar').value = ''; el('registro').elements.cantidad.value = ''; await actualizar();
});
submit('revision', async data => {
  await api(`alertas/${alertaAbierta}/revision`, { method: 'POST', body: JSON.stringify({ estado: data.get('decision'), observacion: data.get('observacion') }) });
  el('mensaje').textContent = 'Revisión guardada en Oracle.'; el('detalle').hidden = true; await actualizar();
});
el('salir').onclick = () => ejecutar(async () => { await api('logout', { method: 'POST' }); cerrarVista(); });
el('recargar').onclick = () => ejecutar(async () => { catalogos = await api('catalogos'); opcionesVehiculos(); await actualizar(); });
el('propietario').onchange = opcionesVehiculos; el('vehiculo').onchange = opcionesOfertas;
el('buscar').oninput = pintarCargas;
el('estado').onchange = () => ejecutar(() => cargarAlertas());
el('anterior').onclick = () => ejecutar(async () => { offset = Math.max(0, offset - 100); await cargarCargas(); });
el('siguiente').onclick = () => ejecutar(async () => { offset += 100; await cargarCargas(); });
el('alertas-mas').onclick = () => ejecutar(async () => { alertOffset += 100; await cargarAlertas(true); });
document.querySelectorAll('[data-panel]').forEach(b => b.onclick = () => mostrarPanel(b.dataset.panel));
iniciar().catch(error => { cerrarVista(); el('error-acceso').textContent = error.message === 'Inicia sesión nuevamente.' ? '' : error.message; });
