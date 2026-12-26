const test = require('node:test'), assert = require('node:assert/strict');
const vm = require('node:vm'), fs = require('node:fs');
class Element {
  constructor(tag) { this.tag = tag; this.children = []; this.attributes = {}; this.textContent = ''; }
  append(...children) { this.children.push(...children); }
  replaceChildren(...children) { this.children = [...children]; }
  setAttribute(key, value) { this.attributes[key] = value; }
  removeAttribute(key) { delete this.attributes[key]; }
  createTHead() { const head = new Element('thead'); this.append(head); return head; }
  createTBody() { const body = new Element('tbody'); this.append(body); return body; }
  insertRow() { const row = new Element('tr'); row.cells = row.children; this.append(row); return row; }
  insertCell() { const cell = new Element('td'); this.append(cell); return cell; }
}
function entorno() {
  const source = fs.readFileSync('web/frontend/app.js','utf8');
  const nodes = new Map(); const opened = [];
  const context = vm.createContext({ Node: Element, Intl,
    document: { createElement: tag => new Element(tag) },
    el: id => { if(!nodes.has(id)) nodes.set(id, new Element('div')); return nodes.get(id); },
    botonAdmin: (text, click) => { const button = new Element('button'); button.textContent=text; button.onclick=click; return button; },
    paginaTamano: 100, usuarioActivo: { id: 1 }, mensaje: () => {},
    abrirFicha: (...args) => opened.push(args),
  });
  vm.runInContext(source.slice(source.indexOf('const paginasTabla'),source.indexOf('\nfunction cerrarDetalle(')), context);
  return { context, nodes, opened, tabla: (...args) => context.tabla(...args) };
}
const filas = n => Array.from({length:n},(_,i)=>[`Placa ${i+1}`, i+1]);
const body = node => node.children[0].children[0].children[1];
test('cada tabla muestra diez filas y navega sin alterar otra tabla',()=>{
  const e=entorno(); e.tabla('a',['Placa','Volumen'],filas(23)); e.tabla('b',['Placa','Volumen'],filas(12));
  assert.equal(body(e.nodes.get('a')).children.length,10);
  const nav=e.nodes.get('a').children[1];
  nav.children[2].onclick();
  assert.equal(nav.children[1].textContent,'Registros 11–20');
  assert.equal(e.nodes.get('b').children[1].children[1].textContent,'Registros 1–10');
  nav.children[2].onclick(); assert.equal(body(e.nodes.get('a')).children.length,3);
  assert.equal(nav.children[2].disabled,true);
  nav.children[0].onclick(); assert.equal(body(e.nodes.get('a')).children.length,10);
});
test('ordenar desde otra página vuelve al inicio y conserva el índice del detalle',()=>{
  const e=entorno(), opened=[]; e.tabla('a',['Placa','Volumen'],filas(23),'Vacio',i=>opened.push(i));
  const node=e.nodes.get('a'), nav=node.children[1]; nav.children[2].onclick();
  const header=node.children[0].children[0].children[0].children[0];
  header.cells[1].children[0].onclick(); header.cells[1].children[0].onclick();
  assert.equal(nav.children[1].textContent,'Registros 1–10');
  body(node).children[0].children[0].children[0].onclick(); assert.equal(opened[0],22);
});
test('el refresco de la misma tabla conserva página y maneja menos registros',()=>{
  const e=entorno();e.tabla('a',['Placa','Volumen'],filas(23));
  e.nodes.get('a').children[1].children[2].onclick();
  e.tabla('a',['Placa','Volumen'],filas(23));
  assert.match(e.nodes.get('a').children[1].children[1].textContent,/11–20/);
  e.tabla('a',['Placa','Volumen'],filas(3));
  assert.equal(body(e.nodes.get('a')).children.length,3);
  assert.equal(e.nodes.get('a').children[1].hidden,true);
});
test('un solo siguiente cruza al servidor y anterior vuelve a la última página previa',async()=>{
  const e=entorno();
  const cargar = async offset => {
    e.tabla('a',['Placa','Volumen'],filas(offset ? 7 : 100));
    e.context.paginacion('a',offset,offset ? 7 : 100,delta=>cargar(offset+delta*100));
  };
  await cargar(0);
  const estado = () => e.nodes.get('a').children[1];
  for(let i=0;i<9;i++) await estado().children[2].onclick();
  assert.equal(estado().children[1].textContent,'Registros 91–100');
  assert.equal(estado().children[2].disabled,false);
  await estado().children[2].onclick();
  assert.equal(estado().children[1].textContent,'Registros 101–107');
  assert.equal(estado().children[2].disabled,true);
  await estado().children[0].onclick();
  assert.equal(estado().children[1].textContent,'Registros 91–100');
});
test('siguiente amplía alertas sin botones adicionales ni volver a la primera página',async()=>{
  const e=entorno();let n=100;
  const cargar = async () => {
    e.tabla('a',['Placa','Volumen'],filas(n));
    e.context.paginacion('a',0,n===100 ? 100 : 3,async()=>{n=103;await cargar();},true);
  };
  await cargar();
  for(let i=0;i<10;i++) await e.nodes.get('a').children[1].children[2].onclick();
  assert.equal(e.nodes.get('a').children[1].children[1].textContent,'Registros 101–103');
  assert.equal(e.nodes.get('a').children[1].children[2].disabled,true);
  await e.nodes.get('a').children[1].children[0].onclick();
  assert.equal(e.nodes.get('a').children[1].children[1].textContent,'Registros 91–100');
});
test('un último bloque vacío permite regresar en vez de perder la navegación',async()=>{
  const e=entorno();
  const cargar = async offset => {
    e.tabla('a',['Placa','Volumen'],filas(offset ? 0 : 100));
    e.context.paginacion('a',offset,offset ? 0 : 100,delta=>cargar(offset+delta*100));
  };
  await cargar(0);
  for(let i=0;i<10;i++) await e.nodes.get('a').children[1].children[2].onclick();
  assert.equal(e.nodes.get('a').children[1].children[0].disabled,false);
  await e.nodes.get('a').children[1].children[0].onclick();
  assert.equal(e.nodes.get('a').children[1].children[1].textContent,'Registros 91–100');
});
test('datos nuevos conservan orden descendente y página elegidos al refrescar',()=>{
  const e=entorno();e.tabla('a',['Placa','Volumen'],filas(23));
  const node=e.nodes.get('a');
  const sort=node.children[0].children[0].children[0].children[0].cells[1].children[0];
  sort.onclick();sort.onclick();node.children[1].children[2].onclick();
  const changed=filas(24);e.tabla('a',['Placa','Volumen'],changed);
  assert.match(node.children[1].children[1].textContent,/11–20/);
  assert.equal(body(node).children[0].children[1].children[0],'14');
});
