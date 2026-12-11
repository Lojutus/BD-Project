// Recurso /ejemplares: administración de las copias físicas de cada libro.
//
// Solo el perfil bibliotecario entra aquí. La API no lee ni escribe la tabla
// ejemplar: consulta con la función listar_ejemplares y escribe con los
// procedimientos crear_ejemplar, editar_ejemplar, desactivar_ejemplar y
// activar_ejemplar (todos SECURITY DEFINER, concedidos en roles.sql).
//
// Las reglas de negocio las aplica la base; por ejemplo, editar_ejemplar y
// desactivar_ejemplar rechazan un ejemplar con un préstamo abierto (RAISE →
// 422). Antes de llamar a cada procedimiento la ruta consulta el ejemplar para
// responder 404 (no existe) o 409 (ya existe / ya está en ese estado) con el
// código HTTP correcto; si en medio otra petición cambia los datos, el
// procedimiento vuelve a validar y su error se traduce en errores.js.
import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasEjemplares = Router();

const ISBN = /^[0-9]{13}$/;

// Convierte a entero y comprueba el rango; undefined si no es válido.
function entero(valor, min, max) {
  const texto = String(valor ?? '').trim();
  if (!/^[0-9]+$/.test(texto)) return undefined;
  const n = Number(texto);
  return n >= min && n <= max ? n : undefined;
}

// Valida :isbn y :numero de la URL. Responde 400 y devuelve null si fallan.
function claveDe(req, res) {
  const { isbn } = req.params;
  const numero = entero(req.params.numero, 1, 32767);
  if (!ISBN.test(isbn) || numero === undefined) {
    res.status(400).json({ error: 'El ISBN debe tener 13 dígitos y el número de ejemplar ser un entero positivo' });
    return null;
  }
  return { isbn, numero };
}

async function buscarEjemplar(db, isbn, numero) {
  const { rows } = await db.query(
    'SELECT * FROM listar_ejemplares($1) WHERE numero_ejemplar = $2', [isbn, numero]);
  return rows[0];
}

async function existeLibro(db, isbn) {
  const { rows } = await db.query('SELECT 1 FROM listar_libros() WHERE isbn = $1', [isbn]);
  return rows.length > 0;
}

function noExiste(res, isbn, numero) {
  return res.status(404).json({ error: `No existe el ejemplar ${numero} del libro ${isbn}` });
}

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
 *     description: >
 *       Solo bibliotecario. Llama a la función `listar_ejemplares(isbn)`;
 *       incluye los ejemplares desactivados.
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
  if (typeof isbn !== 'string' || !ISBN.test(isbn)) {
    return res.status(400).json({ error: 'Se requiere el parámetro isbn con 13 dígitos' });
  }
  const { rows } = await req.db.query('SELECT * FROM listar_ejemplares($1)', [isbn]);
  if (rows.length === 0 && !(await existeLibro(req.db, isbn))) {
    return res.status(404).json({ error: `No existe un libro con ISBN ${isbn}` });
  }
  res.json(rows);
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   get:
 *     tags: [Ejemplares]
 *     summary: Consultar un ejemplar
 *     description: Solo bibliotecario. Usa `listar_ejemplares(isbn)` filtrado por número.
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
  const clave = claveDe(req, res);
  if (!clave) return;
  const ejemplar = await buscarEjemplar(req.db, clave.isbn, clave.numero);
  if (!ejemplar) return noExiste(res, clave.isbn, clave.numero);
  res.json(ejemplar);
});

/**
 * @openapi
 * /ejemplares:
 *   post:
 *     tags: [Ejemplares]
 *     summary: Dar de alta un ejemplar
 *     description: >
 *       Solo bibliotecario. Llama a `crear_ejemplar(isbn, numero, estado)`.
 *       El libro debe existir y estar activo; el número no puede repetirse
 *       dentro del mismo libro. Si se omite, el estado es 10 (nuevo).
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [isbn, numero_ejemplar]
 *             properties:
 *               isbn: { type: string, pattern: '^[0-9]{13}$', example: '9786666666666' }
 *               numero_ejemplar: { type: integer, minimum: 1, example: 5 }
 *               estado_ejemplar: { type: integer, minimum: 1, maximum: 10, default: 10 }
 *     responses:
 *       201:
 *         description: Ejemplar creado
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Ejemplar' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404:
 *         description: No existe un libro con ese ISBN (404)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 *       409:
 *         description: Ya existe ese número de ejemplar para el libro (409)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 *       422:
 *         description: El libro está desactivado (422)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 */
