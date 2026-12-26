/* Category references, shared across stations; never identify an individual car. */
function categoriaImagenVehiculo(categoria) {
  const key=String(categoria || '').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toUpperCase().replace(/[ -]/g,'');
  return {AUTOMOVIL:'automovil',MOTO:'moto',MOTOCICLETA:'moto',CAMIONETA:'camioneta',CAMION:'camion',TRACTOCAMION:'tractocamion',MINIBUS:'minibus'}[key] || null;
}
function imagenVehiculo(vehiculo) {
  const figure=document.createElement('figure');figure.className='vehicle-reference';
  const category=categoriaImagenVehiculo(vehiculo.categoria);
  if(category) {
    const image=document.createElement('img');image.src=`assets/vehiculos/${category}.png`;
    image.alt=`Imagen de referencia de ${vehiculo.categoria.toLowerCase()}`;
    image.width=1536;image.height=1024;image.decoding='async';
    image.addEventListener('error',()=>{image.hidden=true;figure.classList.add('vehicle-reference-unavailable');},{once:true});
    figure.append(image);
  }
  const caption=document.createElement('figcaption');
  const identity=document.createElement('div');
  const plate=document.createElement('strong');plate.textContent=vehiculo.placa || 'Vehículo';
  const model=document.createElement('span');model.textContent=[vehiculo.marca,vehiculo.modelo,vehiculo.anio].filter(Boolean).join(' · ');
  identity.append(plate,model);
  const type=document.createElement('small');type.textContent=category ? `${vehiculo.categoria} · imagen de referencia` : `${vehiculo.categoria || 'Categoría sin registrar'} · sin imagen disponible`;
  caption.append(identity,type);figure.append(caption);return figure;
}
