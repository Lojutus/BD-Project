// CAPA DE DATOS: pide a la API y guarda el resultado en la colección `datos`.
// No toca el HTML. Uso: await traer('libros', '/libros')  →  datos.libros
const datos = {};

function mensajeDeError(cuerpo, respaldo) {
  if (cuerpo?.campos && typeof cuerpo.campos === 'object') {
    const detalles = Object.entries(cuerpo.campos)
      .map(([campo, msg]) => `${campo}: ${msg}`)
      .join(' · ');
    if (detalles) {
      return cuerpo.error ? `${cuerpo.error} (${detalles})` : detalles;
    }
  }
  return cuerpo?.error ?? respaldo;
}

async function traer(nombre, ruta) {
  const res = await api(ruta);
  if (!res.ok) {
    const cuerpo = await res.json().catch(() => ({}));
    throw new Error(mensajeDeError(cuerpo, `Error ${res.status} al pedir ${ruta}`));
  }
  datos[nombre] = await res.json();
  return datos[nombre];
}