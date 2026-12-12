// CAPA DE ACCIONES: escribe en la API (crear, editar, inactivar, activar).
// No toca el HTML. Cada acción recibe un objeto con los campos que necesita:
//   await crearLibro({ isbn: '...', titulo: '...', autor: '...' })

const seg = encodeURIComponent;   // protege los valores que van dentro de la dirección

async function enviar(metodo, ruta, cuerpo = null) {
  const res = await api(ruta, {
    method: metodo,
    body: cuerpo ? JSON.stringify(cuerpo) : undefined
  });
  const texto = await res.text();
  let respuesta = null;
  try { respuesta = texto ? JSON.parse(texto) : null; } catch { /* no era JSON */ }
  if (!res.ok) throw new Error(respuesta?.error ?? `Error ${res.status}`);
  return respuesta;
}

// Libros (bibliotecario)
const crearLibro       = (c) => enviar('POST',   '/libros', c);
const editarLibro      = (c) => enviar('PUT',    `/libros/${seg(c.isbn)}`, c);
const desactivarLibro  = (c) => enviar('DELETE', `/libros/${seg(c.isbn)}`);
const activarLibro     = (c) => enviar('PATCH',  `/libros/${seg(c.isbn)}/activar`);

// Lectores (bibliotecario)
const crearLector      = (c) => enviar('POST',   '/lectores', c);
const editarLector     = (c) => enviar('PUT',    `/lectores/${seg(c.documento)}`, c);
const desactivarLector = (c) => enviar('DELETE', `/lectores/${seg(c.documento)}`);
const activarLector    = (c) => enviar('PATCH',  `/lectores/${seg(c.documento)}/activar`);

// Ejemplares (bibliotecario)
const crearEjemplar      = (c) => enviar('POST',   '/ejemplares', c);
const editarEjemplar     = (c) => enviar('PUT',    `/ejemplares/${seg(c.isbn)}/${seg(c.numero_ejemplar)}`, c);
const desactivarEjemplar = (c) => enviar('DELETE', `/ejemplares/${seg(c.isbn)}/${seg(c.numero_ejemplar)}`);
const activarEjemplar    = (c) => enviar('PATCH',  `/ejemplares/${seg(c.isbn)}/${seg(c.numero_ejemplar)}/activar`);

// Préstamos (bibliotecario)
const registrarPrestamo   = (c) => enviar('POST', '/prestamos', c);
const registrarDevolucion = (c) => enviar('POST', `/prestamos/${seg(c.id)}/devolucion`);

// Personal (administrador)
const crearPersonal      = (c) => enviar('POST',   '/personal', c);
const editarPersonal     = (c) => enviar('PUT',    `/personal/${seg(c.documento)}`, c);
const desactivarPersonal = (c) => enviar('DELETE', `/personal/${seg(c.documento)}`);
const activarPersonal    = (c) => enviar('PATCH',  `/personal/${seg(c.documento)}/activar`);