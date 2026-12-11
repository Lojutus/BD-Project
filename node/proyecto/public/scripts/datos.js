// CAPA DE DATOS: pide a la API y guarda el resultado en la colección `datos`.
// No toca el HTML. Uso: await traer('libros', '/libros')  →  datos.libros
const datos = {};

async function traer(nombre, ruta) {
  const res = await api(ruta);
  if (!res.ok) {
    const cuerpo = await res.json().catch(() => ({}));
    throw new Error(cuerpo.error ?? `Error ${res.status} al pedir ${ruta}`);
  }
  datos[nombre] = await res.json();
  return datos[nombre];
}