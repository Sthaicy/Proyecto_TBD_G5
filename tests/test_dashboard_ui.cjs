const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');

function analytics(api) {
  const nodes = new Map();
  const nodo = id => {
    if (!nodes.has(id)) nodes.set(id, {hidden: false, value: '', textContent: '', replaceChildren() {}});
    return nodes.get(id);
  };
  nodo('mapa-dias').value = '30'; nodo('analitica-datos').hidden = true;
  const context = vm.createContext({nodo,api,URLSearchParams,JSON,
    resumenIndicadores:{error(){}},usuarioActivo: {rol:'supervisor'},panelActivo:'dashboard',conservarLectura:fn=>fn(),renders:0});
  vm.runInContext(`let version=0, seguirHoy=true, estacion, bomba='', ultimaConsulta, firmaDatos, datos;
    function render(){renders++;nodo('analitica-datos').hidden=false;}`,context);
  const source=fs.readFileSync('web/frontend/mapa.js','utf8');
  vm.runInContext(source.slice(source.indexOf('  async function cargarDetalle()'),source.indexOf('  async function cargar()')),context);
  return {nodes,context,load:()=>vm.runInContext('cargarDetalle()',context)};
}

test('automatic refresh keeps visible analytics and does not redraw unchanged data',async()=>{
  let resolve;
  const e=analytics(()=>new Promise(r=>resolve=r));
  const first=e.load();resolve({desde:'2026-11-01',hasta:'2026-11-30'});await first;
  assert.equal(e.nodes.get('analitica-datos').hidden,false);
  const refresh=e.load();
  assert.equal(e.nodes.get('analitica-datos').hidden,false,'must not collapse while waiting');
  resolve({desde:'2026-11-01',hasta:'2026-11-30'});await refresh;
  assert.equal(e.context.renders,1,'today returned by the API must not change the query identity');
});
test('failed refresh retains the previous results and reports failure',async()=>{
  let fail=false;
  const e=analytics(async()=>{if(fail)throw Error('Sin conexión');return {hasta:'2026-11-30'};});
  await e.load();fail=true;await e.load();
  assert.equal(e.nodes.get('analitica-datos').hidden,false);
  assert.match(e.nodes.get('analitica-aviso').textContent,/Sin conexión/);
});
test('late response does not redraw after switching panels',async()=>{
  let resolve;const e=analytics(()=>new Promise(r=>resolve=r));
  const request=e.load();vm.runInContext("panelActivo='alertas'",e.context);
  resolve({hasta:'2026-11-30'});await request;assert.equal(e.context.renders,0);
});

function theme(saved, blocked=false) {
  const events=new Map(), buttons=[{},{}];let stored=saved;
  for(const b of buttons){b.attrs={};b.setAttribute=(k,v)=>b.attrs[k]=v;b.addEventListener=(k,v)=>b[k]=v;}
  const document={documentElement:{dataset:{}},querySelectorAll:()=>buttons,addEventListener:(k,v)=>events.set(k,v)};
  vm.runInNewContext(fs.readFileSync('web/frontend/theme.js','utf8'),{document,
    window:{addEventListener:(k,v)=>events.set(k,v)},localStorage:{getItem(){if(blocked)throw Error();return stored;},setItem(k,v){if(blocked)throw Error();stored=v;}}});
  events.get('DOMContentLoaded')();
  return {document,buttons,events,saved:()=>stored};
}
test('light default, synchronized keyboard-operable switches and persisted dark preference',()=>{
  const e=theme();assert.equal(e.document.documentElement.dataset.theme,'light');
  e.buttons[0].click();assert.equal(e.saved(),'dark');
  assert.ok(e.buttons.every(b=>b.attrs['aria-checked']==='true'));
  assert.equal(theme(e.saved()).document.documentElement.dataset.theme,'dark');
  e.buttons[1].click();assert.equal(e.saved(),'light');
});
test('blocked storage still allows theme switching; other tabs stay synchronized',()=>{
  const e=theme(null,true);e.buttons[0].click();assert.equal(e.document.documentElement.dataset.theme,'dark');
  e.events.get('storage')({key:'sira-theme',newValue:'light'});
  assert.ok(e.buttons.every(b=>b.attrs['aria-checked']==='false'));
});
test('refresh preserves the visible anchor after the original static header has scrolled away',()=>{
  const source=fs.readFileSync('web/frontend/app.js','utf8');
  let offset=0,scrolled=0;
  const old={isConnected:true,getClientRects:()=>[1],getBoundingClientRect:()=>({top:-1000,bottom:-200})};
  const reading={isConnected:true,getClientRects:()=>[1],getBoundingClientRect:()=>({top:offset,bottom:offset+300})};
  const context=vm.createContext({panelActivo:'dashboard',Math,
    document:{querySelector:()=>({getBoundingClientRect:()=>({bottom:-800})}),querySelectorAll:()=>[old,reading]},
    window:{scrollBy:({top})=>{scrolled+=top;}}});
  vm.runInContext(source.slice(source.indexOf('function conservarLectura('),source.indexOf('async function cargarDashboard()')),context);
  context.change=()=>{offset=200;};
  vm.runInContext('conservarLectura(change)',context);
  assert.equal(scrolled,200);
});
