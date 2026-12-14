// Recurso /prestamos: registro y devolución mediante procedimientos de la BD.
//
// Las credenciales de bibliotecario solo permiten ejecutar estos procedimientos;
// la API no consulta ni modifica directamente la tabla prestamo.
import { Router } from 'express';
import { requiere } from '../auth.js';
import {
  limpiarCadena,
  responderSiInvalido,
  validarDocumento,
  validarEnteroEnRango,
  validarIsbn,
} from '../validaciones.js';

export const rutasPrestamos = Router();

/**
 * @openapi
 * /prestamos/mis:
 *   get:
 *     tags: [Préstamos]
 *     summary: Consultar el historial propio
 *     description: Solo lector. El documento se toma de la sesión, no de la solicitud.
 *     responses:
 *       200:
 *         description: Historial de préstamos del lector autenticado
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items:
 *                 type: object
 *                 properties:
 *                   id_prestamo: { type: integer }
 *                   isbn: { type: string }
 *                   titulo: { type: string }
 *                   numero_ejemplar: { type: integer }
 *                   fecha_inicio: { type: string, format: date }
 *                   fecha_limite: { type: string, format: date }
 *                   fecha_devolucion: { type: string, format: date, nullable: true }
 *                   estado: { type: string, enum: [Devuelto, En mora, Activo] }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasPrestamos.get('/prestamos/mis', requiere('lector'), async (req, res) => {
  const { rows } = await req.db.query(
    'SELECT * FROM historial_lector($1)', [req.sesion.documento]);
  res.json(rows);
});

/**
 * @openapi
 * /prestamos:
 *   post:
 *     tags: [Préstamos]
 *     summary: Registrar un préstamo
 *     description: >
 *       La base asigna un ejemplar disponible y valida las reglas de negocio.
 *       Solo bibliotecario.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             documento: '1000000003'
 *             isbn: '9786666666666'
 *           schema:
 *             type: object
 *             required: [documento, isbn]
 *             properties:
 *               documento: { type: string, example: '1000000003' }
 *               isbn: { type: string, example: '9786666666666' }
 *     responses:
 *       201:
 *         description: Préstamo registrado; la base asigna el ejemplar.
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 mensaje: { type: string }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPrestamos.post('/prestamos', requiere('bibliotecario'), async (req, res) => {
  const { documento, isbn } = req.body ?? {};
  if (responderSiInvalido(res, {
    documento: validarDocumento(documento),
    isbn: validarIsbn(isbn),
  })) {
    return;
  }
  await req.db.query(
    'CALL registrar_prestamo($1, $2)',
    [limpiarCadena(documento), limpiarCadena(isbn)]);
  res.status(201).json({ mensaje: 'Préstamo registrado' });
});

/**
 * @openapi
 * /prestamos/{id}/devolucion:
 *   post:
 *     tags: [Préstamos]
 *     summary: Registrar la devolución de un préstamo
 *     description: Solo bibliotecario. La base valida que el préstamo exista y siga abierto.
 *     parameters:
 *       - in: path
 *         name: id
 *         required: true
 *         schema: { type: integer, minimum: 1 }
 *         example: 7
 *     responses:
 *       204: { description: Devolución registrada }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPrestamos.post('/prestamos/:id/devolucion', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, {
    id: validarEnteroEnRango(req.params.id, 1, 2147483647, 'id de préstamo'),
  })) {
    return;
  }
  await req.db.query('CALL registrar_devolucion($1::integer)', [Number(req.params.id.trim())]);
  res.status(204).end();
});
/**
 * @openapi
 * /prestamos:
 *   get:
 *     tags: [Préstamos]
 *     summary: Consultar los préstamos de un lector
 *     description: Solo bibliotecario. Devuelve el historial del documento indicado.
 *     parameters:
 *       - in: query
 *         name: documento
 *         required: true
 *         schema: { type: string, pattern: '^[0-9]{8,10}$' }
 *         example: '1000000003'
 *     responses:
 *       200:
 *         description: Historial de préstamos del lector
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/HistorialPrestamo' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasPrestamos.get('/prestamos', requiere('bibliotecario'), async (req, res) => {
  const documento = req.query.documento;
  if (responderSiInvalido(res, { documento: validarDocumento(documento) })) {
    return;
  }
  const { rows } = await req.db.query(
    'SELECT * FROM historial_lector($1)', [limpiarCadena(documento)]);
  res.json(rows);
});