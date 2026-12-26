function renderizarGraficas({ tipos, propietarios, reglas }) {
  const numero = new Intl.NumberFormat('es-BO', { maximumFractionDigits: 2 });
  const coloresEstado = {
    PENDIENTE: 'chart-pendiente',
    EN_REVISION: 'chart-revision',
    CONFIRMADA: 'chart-confirmada',
    DESCARTADA: 'chart-descartada',
    ATENDIDA: 'chart-atendida',
  };
  const estados = {
    PENDIENTE: ['Pendiente', 'var(--estado-pendiente)'],
    EN_REVISION: ['En revisión', 'var(--estado-revision)'],
    CONFIRMADA: ['Confirmada', 'var(--estado-confirmada)'],
    DESCARTADA: ['Descartada', 'var(--estado-descartada)'],
    ATENDIDA: ['Atendida', 'var(--estado-atendida)'],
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
    etiqueta: `${tipo} · ${nivel} · ${estados[estado]?.[0] ?? estado}`,
    series: [{ valor: total, color: coloresEstado[estado] ?? '' }],
  }));
  const totalesEstado = new Map();
  for (const [, , estado, total] of tipos) {
    totalesEstado.set(estado, (totalesEstado.get(estado) ?? 0) + Number(total));
  }
  const resumen = document.getElementById('grafica-estados');
  resumen.replaceChildren();
  const totalAlertas = [...totalesEstado.values()].reduce((a, b) => a + b, 0);
  if (totalAlertas > 0) {
    const anillo = document.createElement('div');
    anillo.className = 'chart-donut';
    anillo.setAttribute('aria-hidden', 'true');
    const centro = document.createElement('strong');
    centro.textContent = numero.format(totalAlertas);
    anillo.append(centro);
    const leyenda = document.createElement('ul');
    leyenda.className = 'chart-legend';
    leyenda.setAttribute('aria-label', `Distribución de ${numero.format(totalAlertas)} alertas por estado`);
    let acumulado = 0;
    const segmentos = [];
    for (const [estado, total] of totalesEstado) {
      const [etiqueta, color] = estados[estado] ?? [estado, 'var(--estado-descartada)'];
      const inicio = acumulado / totalAlertas * 100;
      acumulado += total;
      segmentos.push(`${color} ${inicio}% ${acumulado / totalAlertas * 100}%`);
      const fila = document.createElement('li');
      const muestra = document.createElement('span');
      muestra.className = 'chart-swatch';
      muestra.style.backgroundColor = color;
      muestra.setAttribute('aria-hidden', 'true');
      const valor = document.createElement('strong');
      valor.textContent = numero.format(total);
      fila.append(muestra, etiqueta, valor);
      leyenda.append(fila);
    }
    anillo.style.background = `conic-gradient(${segmentos.join(', ')})`;
    resumen.append(anillo, leyenda);
  }
  dibujar('grafica-tipo', alertas.length ? [{ unidad: '', filas: alertas }] : []);

  const porUnidad = new Map();
  for (const [nombre, vehiculos, volumen, unidad, operaciones, primera, ultima, categorias] of propietarios) {
    const filas = porUnidad.get(unidad) ?? [];
    filas.push({
      etiqueta: `${nombre} · ${vehiculos} vehículos` + (categorias ? ` · ${categorias}` : ''),
      series: [{ leyenda: primera && ultima ? `${primera.slice(0,10)} a ${ultima.slice(0,10)} · ${operaciones} operaciones · acumulado` : 'Total histórico acumulado', valor: volumen, color: '' }],
    });
    porUnidad.set(unidad, filas);
  }
  dibujar('grafica-propietario', [...porUnidad].map(([unidad, filas]) => ({
    titulo: `Total histórico · mayores volúmenes en ${unidad}`,
    unidad,
    filas: filas.slice(0, 6),
  })));

  const operaciones = reglas.map(([nombre, alertas, distintas]) => ({
    etiqueta: nombre,
    series: [
      { leyenda: 'Alertas', valor: alertas, color: '' },
      { leyenda: 'Operaciones distintas', valor: distintas, color: 'chart-operaciones' },
    ],
  }));
  dibujar('grafica-regla', operaciones.length ? [{ unidad: '', filas: operaciones }] : []);
}
