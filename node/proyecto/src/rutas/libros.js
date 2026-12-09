// Recurso /libros: catálogo y desactivación controlada por la base.
//
// Regla de oro de este archivo: los datos que llegan del cliente NUNCA se
// pegan dentro del texto del SQL. Van como parámetros ($1, $2, ...) en el
// segundo argumento de query(); el driver los envía aparte y PostgreSQL los
// trata siempre como valores, nunca como código.
import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasLibros = Router();

/**
 * @openapi
 * /libros:
 *   get:
 *     tags: [Libros]
 *     summary: Consultar el catálogo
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
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasLibros.get('/libros', requiere('lector', 'bibliotecario'), async (req, res) => {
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
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasLibros.get('/libros/:isbn', requiere('lector', 'bibliotecario'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM catalogo WHERE isbn = $1', [req.params.isbn]);
  if (rows.length === 0) {
    return res.status(404).json({ error: 'No existe un libro activo con ese ISBN' });
  }
  res.json(rows[0]);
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
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLibros.delete('/libros/:isbn', requiere('bibliotecario'), async (req, res) => {
  await req.db.query('CALL desactivar_libro($1)', [req.params.isbn]);
  res.status(204).end();
});
