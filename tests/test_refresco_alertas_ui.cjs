const test = require('node:test'), assert = require('node:assert/strict');
const vm = require('node:vm'), fs = require('node:fs');
test('el refresco consulta no evaluables aunque la lista ya tenga registros',async()=>{
  const source=fs.readFileSync('web/frontend/app.js','utf8');
  const extraer=nombre=>{const inicio=source.indexOf('async function '+nombre);
    return source.slice(inicio,source.indexOf('\n}',inicio)+2);};
  const consultas=[], nodos=new Map();
  const ctx=vm.createContext({usuarioActivo:{rol:'supervisor'},solicitudAlertas:0,solicitudNoEvaluables:0,
    offsetAlertas:0,offsetNoEvaluables:1,paginaTamano:100,consultaAlertas:{},listaAlertas:[],
    listaNoEvaluables:[{id:1}],URLSearchParams,
    api:async path=>{consultas.push(path);return path.startsWith('alertas?')?[]:
      [{id:2,fecha:'2026-12-23T10:00:00',motivo:'Nuevo caso'}];},
    el:id=>{if(!nodos.has(id))nodos.set(id,{});return nodos.get(id);},
    tabla(){},paginacion(){},fechaVisible:x=>x,insignia:x=>x,cerrarDetalle(){},mostrarDetalle(){}});
  vm.runInContext(extraer('cargarAlertas')+'\n'+extraer('cargarNoEvaluables'),ctx);
  await vm.runInContext('cargarAlertas(false, {}, true)',ctx);
  assert.equal(ctx.listaNoEvaluables[0].id,2);
  assert.ok(consultas.some(p=>p.startsWith('alertas/no-evaluables')));
});
