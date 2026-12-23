// Formularios de reglas sin navegador ni acceso a Oracle.
const test = require('node:test'), assert = require('node:assert/strict');
const vm = require('node:vm'), fs = require('node:fs');
class Elemento {
  constructor(tag='div') { this.tag=tag; this.children=[]; this.value=''; this.events={}; }
  set textContent(t) { this.children=[{textContent:t}]; }
  get firstChild() { return this.children[0]; }
  append(...xs) { for (const x of xs) { x.parentNode=this; this.children.push(x); } }
  replaceChildren(...xs) { this.children=[]; this.append(...xs); this.value=xs[0]?.value ?? ''; }
  addEventListener(n, f) { this.events[n]=f; }
  setAttribute() {}
  focus() {}
  showModal() {}
  get elements() { return new Proxy({}, {get: (_, n) => this.querySelector(`[name=${String(n)}]`)}); }
  querySelector(sel) {
    const name=sel.match(/^\[name=(.+)\]$/)?.[1];
    for (const c of this.children) {
      if (c.name===name && name) return c;
      const found=c.querySelector?.(sel); if (found) return found;
    }
    return null;
  }
}
class Input extends Elemento {}
function contexto() {
  let form;
  const opciones={tipo:[{id:1,nombre:'LIMITE_FRECUENCIA'},{id:2,nombre:'CAPACIDAD_TANQUE'},
    {id:3,nombre:'CUPO_SUBVENCIONADO'}],combustible:[],categoria:[],periodo:[],uso:[],departamento:[]};
  const ctx=vm.createContext({document:{createElement: t => t==='input'?new Input(t):new Elemento(t)},
    HTMLInputElement:Input, Option:class extends Elemento { constructor(t,v){super('option');this.textContent=t;this.value=v;} },
    usuarioActivo:{id:1},panelActivo:'reglas', api:async()=>opciones,Date,
    el:()=>new Elemento(),mensaje(){},valoresFiltro(){},ejecutar(){}});
  vm.runInContext(fs.readFileSync('web/frontend/admin.js','utf8'),ctx);
  vm.runInContext('abrirFicha = (_, datos, acciones) => capturar(acciones[0])',
    Object.assign(ctx,{capturar:f=>form=f}));
  return {ctx,get form(){return form;}};
}
test('la acción, unidad y período cambian con el tipo de regla',async()=>{
  const c=contexto(); await vm.runInContext("editarAdmin('reglas', null)",c.ctx);
  const form=c.form, tipo=form.elements.tipo;
  tipo.value='1'; tipo.events.change();
  assert.equal(form.elements.periodo.required,true);
  assert.equal(form.elements.umbral.step,'1');
  assert.equal(form.elements.accion.value,'GENERAR_ALERTA');
  tipo.value='2'; tipo.events.change();
  assert.equal(form.elements.periodo.disabled,true);
  assert.match(form.elements.umbral.parentNode.firstChild.textContent,/Porcentaje/);
  tipo.value='3'; tipo.events.change();
  assert.equal(form.elements.accion.value,'COBRAR_EXCEDENTE');
  assert.equal(form.elements.periodo.disabled,false);
  assert.ok(form.elements.desde.value);
});
