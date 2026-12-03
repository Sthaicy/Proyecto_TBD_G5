const fuente = crearDemo();
const el = id => document.getElementById(id);
const formato = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
const fecha = new Intl.DateTimeFormat('es-BO', { dateStyle: 'short', timeStyle: 'medium' });
let alertaAbierta;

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
  const { carga, regla } = alerta;
  el('evidencia').textContent = `${regla}. Operación ${carga.id}, placa ${carga.placa}: ${formato.format(carga.cantidad)} L frente a una capacidad de ${carga.capacidad} L.`;
  el('revision').hidden = el('perfil').value !== 'supervisor' || alerta.estado !== 'PENDIENTE';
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
  const idBuscado = el('buscar').value.trim();
  tabla('lista-cargas', ['ID', 'Propietario', 'Vehículo', 'Cantidad', 'Unidad', 'Despacho'],
    cargas.filter(item => !idBuscado || String(item.id) === idBuscado)
      .map(item => [item.id, item.propietario, item.placa, formato.format(item.cantidad), item.unidad, item.despacho]));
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
  el('registro').hidden = el('perfil').value !== 'operador';
  mostrarDetalle(alertaAbierta);
}

function mostrarPanel(panel) {
  for (const boton of document.querySelectorAll('[data-panel]')) {
    const activo = boton.dataset.panel === panel;
    boton.setAttribute('aria-current', activo ? 'page' : 'false');
    el(boton.dataset.panel).hidden = !activo;
  }
}

function cargarVehiculos() {
  const disponibles = fuente.vehiculos.filter(item => item.propietario === el('propietario').value);
  el('vehiculo').replaceChildren(...disponibles.map(item => new Option(item.placa, item.placa)));
}

el('propietario').replaceChildren(...[...new Set(fuente.vehiculos.map(item => item.propietario))]
  .map(nombre => new Option(nombre, nombre)));
el('propietario').addEventListener('change', cargarVehiculos);
el('perfil').addEventListener('change', () => {
  el('mensaje').textContent = '';
  el('revision').reset();
  actualizar();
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
    const carga = fuente.registrar(el('perfil').value, datos.get('propietario'), datos.get('vehiculo'), Number(datos.get('cantidad')));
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
    fuente.revisar(el('perfil').value, alertaAbierta, datos.get('decision'), datos.get('observacion'));
    el('mensaje').textContent = `Revisión de demostración guardada para la alerta ${alertaAbierta}.`;
    evento.currentTarget.reset();
    actualizar();
  } catch (error) {
    el('mensaje').textContent = error.message;
  }
});

cargarVehiculos();
mostrarPanel('dashboard');
actualizar();
