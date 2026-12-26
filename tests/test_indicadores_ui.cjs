// Contrato de presentación y respuestas tardías. Sin dependencias ni servidor.
const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
function contexto(api) {
  const nodos = new Map(), tablas = new Map();
  const doc = {getElementById(id) {
    if (!nodos.has(id)) nodos.set(id,{value:'',hidden:false,textContent:'',addEventListener(){},reset(){},replaceChildren(){}});
    return nodos.get(id);
  }};
  const ctx = vm.createContext({document:doc,usuarioActivo:{rol:'analista'},api,Option:function(t,v){this.value=v;},
    conservarLectura:fn=>fn(),formato:new Intl.NumberFormat('es-BO'),fechaVisible:x=>x.replace('T',' ').slice(0,16),
    tabla:(id,cols,rows)=>tablas.set(id,rows),Date,URLSearchParams});
  vm.runInContext(fs.readFileSync('web/frontend/indicadores-estaciones.js','utf8'),ctx);
  return {ctx,nodos,tablas};
}
const respuesta = () => ({inicio:'2026-06-01T00:00:00',corte:'2026-07-01T00:00:00',
  catalogos:{estaciones:[],combustibles:[]},volumen:[{estacion:'Uno',combustible:'GASOLINA',unidad:'L',operaciones:1,volumen:30,monto_bs:150}],
  balances:[],tanques:[],actividad:[],conciliacion:[]});
test('muestra día final incluido y resultados del combustible',async()=>{
  const c=contexto(async()=>respuesta());
  await vm.runInContext('indicadoresEstaciones.cargar()',c.ctx);
  assert.equal(c.nodos.get('ie-hasta').value,'2026-06-30');
  assert.equal(c.tablas.get('ie-volumen')[0][1],'GASOLINA');
  assert.equal(c.nodos.get('ie-resultados').hidden,false);
});
test('una respuesta anterior a limpiar sesión no repuebla resultados',async()=>{
  let resolver;const c=contexto(()=>new Promise(r=>resolver=r));
  const espera=vm.runInContext('indicadoresEstaciones.cargar()',c.ctx);
  vm.runInContext('indicadoresEstaciones.limpiar()',c.ctx);resolver(respuesta());await espera;
  assert.equal(c.tablas.size,0);
  assert.equal(c.nodos.get('ie-resultados').hidden,true);
});
test('refrescar no oculta resultados y un corte nuevo sin cambios no reconstruye tablas',async()=>{
  let resolver;
  const c=contexto(()=>new Promise(r=>resolver=r));
  const first=vm.runInContext('indicadoresEstaciones.cargar()',c.ctx);resolver(respuesta());await first;
  const anterior=c.tablas.get('ie-volumen');
  const second=vm.runInContext('indicadoresEstaciones.cargar()',c.ctx);
  assert.equal(c.nodos.get('ie-resultados').hidden,false);
  resolver({...respuesta(),corte:'2026-07-01T00:01:00'});await second;
  assert.equal(c.tablas.get('ie-volumen'),anterior);
  assert.match(c.nodos.get('ie-estado').textContent,/00:01/);
});
