const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const source=fs.readFileSync('web/frontend/resumen.js','utf8');
const context=vm.createContext({Map,Number,String});
vm.runInContext(source.slice(0,source.indexOf('const resumenIndicadores')),context);
const model=(data,unit='L')=>context.modeloResumen(data,unit);
test('nine-indicator summary separates units, groups stations, and retains negative tank balances',()=>{
 const data={alertas:[{estado:'PENDIENTE',total:3},{estado:'PENDIENTE',total:2},{estado:'ATENDIDA',total:1}],
 propietarios:[{nombre:'Titular',unidad:'L',volumen:1500,vehiculos:2,operaciones:8},{nombre:'Otro',unidad:'m³',volumen:90000}],
 reglas:[{regla:'Capacidad',operaciones_todas:4,alertas:6}],
 volumen_estaciones:[{estacion:'A',unidad:'L',volumen:100},{estacion:'A',unidad:'L',volumen:200},{estacion:'A',unidad:'m³',volumen:9000}],
 inventario:[{unidad:'L',recibidos:10,vendidos:20,saldo_estimado:-2},{unidad:'m³',saldo_estimado:999}],
 actividad:[{dia_semana:1,hora:8,operaciones:12}],vehiculos:[],capacidad_doble:[{placa:'ABC',factor:2.5}],
 categorias:[{categoria:'CAMION',unidad:'L',real_comparable:100,esperado:150},{categoria:'CAMION',unidad:'L',real_comparable:30,esperado:50}, {categoria:'AUTO',unidad:'L',real_comparable:0,esperado:null}]};
 const m=model(data);
 assert.equal(m.alertas[0].valor,5);assert.equal(m.propietarios.length,1);
 assert.equal(m.estaciones[0].valor,300);assert.equal(m.inventario[2].valor,-2);
 assert.equal(m.reglas[0].valor,4);assert.equal(m.capacidad[0].valor,2.5);
 assert.equal(m.categorias.find(c=>c.nombre==='CAMION').referencia,200);
 assert.equal(m.categorias.find(c=>c.nombre==='AUTO').comparable,false);
 assert.equal(model(data,'m³').propietarios[0].valor,90000);
});
test('empty results stay empty instead of inventing summary values',()=>{
 const m=model({});assert.equal(m.tieneInventario,false);
 for(const k of ['alertas','propietarios','reglas','estaciones','actividad','vehiculos','capacidad','categorias']) assert.equal(m[k].length,0);
});
const vehicles=vm.createContext({});vm.runInContext(fs.readFileSync('web/frontend/vehiculos-imagen.js','utf8'),vehicles);
test('vehicle photos match all registered categories and never substitute a different category',()=>{
 for(const category of ['AUTOMOVIL','MOTO','CAMIONETA','CAMION','TRACTOCAMION','MINIBUS']) {
   const image=vehicles.categoriaImagenVehiculo(category);assert.ok(image);
   assert.ok(fs.existsSync('web/frontend/assets/vehiculos/'+image+'.png'));
 }
 assert.equal(vehicles.categoriaImagenVehiculo('Tractocamión'),'tractocamion');
 assert.equal(vehicles.categoriaImagenVehiculo('desconocido'),null);
});
