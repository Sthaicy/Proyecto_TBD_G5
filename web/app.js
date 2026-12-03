const fuente = crearDemo();
const el = id => document.getElementById(id);
const formato = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
const fecha = new Intl.DateTimeFormat('es-BO', { dateStyle: 'short', timeStyle: 'medium' });
let alertaAbierta;
let usuarioActivo = null;
const panelesPorRol = {
  administrador: ['dashboard'],
  operador: ['cargas'],
  analista: ['dashboard', 'cargas', 'alertas'],
  supervisor: ['alertas', 'cargas'],
};

function tabla(id, columnas, filas) {
  const destino = el(id);
  if (!filas.length) {
    destino.textContent = 'Sin registros para mostrar.';
    return;
  }
  const contenedor = document.createElement('div');
  contenedor.className = 'table-wrap';
  const tabla = document.createElement('table');
  const encabezado = tabla.createTHead().insertRow();
  for (const columna of columnas) {
    const celda = document.createElement('th');
    celda.scope = 'col';
    celda.textContent = columna;
    encabezado.append(celda);
  }
  const cuerpo = tabla.createTBody();
  for (const fila of filas) {
    const renglon = cuerpo.insertRow();
    for (const valor of fila) renglon.insertCell().append(valor instanceof Node ? valor : String(valor));
  }
  contenedor.append(tabla);
  destino.replaceChildren(contenedor);
}

function mostrarDetalle(id) {
  const alerta = fuente.alertas.find(item => item.id === id);
  alertaAbierta = alerta?.id;
  el('detalle').hidden = !alerta;
  if (!alerta) return;
  el('titulo-alerta').textContent = `Alerta ${alerta.id} · ${alerta.estado}`;
  const { carga, regla, evidencia } = alerta;
  el('evidencia').textContent = `${regla}. Operación ${carga.id}, placa ${carga.placa}. ${evidencia}`;
  el('revision').hidden = usuarioActivo?.rol !== 'supervisor' || alerta.estado !== 'PENDIENTE';
  tabla('historial', ['Fecha y hora', 'Usuario', 'Estado', 'Observación'],
    alerta.historial.map(item => [fecha.format(item.fecha), item.actor, item.estado, item.nota]));
}

function actualizar() {
  const { cargas, alertas } = fuente;
  const resumen = indicadores(fuente);
  const tarjetas = [
    ['Abastecimientos', cargas.length],
    ['Alertas pendientes', alertas.filter(item => item.estado === 'PENDIENTE').length],
    ['Operaciones con alerta', new Set(alertas.map(item => item.carga.id)).size],
  ];
  el('totales').replaceChildren(...tarjetas.map(([titulo, total]) => {
    const tarjeta = document.createElement('div');
    tarjeta.className = 'card';
    const cantidad = document.createElement('strong');
    cantidad.textContent = total;
    tarjeta.append(titulo, cantidad);
    return tarjeta;
  }));
  tabla('por-tipo', ['Tipo', 'Nivel', 'Estado', 'Alertas'], resumen.tipos);
  tabla('por-propietario', ['Propietario', 'Vehículos', 'Volumen despachado', 'Unidad'],
    resumen.propietarios.map(([nombre, total, volumen, unidad]) => [nombre, total, formato.format(volumen), unidad]));
  tabla('por-regla', ['Regla', 'Alertas', 'Operaciones distintas'], resumen.reglas);
  renderizarGraficas(resumen);
  const idBuscado = el('buscar').value.trim();
  tabla('lista-cargas', ['ID', 'Propietario', 'Vehículo', 'Cantidad', 'Unidad', 'Despacho', 'Registrado por'],
    cargas.filter(item => !idBuscado || String(item.id) === idBuscado)
      .map(item => [item.id, item.propietario, item.placa, formato.format(item.cantidad), item.unidad, item.despacho, item.actor]));
  const estado = el('estado').value;
  tabla('lista-alertas', ['ID', 'Operación', 'Regla', 'Nivel', 'Estado', 'Detalle'],
    alertas.filter(item => !estado || item.estado === estado).map(item => {
      const boton = document.createElement('button');
      boton.textContent = 'Ver alerta';
      boton.setAttribute('aria-label', `Ver alerta ${item.id}`);
      boton.addEventListener('click', () => {
        el('revision').reset();
        mostrarDetalle(item.id);
      });
      return [item.id, item.carga.id, item.regla, item.nivel, item.estado, boton];
    }));
  el('registro').hidden = usuarioActivo?.rol !== 'operador';
  mostrarDetalle(alertaAbierta);
}

