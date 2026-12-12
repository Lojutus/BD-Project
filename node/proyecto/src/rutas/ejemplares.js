// Recurso /ejemplares: administración de las copias físicas de cada libro.
//
// Solo el perfil bibliotecario entra aquí. La API usa las funciones y
// procedimientos autorizados de la base; no accede directamente a la tabla.
import { Router } from 'express';
import { requiere } from '../auth.js';
import {
  limpiarCadena,
  responderSiInvalido,
  validarEnteroEnRango,
  validarIsbn,
} from '../validaciones.js';

export const rutasEjemplares = Router();

/**
 * @openapi
 * components:
 *   parameters:
 *     NumeroEjemplar:
 *       in: path
 *       name: numero
 *       required: true
 *       schema: { type: integer, minimum: 1, maximum: 32767 }
 *       example: 4
 *   schemas:
 *     Ejemplar:
 *       type: object
 *       properties:
 *         numero_ejemplar: { type: integer, example: 4 }
 *         isbn_libro: { type: string, example: '9786666666666' }
 *         estado_ejemplar: { type: integer, minimum: 1, maximum: 10, description: 'Estado físico: 10 = nuevo, 1 = muy deteriorado' }
 *         activo: { type: boolean }
 */

/**
 * @openapi
 * /ejemplares:
 *   get:
 *     tags: [Ejemplares]
 *     summary: Listar los ejemplares de un libro
 *     description: Solo bibliotecario. Incluye ejemplares activos e inactivos.
 *     parameters:
 *       - in: query
 *         name: isbn
 *         required: true
 *         schema: { type: string, pattern: '^[0-9]{13}$' }
 *         example: '9786666666666'
 *     responses:
 *       200:
 *         description: Ejemplares del libro, ordenados por número
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/Ejemplar' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasEjemplares.get('/ejemplares', requiere('bibliotecario'), async (req, res) => {
  const isbn = req.query.isbn;
  if (responderSiInvalido(res, { isbn: validarIsbn(isbn) })) {
    return;
  }
  const isbnLimpio = limpiarCadena(isbn);
  const { rows } = await req.db.query('SELECT * FROM listar_ejemplares($1)', [isbnLimpio]);
  if (rows.length === 0) {
    const libro = await req.db.query('SELECT existe_libro($1) AS existe', [isbnLimpio]);
    if (!libro.rows[0].existe) {
      return res.status(404).json({ error: `No existe un libro con ISBN ${isbnLimpio}` });
    }
  }
  res.json(rows);
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   get:
 *     tags: [Ejemplares]
 *     summary: Consultar un ejemplar
 *     description: Solo bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     responses:
 *       200:
 *         description: El ejemplar
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Ejemplar' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasEjemplares.get('/ejemplares/:isbn/:numero', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, {
    isbn: validarIsbn(req.params.isbn),
    numero: validarEnteroEnRango(req.params.numero, 1, 32767, 'número de ejemplar'),
  })) {
    return;
  }
  const isbn = limpiarCadena(req.params.isbn);
  const numero = Number(req.params.numero.trim());
  const { rows } = await req.db.query(
    'SELECT * FROM obtener_ejemplar($1, $2::smallint)', [isbn, numero]);
  if (rows.length === 0) {
    return res.status(404).json({ error: `No existe el ejemplar ${numero} del libro ${isbn}` });
  }
  res.json(rows[0]);
});

/**
 * @openapi
 * /ejemplares:
 *   post:
 *     tags: [Ejemplares]
 *     summary: Dar de alta un ejemplar
 *     description: Solo bibliotecario. El libro debe existir y estar activo. El estado predeterminado es 10.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             isbn: '9786666666666'
 *             numero_ejemplar: 5
 *             estado_ejemplar: 10
 *           schema:
 *             type: object
 *             required: [isbn, numero_ejemplar]
 *             properties:
 *               isbn: { type: string, pattern: '^[0-9]{13}$', example: '9786666666666' }
 *               numero_ejemplar: { type: integer, minimum: 1, maximum: 32767, example: 5 }
 *               estado_ejemplar: { type: integer, minimum: 1, maximum: 10, default: 10 }
 *     responses:
 *       201: { description: Ejemplar creado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasEjemplares.post('/ejemplares', requiere('bibliotecario'), async (req, res) => {
  const { isbn, numero_ejemplar, estado_ejemplar } = req.body ?? {};
  const estadoValor = estado_ejemplar === undefined ? 10 : estado_ejemplar;
  if (responderSiInvalido(res, {
    isbn: validarIsbn(isbn),
    numero_ejemplar: validarEnteroEnRango(numero_ejemplar, 1, 32767, 'número de ejemplar'),
    estado_ejemplar: validarEnteroEnRango(estadoValor, 1, 10, 'estado del ejemplar'),
  })) {
    return;
  }
  const isbnLimpio = limpiarCadena(isbn);
  const numero = Number(String(numero_ejemplar).trim());
  const estado = Number(String(estadoValor).trim());
  // La existencia del libro, su estado activo y duplicados se validan atómicamente en crear_ejemplar.
  await req.db.query(
    'CALL crear_ejemplar($1::varchar, $2::smallint, $3::smallint)',
    [isbnLimpio, numero, estado]);
  const creado = await req.db.query(
    'SELECT * FROM obtener_ejemplar($1, $2::smallint)', [isbnLimpio, numero]);
  res.status(201).json(creado.rows[0]);
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   put:
 *     tags: [Ejemplares]
 *     summary: Editar el estado físico de un ejemplar
 *     description: Solo bibliotecario. La base rechaza la edición si está desactivado o tiene un préstamo abierto.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             estado_ejemplar: 8
 *           schema:
 *             type: object
 *             required: [estado_ejemplar]
 *             properties:
 *               estado_ejemplar: { type: integer, minimum: 1, maximum: 10, example: 8 }
 *     responses:
 *       200: { description: Ejemplar actualizado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasEjemplares.put('/ejemplares/:isbn/:numero', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, {
    isbn: validarIsbn(req.params.isbn),
    numero: validarEnteroEnRango(req.params.numero, 1, 32767, 'número de ejemplar'),
    estado_ejemplar: validarEnteroEnRango(req.body?.estado_ejemplar, 1, 10, 'estado del ejemplar'),
  })) {
    return;
  }
  const isbn = limpiarCadena(req.params.isbn);
  const numero = Number(req.params.numero.trim());
  const estado = Number(String(req.body.estado_ejemplar).trim());
  // Existencia, estado activo y préstamos abiertos se validan atómicamente en editar_ejemplar.
  await req.db.query(
    'CALL editar_ejemplar($1::varchar, $2::smallint, $3::smallint)',
    [isbn, numero, estado]);
  const actualizado = await req.db.query(
    'SELECT * FROM obtener_ejemplar($1, $2::smallint)', [isbn, numero]);
  res.json(actualizado.rows[0]);
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   delete:
 *     tags: [Ejemplares]
 *     summary: Dar de baja un ejemplar
 *     description: Baja lógica; la base rechaza la operación si tiene un préstamo abierto.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     responses:
 *       204: { description: Ejemplar desactivado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasEjemplares.delete('/ejemplares/:isbn/:numero', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, {
    isbn: validarIsbn(req.params.isbn),
    numero: validarEnteroEnRango(req.params.numero, 1, 32767, 'número de ejemplar'),
  })) {
    return;
  }
  const isbn = limpiarCadena(req.params.isbn);
  const numero = Number(req.params.numero.trim());
  // Existencia, estado inactivo y préstamos abiertos se validan atómicamente en desactivar_ejemplar.
  await req.db.query(
    'CALL desactivar_ejemplar($1::varchar, $2::smallint)',
    [isbn, numero]);
  res.status(204).end();
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}/activar:
 *   patch:
 *     tags: [Ejemplares]
 *     summary: Reactivar un ejemplar
 *     description: Solo bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     responses:
 *       200: { description: Ejemplar reactivado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 */
rutasEjemplares.patch('/ejemplares/:isbn/:numero/activar', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, {
    isbn: validarIsbn(req.params.isbn),
    numero: validarEnteroEnRango(req.params.numero, 1, 32767, 'número de ejemplar'),
  })) {
    return;
  }
  const isbn = limpiarCadena(req.params.isbn);
  const numero = Number(req.params.numero.trim());
  // Existencia y estado activo se validan atómicamente en activar_ejemplar.
  await req.db.query(
    'CALL activar_ejemplar($1::varchar, $2::smallint)',
    [isbn, numero]);
  const actualizado = await req.db.query(
    'SELECT * FROM obtener_ejemplar($1, $2::smallint)', [isbn, numero]);
  res.json(actualizado.rows[0]);
});
