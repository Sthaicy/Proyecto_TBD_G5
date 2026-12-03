const cuentasDemo = [
  { usuario: 'operador.demo', rol: 'operador', etiqueta: 'Operador de estación' },
  { usuario: 'supervisor.demo', rol: 'supervisor', etiqueta: 'Supervisor / fiscalizador' },
  { usuario: 'analista.demo', rol: 'analista', etiqueta: 'Analista' },
  { usuario: 'admin.demo', rol: 'administrador', etiqueta: 'Administrador' },
];

function autenticarDemo(usuario, clave) {
  if (clave !== 'demo2026') return null;
  return cuentasDemo.find(cuenta => cuenta.usuario === usuario.trim().toLowerCase()) ?? null;
}

function crearDemo() {
  const vehiculos = [
    { placa: 'DEMO-01', propietario: 'María Vargas', capacidad: 45 },
    { placa: 'DEMO-02', propietario: 'María Vargas', capacidad: 55 },
    { placa: 'DEMO-03', propietario: 'Luis Rojas', capacidad: 40 },
    { placa: 'DEMO-04', propietario: 'Luis Rojas', capacidad: 50 },
  ];
  const cargas = [
    { id: 1001, ...vehiculos[0], cantidad: 30, unidad: 'L', despacho: 'DESPACHADA', actor: 'operador.demo' },
    { id: 1002, ...vehiculos[1], cantidad: 65, unidad: 'L', despacho: 'DESPACHADA', actor: 'operador.demo' },
    { id: 1003, ...vehiculos[2], cantidad: 48, unidad: 'L', despacho: 'DESPACHADA', actor: 'operador.demo' },
    { id: 1004, ...vehiculos[3], cantidad: 32, unidad: 'L', despacho: 'DESPACHADA', actor: 'operador.demo' },
    { id: 1005, ...vehiculos[3], capacidad: 16, cantidad: 12, unidad: 'm³', despacho: 'DESPACHADA', actor: 'operador.demo' },
  ];
  const alertas = [];
  const regla = 'Carga mayor que la capacidad registrada';

  function evaluar(carga) {
    if (carga.cantidad <= carga.capacidad) return;
    alertas.push({
      id: 2001 + alertas.length, carga, regla, tipo: 'Capacidad', nivel: 'ALTO',
      estado: 'PENDIENTE', evidencia: `${carga.cantidad} ${carga.unidad} frente a una capacidad de ${carga.capacidad} ${carga.unidad}.`,
      historial: [{ actor: 'Motor de demostración', estado: 'PENDIENTE', nota: 'Alerta creada', fecha: new Date() }],
    });
  }
  evaluar(cargas[1]);
  evaluar(cargas[2]);
  alertas[1].estado = 'CONFIRMADA';
  alertas[1].historial.push({
    actor: 'supervisor.demo', estado: 'CONFIRMADA',
    nota: 'Se confirmó la diferencia frente a la capacidad registrada.', fecha: new Date(),
  });
  alertas.push({
    id: 2003, carga: cargas[1], regla: 'Volumen acumulado en 24 horas',
    tipo: 'Volumen acumulado', nivel: 'MEDIO', estado: 'PENDIENTE',
    evidencia: 'Ejemplo precargado de una carga de 65 L frente a una referencia de 40 L en 24 horas.',
    historial: [{ actor: 'Motor de demostración', estado: 'PENDIENTE', nota: 'Alerta creada', fecha: new Date() }],
  });

  return {
    vehiculos, cargas, alertas,
    registrar(actor, propietario, placa, cantidad) {
      const vehiculo = vehiculos.find(item => item.placa === placa && item.propietario === propietario);
      if (actor?.rol !== 'operador' || !vehiculo || !Number.isFinite(cantidad) || cantidad <= 0) {
        throw new Error('Comprueba el perfil, el vehículo y la cantidad.');
      }
      const carga = {
        id: 1001 + cargas.length, ...vehiculo, cantidad, unidad: 'L',
        despacho: 'DESPACHADA', actor: actor.usuario,
      };
      cargas.push(carga);
      evaluar(carga);
      return carga;
    },
    revisar(actor, id, estado, observacion) {
      const alerta = alertas.find(item => item.id === id);
      const nota = observacion.trim();
      if (actor?.rol !== 'supervisor' || alerta?.estado !== 'PENDIENTE' ||
          !['CONFIRMADA', 'DESCARTADA'].includes(estado) || !nota || nota.length > 400) {
        throw new Error('La revisión requiere una alerta pendiente y una observación del supervisor.');
      }
      alerta.estado = estado;
      alerta.historial.push({ actor: actor.usuario, estado, nota, fecha: new Date() });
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
