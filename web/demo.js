function crearDemo() {
  const vehiculos = [
    { placa: 'DEMO-01', propietario: 'María Vargas', capacidad: 45 },
    { placa: 'DEMO-02', propietario: 'María Vargas', capacidad: 55 },
    { placa: 'DEMO-03', propietario: 'Luis Rojas', capacidad: 40 },
  ];
  const cargas = [
    { id: 1001, ...vehiculos[0], cantidad: 30, unidad: 'L', despacho: 'DESPACHADA' },
    { id: 1002, ...vehiculos[1], cantidad: 65, unidad: 'L', despacho: 'DESPACHADA' },
  ];
  const alertas = [];
  const regla = 'Carga mayor que la capacidad registrada';

  function evaluar(carga) {
    if (carga.cantidad <= carga.capacidad) return;
    alertas.push({
      id: 2001 + alertas.length, carga, regla, tipo: 'Capacidad', nivel: 'ALTO',
      estado: 'PENDIENTE',
      historial: [{ actor: 'Motor de demostración', estado: 'PENDIENTE', nota: 'Alerta creada', fecha: new Date() }],
    });
  }
  evaluar(cargas[1]);

  return {
    vehiculos, cargas, alertas,
    registrar(perfil, propietario, placa, cantidad) {
      const vehiculo = vehiculos.find(item => item.placa === placa && item.propietario === propietario);
      if (perfil !== 'operador' || !vehiculo || !Number.isFinite(cantidad) || cantidad <= 0) {
        throw new Error('Comprueba el perfil, el vehículo y la cantidad.');
      }
      const carga = { id: 1001 + cargas.length, ...vehiculo, cantidad, unidad: 'L', despacho: 'DESPACHADA' };
      cargas.push(carga);
      evaluar(carga);
      return carga;
    },
    revisar(perfil, id, estado, observacion) {
      const alerta = alertas.find(item => item.id === id);
      const nota = observacion.trim();
      if (perfil !== 'supervisor' || alerta?.estado !== 'PENDIENTE' ||
          !['CONFIRMADA', 'DESCARTADA'].includes(estado) || !nota || nota.length > 400) {
        throw new Error('La revisión requiere una alerta pendiente y una observación del supervisor.');
      }
      alerta.estado = estado;
      alerta.historial.push({ actor: 'Supervisor de demostración', estado, nota, fecha: new Date() });
    },
  };
}

function indicadores({ alertas, vehiculos, cargas }) {
  const tipos = new Map();
  const reglas = new Map();
  for (const alerta of alertas) {
    const clave = [alerta.tipo, alerta.nivel, alerta.estado].join('|');
    const tipo = tipos.get(clave) ?? { alerta, total: 0 };
    tipo.total++;
    tipos.set(clave, tipo);
    const regla = reglas.get(alerta.regla) ?? { total: 0, operaciones: new Set() };
    regla.total++;
    regla.operaciones.add(alerta.carga.id);
    reglas.set(alerta.regla, regla);
  }
  const propietarios = [...new Set(vehiculos.map(item => item.propietario))].flatMap(nombre => {
    const cantidad = vehiculos.filter(item => item.propietario === nombre).length;
    if (cantidad < 2) return [];
    const volumenes = new Map();
    for (const carga of cargas.filter(item => item.propietario === nombre && item.despacho === 'DESPACHADA')) {
      volumenes.set(carga.unidad, (volumenes.get(carga.unidad) ?? 0) + carga.cantidad);
    }
    return [...volumenes].map(([unidad, volumen]) => [nombre, cantidad, volumen, unidad]);
  });
  propietarios.sort((a, b) => a[3].localeCompare(b[3]) || b[2] - a[2]);
  return {
    tipos: [...tipos.values()].map(({ alerta, total }) => [alerta.tipo, alerta.nivel, alerta.estado, total]),
    propietarios,
    reglas: [...reglas].map(([nombre, regla]) => [nombre, regla.total, regla.operaciones.size]),
  };
}
