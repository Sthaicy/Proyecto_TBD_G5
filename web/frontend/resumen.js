/* Presentation of the nine existing indicators. No additional API or writes. */
function modeloResumen(datos, unidad) {
  const n = value => Number(value) || 0;
  const agrupar = (filas, clave, valor) => {
    const grupos = new Map();
    for (const fila of filas || []) {
      const key = clave(fila);
      grupos.set(key, (grupos.get(key) || 0) + n(valor(fila)));
    }
    return [...grupos].map(([nombre, valor]) => ({nombre, valor})).sort((a,b) => b.valor-a.valor || a.nombre.localeCompare(b.nombre));
  };
  const compatibles = filas => (filas || []).filter(f => f.unidad === unidad);
  const etiquetasRegla = {CONSUMO_ESPERADO:'Consumo esperado',LIMITE_FRECUENCIA:'Frecuencia de cargas',LIMITE_VOLUMEN:'Límite de volumen'};
  const estados = {PENDIENTE:'Pendiente',EN_REVISION:'En revisión',CONFIRMADA:'Confirmada',DESCARTADA:'Descartada',ATENDIDA:'Atendida'};
  return {
    alertas: agrupar(datos.alertas, a => estados[a.estado] || a.estado, a => a.total),
    propietarios: compatibles(datos.propietarios).map(p => ({nombre:p.nombre,valor:n(p.volumen),detalle:`${p.vehiculos} vehículos · ${p.operaciones} operaciones`})),
    reglas: (datos.reglas || []).map(r => ({nombre:etiquetasRegla[String(r.regla || '').replace(/^H26:\s*/, '')] || r.regla || `Regla ${r.id_regla}`,valor:n(r.operaciones_todas),detalle:`${r.regla || ''} · ${r.alertas} alertas`})).sort((a,b) => b.valor-a.valor),
    estaciones: agrupar(compatibles(datos.volumen_estaciones), v => v.estacion, v => v.volumen),
    inventario: ['recibidos','vendidos','saldo_estimado'].map((k,i) => ({nombre:['Recibido','Vendido','Saldo al corte'][i],valor:compatibles(datos.inventario).reduce((s,f)=>s+n(f[k]),0)})),
    tieneInventario: compatibles(datos.inventario).length > 0,
    actividad: datos.actividad || [],
    vehiculos: compatibles(datos.vehiculos).map(v => ({nombre:v.placa,valor:n(v.volumen),detalle:v.categoria})),
    capacidad: (datos.capacidad_doble || []).map(v => ({nombre:v.placa,valor:n(v.factor),detalle:`${v.operaciones_excedidas} operaciones · ${v.combustible}`})).sort((a,b)=>b.valor-a.valor),
    categorias: agrupar(compatibles(datos.categorias), c=>c.categoria, c=>c.real_comparable).map(c => ({...c,
      referencia:compatibles(datos.categorias).filter(f=>f.categoria===c.nombre).reduce((s,f)=>s+n(f.esperado),0),
      comparable:compatibles(datos.categorias).some(f=>f.categoria===c.nombre && f.esperado != null)
    }))
  };
}

