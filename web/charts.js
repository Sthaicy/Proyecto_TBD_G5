function renderizarGraficas({ tipos, propietarios, reglas }) {
  const numero = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
  const coloresEstado = {
    PENDIENTE: 'chart-pendiente',
    CONFIRMADA: 'chart-confirmada',
    DESCARTADA: 'chart-descartada',
  };

  function dibujar(id, grupos) {
    const contenedor = document.getElementById(id);
    contenedor.replaceChildren();
    if (!grupos.length) {
      const mensaje = document.createElement('p');
      mensaje.className = 'chart-empty';
      mensaje.textContent = 'Sin datos para graficar.';
      contenedor.append(mensaje);
      return;
    }

    for (const { titulo, unidad, filas } of grupos) {
      const grafica = document.createElement('div');
      grafica.className = 'chart';
      if (titulo) {
        const encabezado = document.createElement('p');
        encabezado.className = 'chart-unit';
        encabezado.textContent = titulo;
        grafica.append(encabezado);
      }
      const maximo = Math.max(1, ...filas.flatMap(({ series }) => series.map(({ valor }) => valor)));
      const lista = document.createElement('ul');
      lista.className = 'chart-list';

      for (const { etiqueta, series } of filas) {
        const fila = document.createElement('li');
        const nombre = document.createElement('strong');
        nombre.className = 'chart-label';
        nombre.textContent = etiqueta;
        fila.append(nombre);

        for (const { leyenda, valor, color } of series) {
          const barra = document.createElement('div');
          barra.className = 'chart-row';
          const texto = document.createElement('span');
          texto.className = 'chart-value';
          texto.textContent = [leyenda, `${numero.format(valor)} ${unidad}`.trim()].filter(Boolean).join(' · ');
          const pista = document.createElement('span');
          pista.className = 'chart-track';
          pista.setAttribute('aria-hidden', 'true');
          const relleno = document.createElement('span');
          relleno.className = `chart-fill ${color}`;
          relleno.style.width = `${valor / maximo * 100}%`;
          pista.append(relleno);
          barra.append(pista, texto);
          fila.append(barra);
        }
        lista.append(fila);
      }
      grafica.append(lista);
      contenedor.append(grafica);
    }
  }

  const alertas = tipos.map(([tipo, nivel, estado, total]) => ({
    etiqueta: `${tipo} · ${nivel} · ${estado}`,
    series: [{ valor: total, color: coloresEstado[estado] ?? '' }],
  }));
  dibujar('grafica-tipo', alertas.length ? [{ unidad: '', filas: alertas }] : []);

  const porUnidad = new Map();
  for (const [nombre, vehiculos, volumen, unidad] of propietarios) {
    const filas = porUnidad.get(unidad) ?? [];
    filas.push({
      etiqueta: `${nombre} · ${vehiculos} vehículos`,
      series: [{ valor: volumen, color: '' }],
    });
    porUnidad.set(unidad, filas);
  }
  dibujar('grafica-propietario', [...porUnidad].map(([unidad, filas]) => ({
    titulo: `Volumen despachado en ${unidad}`,
    unidad,
    filas,
  })));

  const operaciones = reglas.map(([nombre, alertas, distintas]) => ({
    etiqueta: nombre,
    series: [
      { leyenda: 'Alertas', valor: alertas, color: 'chart-pendiente' },
      { leyenda: 'Operaciones distintas', valor: distintas, color: 'chart-operaciones' },
    ],
  }));
  dibujar('grafica-regla', operaciones.length ? [{ unidad: '', filas: operaciones }] : []);
}
