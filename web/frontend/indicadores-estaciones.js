'use strict';

const indicadoresEstaciones = (() => {
  let ultimoEstado = '';
  let version = 0, catalogosListos = false, seguirHoy = true, firmaDatos;
  const nodo = id => document.getElementById(id);
  const dias = ['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'];
  const camposBalance = ['estacion','combustible','unidad','apertura','inicial_periodo','recibido','vendido','ajustes','cierre'];
  const valor = v => typeof v === 'number' ? formato.format(v) : v;

  async function cargar() {
    const turno = ++version, sesion = usuarioActivo;
    if (!sesion || !['administrador','analista','supervisor'].includes(sesion.rol)) return;
    const params = new URLSearchParams();
    for (const campo of ['desde','hasta','estacion','combustible']) {
      const v = nodo('ie-' + campo).value;
      if (v && !(seguirHoy && ['desde','hasta'].includes(campo))) params.set(campo,v);
    }
    nodo('ie-estado').textContent = 'Consultando indicadores de estaciones…';
    try {
      const datos = await api('indicadores/estaciones?' + params);
      if (turno !== version || sesion !== usuarioActivo) return;
      const {corte, ...contenido} = datos;
      const firma = JSON.stringify(contenido);
      const estadoCorte = 'Corte exclusivo: ' + fechaVisible(corte) +
        ' (Bolivia). Los tres indicadores usan los mismos filtros y una lectura consistente.';
      if (firma === firmaDatos) { ultimoEstado = estadoCorte; nodo('ie-estado').textContent = estadoCorte; return; }
      if (!catalogosListos) {
        for (const [campo, lista] of [['estacion',datos.catalogos.estaciones],['combustible',datos.catalogos.combustibles]]) {
          const seleccionado = nodo('ie-' + campo).value;
          nodo('ie-' + campo).replaceChildren(new Option('Todos',''), ...lista.map(x => new Option(x.nombre,x.id)));
          nodo('ie-' + campo).value = seleccionado;
        }
        catalogosListos = true;
      }
      nodo('ie-desde').value = datos.inicio.slice(0,10);
      nodo('ie-hasta').value = datos.corte.slice(0,10) > nodo('ie-desde').value && datos.corte.slice(11,19) === '00:00:00'
        ? new Date(Date.parse(datos.corte + 'Z') - 86400000).toISOString().slice(0,10) : datos.corte.slice(0,10);
      conservarLectura(() => {
      tabla('ie-volumen',['Estación','Combustible','Unidad','Operaciones','Volumen despachado','Importe (Bs)'],
        datos.volumen.map(x => [x.estacion,x.combustible,x.unidad,x.operaciones,valor(x.volumen),valor(x.monto_bs)]));
      tabla('ie-balance',['Estación','Combustible','Unidad','Saldo de apertura','Inicial en período','Recibido','Vendido','Ajustes','Saldo al corte'],
        datos.balances.map(x => camposBalance.map(k => valor(x[k]))));
      tabla('ie-tanques',['Estación','Tanque','Combustible','Unidad','Capacidad','Saldo al corte','Control'],
        datos.tanques.map(x => [x.estacion,x.tanque,x.combustible,x.unidad,valor(x.capacidad),valor(x.cierre),
          x.fuera_rango ? 'Revisar saldo fuera de capacidad' : 'Dentro de capacidad']));
      tabla('ie-actividad',['Estación','Combustible','Unidad','Día de semana','Hora (Bolivia)','Operaciones','Volumen'],
        datos.actividad.map(x => [x.estacion,x.combustible,x.unidad,dias[x.dia_semana-1],String(x.hora).padStart(2,'0') + ':00',x.operaciones,valor(x.volumen)]));
      tabla('ie-conciliacion',['Estación','Tanque','Combustible','Unidad','Fecha de medición','Medido','Teórico a la medición','Diferencia física − teórica'],
        datos.conciliacion.map(x => [x.estacion,x.tanque,x.combustible,x.unidad,fechaVisible(x.fecha_medicion),
          valor(x.medicion),valor(x.teorico_a_medicion),valor(x.diferencia)]), 'No hay mediciones en el período seleccionado.');
      nodo('ie-estado').textContent = estadoCorte;
      nodo('ie-resultados').hidden = false;
      });
      firmaDatos = firma;
      ultimoEstado = nodo('ie-estado').textContent;
    } catch (error) {
      if (turno === version && sesion === usuarioActivo) nodo('ie-estado').textContent = 'No se pudo actualizar; los resultados visibles conservan el último corte. ' + error.message;
    }
  }
  function limpiar() {
    version++; firmaDatos = undefined; ultimoEstado = ''; catalogosListos = false; seguirHoy = true;
    nodo('ie-filtros').reset();
    nodo('ie-estacion').replaceChildren(new Option('Todos',''));
    nodo('ie-combustible').replaceChildren(new Option('Todos',''));
    nodo('ie-resultados').hidden = true;
    nodo('ie-estado').textContent = '';
  }
  for (const campo of ['desde','hasta']) nodo('ie-' + campo).addEventListener('change', () => {
    seguirHoy = !nodo('ie-desde').value && !nodo('ie-hasta').value;
  });
  nodo('ie-filtros').addEventListener('submit', event => { event.preventDefault(); cargar(); });
  return { cargar, limpiar };
})();