const resumenIndicadores = (() => {
  const $ = id => document.getElementById(id);
  const numero = new Intl.NumberFormat('es-BO',{maximumFractionDigits:1});
  let ultimo, alcance = 'Nacional';
  const node = (tag, cls, text) => {
    const element=document.createElement(tag);
    if(cls) element.className=cls;
    if(text !== undefined) element.textContent=text;
    return element;
  };
  const svgNode = (tag, attrs, text) => {
    const element=document.createElementNS('http://www.w3.org/2000/svg',tag);
    for(const [k,v] of Object.entries(attrs)) element.setAttribute(k,String(v));
    if(text !== undefined) element.textContent=text;
    return element;
  };
  function chart(label) {
    const svg=svgNode('svg',{viewBox:'0 0 360 130',role:'img','aria-label':label});
    svg.append(svgNode('title',{},label));
    return svg;
  }
  function ranked(rows, unit, color='teal', dual=false, vertical=false) {
    const selected=rows.slice(0,4);
    if(!selected.length) return node('p','overview-empty','Sin registros en este período');
    const svg=chart(selected.map(r=>`${r.nombre}: ${numero.format(r.valor)} ${unit}${dual ? `; referencia ${r.comparable ? numero.format(r.referencia) : 'no disponible'}` : ''}`).join('. '));
    const min=Math.min(0,...selected.map(r=>r.valor));
    const max=Math.max(1,...selected.flatMap(r=>[r.valor,dual?r.referencia:0]));
    if(vertical) {
      const base=100, h=74;
      selected.forEach((r,i)=>{
        const x=25+i*87;
        const bar=svgNode('rect',{x,y:base-h*r.valor/max,width:43,height:Math.max(0,h*r.valor/max),rx:4,class:'plot-'+color});
        bar.append(svgNode('title',{},`${r.nombre}: ${numero.format(r.valor)} ${unit}`));svg.append(bar);
        svg.append(svgNode('text',{x:x+21,y:base-h*r.valor/max-7,'text-anchor':'middle',class:'plot-value'},numero.format(r.valor)));
        const short=r.nombre.includes(' - ')?r.nombre.split(' - ').at(-1):r.nombre;
        const label=svgNode('text',{x:x+21,y:120,'text-anchor':'middle',class:'plot-label'},short.length>13?short.slice(0,12)+'…':short);
        label.append(svgNode('title',{},r.nombre));svg.append(label);
      });
      return svg;
    }
    const x = v => 142+(v-min)/(max-min)*160, zero=x(0);
    selected.forEach((r,i)=>{
      const y=14+i*31;
      const name=svgNode('text',{x:0,y:y+6,class:'plot-label'},r.nombre.length>22?r.nombre.slice(0,21)+'…':r.nombre);
      name.append(svgNode('title',{},r.nombre+(r.detalle?' · '+r.detalle:'')));svg.append(name);
      const bar=svgNode('rect',{x:Math.min(zero,x(r.valor)),y,width:Math.abs(x(r.valor)-zero),height:dual?7:11,rx:3,class:'plot-'+color});
      bar.append(svgNode('title',{},`${r.nombre}: ${numero.format(r.valor)} ${unit}`));svg.append(bar);
      if(dual && r.comparable) {
        const reference=svgNode('rect',{x:zero,y:y+10,width:Math.max(0,x(r.referencia)-zero),height:7,rx:3,class:'plot-reference'});
        reference.append(svgNode('title',{},`${r.nombre} · Referencia: ${numero.format(r.referencia)} ${unit}`));svg.append(reference);
      }
      svg.append(svgNode('text',{x:358,y:y+9,'text-anchor':'end',class:'plot-value'},numero.format(r.valor)));
    });
    return svg;
  }
  function donut(rows) {
    if(!rows.length) return node('p','overview-empty','Sin alertas en este período');
    const total=rows.reduce((s,r)=>s+r.valor,0);
    if(!total) return node('p','overview-empty','Sin alertas en este período');
    const svg=chart(rows.map(r=>r.nombre+': '+numero.format(r.valor)).join('. '));
    let offset=0;
    const tones={'Pendiente':'amber','En revisión':'blue','Confirmada':'teal','Descartada':'slate','Atendida':'violet'};
    rows.forEach((r,i)=>{
      const value=r.valor/total*100;
      svg.append(svgNode('circle',{cx:64,cy:65,r:44,fill:'none','stroke-width':12,pathLength:100,'stroke-dasharray':`${value} ${100-value}`,'stroke-dashoffset':-offset,transform:'rotate(-90 64 65)',class:'plot-stroke-'+(tones[r.nombre] || 'slate')}));
      offset+=value;
      svg.append(svgNode('circle',{cx:143,cy:18+i*23,r:3.5,class:'plot-'+(tones[r.nombre] || 'slate')}));
      svg.append(svgNode('text',{x:155,y:22+i*23,class:'plot-label'},r.nombre));
      svg.append(svgNode('text',{x:354,y:22+i*23,'text-anchor':'end',class:'plot-value'},numero.format(r.valor)));
    });
    svg.append(svgNode('text',{x:64,y:66,'text-anchor':'middle',class:'plot-total'},numero.format(total)));
    svg.append(svgNode('text',{x:64,y:83,'text-anchor':'middle',class:'plot-label'},'alertas'));
    return svg;
  }
  function heatmap(rows) {
    if(!rows.length) return node('p','overview-empty','Sin actividad en este período');
    const svg=chart('Actividad por día y hora. '+rows.map(r=>['','Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'][r.dia_semana]+' '+r.hora+':00: '+numero.format(r.operaciones)+' operaciones').join('. '));
    const max=Math.max(1,...rows.map(r=>Number(r.operaciones)));
    const values=new Map(rows.map(r=>[r.dia_semana+':'+r.hora,Number(r.operaciones)]));
    ['L','M','X','J','V','S','D'].forEach((d,i)=>{
      svg.append(svgNode('text',{x:0,y:25+i*14,class:'plot-label'},d));
      for(let h=0;h<24;h++) {
        const value=values.get((i+1)+':'+h);
        const rect=svgNode('rect',{x:20+h*14,y:16+i*14,width:11,height:10,rx:2,class:value?'plot-teal':'plot-cell',opacity:value?0.3+0.7*value/max:1});
        rect.append(svgNode('title',{},`${d} ${h}:00 · ${value===undefined?'Fuera de las 20 franjas principales':numero.format(value)+' operaciones'}`));svg.append(rect);
      }
    });
    for(const h of [0,6,12,18,23]) svg.append(svgNode('text',{x:20+h*14,y:126,class:'plot-label'},String(h).padStart(2,'0')));
    return svg;
  }
  function render(datos, ambito='Nacional') {
    ultimo=datos; alcance=ambito; $('resumen-estado').textContent='';
    const select=$('resumen-unidad'), selected=select.value;
    const units=[...new Set(['propietarios','volumen_estaciones','inventario','vehiculos','categorias'].flatMap(k=>(datos[k]||[]).map(r=>r.unidad)).filter(Boolean))].sort();
    select.replaceChildren(...units.map(u=>new Option(u,u)));
    if(units.includes(selected)) select.value=selected;
    select.disabled=!units.length;
    const unit=select.value, m=modeloResumen(datos,unit);
    $('resumen-periodo').textContent=datos.desde.split('-').reverse().join('/')+' — '+datos.hasta.split('-').reverse().join('/');
    $('resumen-ambito').textContent=ambito;
    const cards=[
      ['alertas','Alertas por estado',ambito,'mapa-desglose',()=>donut(m.alertas),'Distribución del período'],
      ['propietarios','Propietarios con varios vehículos','Nacional','indicador-propietarios',()=>ranked(m.propietarios,unit),'Top 4 · volumen acumulado ('+(unit||'—')+')'],
      ['reglas','Operaciones por regla','Nacional','indicador-reglas',()=>ranked(m.reglas,'operaciones','violet'),'Top 4 · operaciones principales y vinculadas'],
      ['estaciones','Abastecimiento por estación',ambito,'indicador-volumen-estaciones',()=>ranked(m.estaciones,unit,'teal',false,true),'Top 4 · volumen ('+(unit||'—')+')'],
      ['inventario','Balance de inventario',ambito,'indicador-inventario',()=>m.tieneInventario?ranked(m.inventario,unit,'blue'):node('p','overview-empty','Sin tanques para esta selección'),'Tanques completos · '+(unit||'—')],
      ['actividad','Horarios de mayor actividad',ambito,'indicador-actividad',()=>heatmap(m.actividad),'20 franjas principales · hora de Bolivia'],
      ['vehiculos','Vehículos con mayor volumen','Nacional','indicador-vehiculos',()=>ranked(m.vehiculos,unit,'blue'),'Top 4 · volumen ('+(unit||'—')+')'],
      ['capacidad','Más de dos capacidades en 24 h','Nacional · L','indicador-capacidad-doble',()=>ranked(m.capacidad,'veces','amber'),'Top 4 · múltiplo de la capacidad del tanque'],
      ['categorias','Abastecido frente a referencia',ambito,'mapa-categorias',()=>m.categorias.some(c=>c.comparable)?ranked(m.categorias.filter(c=>c.comparable),unit,'teal',true):node('p','overview-empty','Sin referencias vigentes'),'Top 4 · abastecido / referencia ('+(unit||'—')+')']
    ];
    const grid=$('resumen-graficas');
    grid.replaceChildren(...cards.map(([id,title,scope,target,plot,caption])=>{
      const article=$('resumen-'+id) || node('article','overview-chart overview-'+id);article.id='resumen-'+id;
      const header=node('div','overview-chart-head');
      const link=node('a','overview-link',title);link.href='#'+target;
      const h=node('h3');h.append(link);header.append(h,node('span','overview-scope',scope));
      const footer=node('p','overview-caption',caption);
      if(id==='categorias') { footer.textContent=`Top 4 · ${unit || '—'}`; footer.append(node('span','overview-key overview-key-actual','Abastecido'),node('span','overview-key overview-key-reference','Referencia')); }
      article.replaceChildren(header,plot(),footer);return article;
    }));
    grid.setAttribute('aria-busy','false');
  }
  function limpiar() { ultimo=null; $('resumen-estado').textContent=''; $('resumen-graficas').replaceChildren(node('p','muted','Consultando indicadores…')); $('resumen-graficas').setAttribute('aria-busy','true'); $('resumen-periodo').textContent=''; $('resumen-ambito').textContent='Nacional'; $('resumen-unidad').replaceChildren(); }
  $('resumen-unidad').addEventListener('change',()=>{if(ultimo) conservarLectura(()=>render(ultimo,alcance));});
  function error() { $('resumen-estado').textContent=ultimo?'No se pudo actualizar el resumen.':'Indicadores no disponibles.'; if(!ultimo) $('resumen-graficas').replaceChildren(); $('resumen-graficas').setAttribute('aria-busy','false'); }
  return {render,limpiar,error};
})();
