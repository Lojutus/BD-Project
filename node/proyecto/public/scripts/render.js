// CAPA DE VISTA: convierte un arreglo de `datos` en HTML. No hace peticiones.
// Es el archivo que se puede cambiar para mejorar cómo se ve la información.

function formatear(valor) {
  if (valor === null || valor === undefined) return '';
  if (typeof valor === 'boolean') return valor ? 'Sí' : 'No';
  // Las fechas pueden llegar como "2026-12-10T00:00:00.000Z": se muestra solo el día.
  if (typeof valor === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(valor)) return valor.slice(0, 10);
  return String(valor);
}

// columnas es opcional: [{ campo: 'titulo', titulo: 'Título' }, ...]
// Sin columnas, usa todas las que trae la primera fila.
// accionFila es opcional: { titulo: 'Acción', render: (fila) => HTMLElement }
function pintarTabla(idTabla, filas, columnas = null, accionFila = null) {
  const tabla = document.getElementById(idTabla);
  tabla.replaceChildren();
  if (filas.length === 0) {
    tabla.createCaption().textContent = 'Sin datos';
    return;
  }
  const cols = [
    ...(columnas ?? Object.keys(filas[0]).map((campo) => ({ campo, titulo: campo.replaceAll('_', ' ') }))),
    ...(accionFila ? [accionFila] : []),
  ];

  const cabecera = tabla.createTHead().insertRow();
  for (const { titulo } of cols) {
    const th = document.createElement('th');
    th.textContent = titulo;
    cabecera.append(th);
  }
  const cuerpo = tabla.createTBody();
  for (const fila of filas) {
    const tr = cuerpo.insertRow();
    for (const col of cols) {
      const td = tr.insertCell();
      if (typeof col.render === 'function') {
        td.append(col.render(fila));
      } else {
        td.textContent = formatear(fila[col.campo]);
      }
    }
  }
}

function mostrarMensaje(texto) {
  const mensaje = document.getElementById('mensaje');
  mensaje.textContent = texto;
  mensaje.dataset.estado = texto === '' ? '' : (texto instanceof Error ? 'error' : 'ok');
  if (texto !== '') {
    const behavior = window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth';
    window.scrollTo({ top: 0, behavior });
  }
}

// Ejecuta una tarea y muestra en pantalla cualquier error.
async function intentar(tarea) {
  mostrarMensaje('');
  try { await tarea(); } catch (e) { mostrarMensaje(e); }
}
// Convierte un <form> en un objeto { nombre: valor }. Omite los campos vacíos.
function leerForm(form) {
  const campos = {};
  for (const [nombre, valor] of new FormData(form)) {
    const limpio = nombre === 'contrasena' ? valor : valor.trim();  // la clave no se recorta
    if (limpio !== '') campos[nombre] = limpio;
  }
  return campos;
}

// Al enviar el formulario: lee los campos, ejecuta la acción, y muestra el
// resultado. `despues` (opcional) recarga las tablas y recibe los mismos campos.
function conectarForm(idForm, accion, textoExito, despues = null) {
  const form = document.getElementById(idForm);
  form.addEventListener('submit', (e) => {
    e.preventDefault();
    intentar(async () => {
      const campos = leerForm(form);
      await accion(campos);
      form.reset();
      if (despues) await despues(campos);
      mostrarMensaje(textoExito);
    });
  });
}