function mostrarPanel(panel) {
  const disponibles = panelesPorRol[usuarioActivo?.rol] ?? [];
  for (const boton of document.querySelectorAll('[data-panel]')) {
    const nombre = boton.dataset.panel;
    const permitido = disponibles.includes(nombre);
    const activo = permitido && nombre === panel;
    boton.hidden = !permitido;
    boton.setAttribute('aria-current', activo ? 'page' : 'false');
    el(nombre).hidden = !activo;
  }
}

function cargarVehiculos() {
  const disponibles = fuente.vehiculos.filter(item => item.propietario === el('propietario').value);
  el('vehiculo').replaceChildren(...disponibles.map(item => new Option(item.placa, item.placa)));
}

el('propietario').replaceChildren(...[...new Set(fuente.vehiculos.map(item => item.propietario))]
  .map(nombre => new Option(nombre, nombre)));
el('propietario').addEventListener('change', cargarVehiculos);
const login = el('login');
el('cuentas').replaceChildren(...cuentasDemo.map(cuenta => {
  const boton = document.createElement('button');
  boton.type = 'button';
  const alias = document.createElement('small');
  alias.textContent = cuenta.usuario;
  boton.append(cuenta.etiqueta, alias);
  boton.addEventListener('click', () => {
    login.elements.usuario.value = cuenta.usuario;
    login.elements.clave.focus();
    el('error-acceso').textContent = '';
  });
  return boton;
}));

login.addEventListener('submit', evento => {
  evento.preventDefault();
  const datos = new FormData(login);
  const cuenta = autenticarDemo(datos.get('usuario'), datos.get('clave'));
  if (!cuenta) {
    el('error-acceso').textContent = 'Comprueba el usuario y la clave de demostración.';
    login.elements.clave.select();
    return;
  }
  usuarioActivo = cuenta;
  el('error-acceso').textContent = '';
  login.reset();
  el('acceso').hidden = true;
  el('aplicacion').hidden = false;
  el('sesion').hidden = false;
  el('usuario-activo').textContent = cuenta.usuario;
  el('rol-activo').textContent = cuenta.etiqueta;
  const panel = panelesPorRol[cuenta.rol][0];
  mostrarPanel(panel);
  actualizar();
  el(panel).querySelector('h1').focus();
});

el('salir').addEventListener('click', () => {
  usuarioActivo = null;
  alertaAbierta = undefined;
  el('sesion').hidden = true;
  el('aplicacion').hidden = true;
  el('acceso').hidden = false;
  el('mensaje').textContent = '';
  el('buscar').value = '';
  el('estado').value = '';
  el('registro').reset();
  el('revision').reset();
  cargarVehiculos();
  login.elements.usuario.focus();
});
el('buscar').addEventListener('input', actualizar);
el('estado').addEventListener('change', actualizar);
for (const boton of document.querySelectorAll('[data-panel]')) {
  boton.addEventListener('click', () => mostrarPanel(boton.dataset.panel));
}

el('registro').addEventListener('submit', evento => {
  evento.preventDefault();
  const datos = new FormData(evento.currentTarget);
  try {
    const carga = fuente.registrar(usuarioActivo, datos.get('propietario'), datos.get('vehiculo'), Number(datos.get('cantidad')));
    el('mensaje').textContent = `Carga de demostración ${carga.id} registrada.`;
    el('buscar').value = String(carga.id);
    evento.currentTarget.elements.cantidad.value = '';
    actualizar();
  } catch (error) {
    el('mensaje').textContent = error.message;
  }
});

el('revision').addEventListener('submit', evento => {
  evento.preventDefault();
  const datos = new FormData(evento.currentTarget);
  try {
    fuente.revisar(usuarioActivo, alertaAbierta, datos.get('decision'), datos.get('observacion'));
    el('mensaje').textContent = `Revisión de demostración guardada para la alerta ${alertaAbierta}.`;
    evento.currentTarget.reset();
    actualizar();
  } catch (error) {
    el('mensaje').textContent = error.message;
  }
});

cargarVehiculos();
