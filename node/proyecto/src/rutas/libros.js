// Recurso /libros: catálogo y desactivación controlada por la base.
//
// Regla de oro de este archivo: los datos que llegan del cliente NUNCA se
// pegan dentro del texto del SQL. Van como parámetros ($1, $2, ...) en el
// segundo argumento de query(); el driver los envía aparte y PostgreSQL los
// trata siempre como valores, nunca como código.
import { Router } from 'express';
import { requiere } from '../auth.js';
import {
  limpiarCadena,
  responderSiInvalido,
  validarAnio,
  validarBusqueda,
  validarIsbn,
  validarTexto,
} from '../validaciones.js';

export const rutasLibros = Router();

/**
 * @openapi
 * components:
 *   schemas:
 *     LibroCatalogo:
 *       type: object
 *       properties:
 *         isbn: { type: string }
 *         titulo: { type: string }
 *         autor: { type: string }
 *         categoria: { type: string }
 *         anio_publicacion: { type: integer }
 *         ejemplares_disponibles: { type: integer }
 */

/**
 * @openapi
 * /libros:
 *   get:
 *     tags: [Libros]
 *     summary: Consultar el catálogo activo
 *     description: Libros activos y disponibilidad. Perfiles lector y bibliotecario.
 *     parameters:
 *       - in: query
 *         name: q
 *         schema: { type: string }
 *         description: Texto a buscar en el título o el autor
 *         example: borges
 *     responses:
 *       200:
 *         description: Lista de libros
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/LibroCatalogo' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasLibros.get('/libros', requiere('lector', 'bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { q: validarBusqueda(req.query.q, 200) })) {
    return;
  }
  const q = req.query.q ?? '';
  const { rows } = await req.db.query(
    `SELECT * FROM catalogo
     WHERE  titulo ILIKE '%' || $1 || '%' OR autor ILIKE '%' || $1 || '%'
     ORDER BY titulo`,
    [q]);
  res.json(rows);
});


/**
 * @openapi
 * /libros/gestion:
 *   get:
 *     tags: [Libros]
 *     summary: Consultar todos los libros para gestión
 *     description: Libros activos e inactivos con su disponibilidad. Perfil bibliotecario.
 *     responses:
 *       200:
 *         description: Lista de libros, incluidos los inactivos
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items:
 *                 type: object
 *                 properties:
 *                   isbn: { type: string, example: '9780307474728' }
 *                   titulo: { type: string }
 *                   autor: { type: string }
 *                   categoria: { type: string }
 *                   anio_publicacion: { type: integer }
 *                   ejemplares_disponibles: { type: integer }
 *                   activo: { type: boolean }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasLibros.get('/libros/gestion', requiere('bibliotecario'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM listar_libros()');
  res.json(rows);
});

/**
 * @openapi
 * /libros:
 *   post:
 *     tags: [Libros]
 *     summary: Crear un libro
 *     description: El libro queda activo y sin ejemplares. Perfil bibliotecario.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             isbn: '9788888888888'
 *             titulo: La sombra del viento
 *             autor: Carlos Ruiz Zafon
 *             categoria: Ficcion
 *             anio_publicacion: 2001
 *           schema:
 *             type: object
 *             required: [isbn, titulo, autor]
 *             properties:
 *               isbn: { type: string, example: '9788888888888' }
 *               titulo: { type: string, example: La sombra del viento }
 *               autor: { type: string, example: Carlos Ruiz Zafon }
 *               categoria: { type: string, example: Cuento }
 *               anio_publicacion: { type: integer, example: 2001 }
 *     responses:
 *       201: { description: Libro creado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLibros.post('/libros', requiere('bibliotecario'), async (req, res) => {
  const { isbn, titulo, autor, categoria, anio_publicacion } = req.body ?? {};
  if (responderSiInvalido(res, {
    isbn: validarIsbn(isbn),
    titulo: validarTexto(titulo, 200),
    autor: validarTexto(autor, 120),
    categoria: validarTexto(categoria, 40),
    anio_publicacion: validarAnio(anio_publicacion),
  })) {
    return;
  }
  await req.db.query(
    'CALL crear_libro($1, $2, $3, $4, $5::smallint)',
    [
      limpiarCadena(isbn),
      limpiarCadena(titulo),
      limpiarCadena(autor),
      limpiarCadena(categoria),
      Number(String(anio_publicacion).trim()),
    ]);
  res.status(201).end();
});
/**
 * @openapi
 * /libros/{isbn}:
 *   get:
 *     tags: [Libros]
 *     summary: Consultar un libro
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *     responses:
 *       200:
 *         description: El libro
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/LibroCatalogo' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasLibros.get('/libros/:isbn', requiere('lector', 'bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { isbn: validarIsbn(req.params.isbn) })) {
    return;
  }
  const { rows } = await req.db.query(
    'SELECT * FROM catalogo WHERE isbn = $1', [limpiarCadena(req.params.isbn)]);
  if (rows.length === 0) {
    return res.status(404).json({ error: 'No existe un libro activo con ese ISBN' });
  }
  res.json(rows[0]);
});
/**
 * @openapi
 * /libros/{isbn}:
 *   put:
 *     tags: [Libros]
 *     summary: Editar un libro
 *     description: Llama al procedimiento editar_libro. No cambia el ISBN ni el estado activo. Perfil bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             titulo: Rayuela
 *             autor: Julio Cortazar
 *             categoria: Ficcion
 *             anio_publicacion: 1963
 *           schema:
 *             type: object
 *             required: [titulo, autor]
 *             properties:
 *               titulo: { type: string, example: Ficciones }
 *               autor: { type: string, example: Jorge Luis Borges }
 *               categoria: { type: string, example: Cuento }
 *               anio_publicacion: { type: integer, example: 1944 }
 *     responses:
 *       204: { description: Libro actualizado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLibros.put('/libros/:isbn', requiere('bibliotecario'), async (req, res) => {
  const { titulo, autor, categoria, anio_publicacion } = req.body ?? {};
  if (responderSiInvalido(res, {
    isbn: validarIsbn(req.params.isbn),
    titulo: validarTexto(titulo, 200),
    autor: validarTexto(autor, 120),
    categoria: validarTexto(categoria, 40),
    anio_publicacion: validarAnio(anio_publicacion),
  })) {
    return;
  }
  await req.db.query(
    'CALL editar_libro($1, $2, $3, $4, $5::smallint)',
    [
      limpiarCadena(req.params.isbn),
      limpiarCadena(titulo),
      limpiarCadena(autor),
      limpiarCadena(categoria),
      Number(String(anio_publicacion).trim()),
    ]);
  res.status(204).end();
});
/**
 * @openapi
 * /libros/{isbn}:
 *   delete:
 *     tags: [Libros]
 *     summary: Desactivar un libro
 *     description: >
 *       Llama al procedimiento autorizado por el rol bibliotecario. No elimina
 *       la fila ni el historial de préstamos.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *     responses:
 *       204: { description: Libro dado de baja }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLibros.delete('/libros/:isbn', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { isbn: validarIsbn(req.params.isbn) })) {
    return;
  }
  await req.db.query('CALL desactivar_libro($1)', [limpiarCadena(req.params.isbn)]);
  res.status(204).end();
});
/**
 * @openapi
 * /libros/{isbn}/activar:
 *   patch:
 *     tags: [Libros]
 *     summary: Activar un libro
 *     description: >
 *       Llama al procedimiento activar_libro. El libro vuelve a aparecer en el
 *       catálogo. Perfil bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *     responses:
 *       204: { description: Libro activado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLibros.patch('/libros/:isbn/activar', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { isbn: validarIsbn(req.params.isbn) })) {
    return;
  }
  await req.db.query('CALL activar_libro($1)', [limpiarCadena(req.params.isbn)]);
  res.status(204).end();
});