rutasEjemplares.post('/ejemplares', requiere('bibliotecario'), async (req, res) => {
  const { isbn, numero_ejemplar, estado_ejemplar } = req.body ?? {};
  const numero = entero(numero_ejemplar, 1, 32767);
  const estado = estado_ejemplar === undefined ? 10 : entero(estado_ejemplar, 1, 10);
  if (typeof isbn !== 'string' || !ISBN.test(isbn) || numero === undefined || estado === undefined) {
    return res.status(400).json({
      error: 'Se requieren isbn (13 dígitos), numero_ejemplar (entero positivo) y, opcionalmente, estado_ejemplar entre 1 y 10',
    });
  }
  if (!(await existeLibro(req.db, isbn))) {
    return res.status(404).json({ error: `No existe un libro con ISBN ${isbn}` });
  }
  if (await buscarEjemplar(req.db, isbn, numero)) {
    return res.status(409).json({ error: `Ya existe el ejemplar ${numero} del libro ${isbn}` });
  }
  await req.db.query('CALL crear_ejemplar($1::varchar, $2::smallint, $3::smallint)', [isbn, numero, estado]);
  res.status(201).json(await buscarEjemplar(req.db, isbn, numero));
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   put:
 *     tags: [Ejemplares]
 *     summary: Editar el estado físico de un ejemplar
 *     description: >
 *       Solo bibliotecario. Llama a `editar_ejemplar(isbn, numero, estado)`.
 *       La base rechaza la edición si el ejemplar está desactivado o tiene un
 *       préstamo abierto.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [estado_ejemplar]
 *             properties:
 *               estado_ejemplar: { type: integer, minimum: 1, maximum: 10, example: 8 }
 *     responses:
 *       200:
 *         description: Ejemplar actualizado
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Ejemplar' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       422:
 *         description: El ejemplar tiene un préstamo abierto o está desactivado (422)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 */
rutasEjemplares.put('/ejemplares/:isbn/:numero', requiere('bibliotecario'), async (req, res) => {
  const clave = claveDe(req, res);
  if (!clave) return;
  const estado = entero(req.body?.estado_ejemplar, 1, 10);
  if (estado === undefined) {
    return res.status(400).json({ error: 'Se requiere estado_ejemplar entre 1 y 10' });
  }
  if (!(await buscarEjemplar(req.db, clave.isbn, clave.numero))) {
    return noExiste(res, clave.isbn, clave.numero);
  }
  await req.db.query('CALL editar_ejemplar($1::varchar, $2::smallint, $3::smallint)',
    [clave.isbn, clave.numero, estado]);
  res.json(await buscarEjemplar(req.db, clave.isbn, clave.numero));
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}:
 *   delete:
 *     tags: [Ejemplares]
 *     summary: Dar de baja un ejemplar (baja lógica)
 *     description: >
 *       Solo bibliotecario. Llama a `desactivar_ejemplar(isbn, numero)`: marca
 *       el ejemplar como inactivo y conserva su historial de préstamos. La base
 *       rechaza la baja si el ejemplar tiene un préstamo abierto.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     responses:
 *       204: { description: Ejemplar desactivado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       409:
 *         description: El ejemplar ya está desactivado (409)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 *       422:
 *         description: El ejemplar tiene un préstamo abierto (422)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 */
rutasEjemplares.delete('/ejemplares/:isbn/:numero', requiere('bibliotecario'), async (req, res) => {
  const clave = claveDe(req, res);
  if (!clave) return;
  const ejemplar = await buscarEjemplar(req.db, clave.isbn, clave.numero);
  if (!ejemplar) return noExiste(res, clave.isbn, clave.numero);
  if (!ejemplar.activo) {
    return res.status(409).json({ error: `El ejemplar ${clave.numero} del libro ${clave.isbn} ya está desactivado` });
  }
  await req.db.query('CALL desactivar_ejemplar($1::varchar, $2::smallint)', [clave.isbn, clave.numero]);
  res.status(204).end();
});

/**
 * @openapi
 * /ejemplares/{isbn}/{numero}/activar:
 *   patch:
 *     tags: [Ejemplares]
 *     summary: Reactivar un ejemplar
 *     description: Solo bibliotecario. Llama a `activar_ejemplar(isbn, numero)`.
 *     parameters:
 *       - $ref: '#/components/parameters/Isbn'
 *       - $ref: '#/components/parameters/NumeroEjemplar'
 *     responses:
 *       200:
 *         description: Ejemplar reactivado
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Ejemplar' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 *       409:
 *         description: El ejemplar ya está activo (409)
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 */
rutasEjemplares.patch('/ejemplares/:isbn/:numero/activar', requiere('bibliotecario'), async (req, res) => {
  const clave = claveDe(req, res);
  if (!clave) return;
  const ejemplar = await buscarEjemplar(req.db, clave.isbn, clave.numero);
  if (!ejemplar) return noExiste(res, clave.isbn, clave.numero);
  if (ejemplar.activo) {
    return res.status(409).json({ error: `El ejemplar ${clave.numero} del libro ${clave.isbn} ya está activo` });
  }
  await req.db.query('CALL activar_ejemplar($1::varchar, $2::smallint)', [clave.isbn, clave.numero]);
  res.json(await buscarEjemplar(req.db, clave.isbn, clave.numero));
});
