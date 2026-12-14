// Recurso /personal: administración de cuentas de bibliotecario y auditor.
//
// La API usa consultas protegidas para leer cuentas y procedimientos para
// modificarlas. El rol administrador no tiene acceso directo a las tablas.
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { requiere } from '../auth.js';
import {
  limpiarCadena,
  responderSiInvalido,
  validarContrasena,
  validarCorreo,
  validarDocumento,
  validarTelefono,
  validarTexto,
  validarTipoPersonal,
} from '../validaciones.js';

export const rutasPersonal = Router();

/**
 * @openapi
 * components:
 *   schemas:
 *     Personal:
 *       type: object
 *       properties:
 *         documento: { type: string }
 *         nombres: { type: string }
 *         apellidos: { type: string }
 *         correo: { type: string, format: email }
 *         telefono: { type: string }
 *         tipo_usuario: { type: string, enum: [Bibliotecario, Auditor] }
 *         activo: { type: boolean }
 */

/**
 * @openapi
 * /personal:
 *   get:
 *     tags: [Personal]
 *     summary: Listar cuentas de personal
 *     description: Solo administrador. Las contraseñas no se incluyen.
 *     responses:
 *       200:
 *         description: Cuentas de bibliotecarios y auditores, incluidas las inactivas
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/Personal' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasPersonal.get('/personal', requiere('administrador'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM listar_personal()');
  res.json(rows);
});

/**
 * @openapi
 * /personal/{documento}:
 *   get:
 *     tags: [Personal]
 *     summary: Consultar una cuenta de personal
 *     description: Solo administrador. No devuelve la contraseña.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       200:
 *         description: Cuenta de personal
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Personal' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasPersonal.get('/personal/:documento', requiere('administrador'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  const { rows } = await req.db.query(
    'SELECT * FROM obtener_personal($1)', [limpiarCadena(req.params.documento)]);
  if (rows.length === 0) {
    return res.status(404).json({ error: 'No existe una cuenta de personal con ese documento' });
  }
  res.json(rows[0]);
});

/**
 * @openapi
 * /personal:
 *   post:
 *     tags: [Personal]
 *     summary: Crear una cuenta de bibliotecario o auditor
 *     description: >
 *       Solo administrador. La contraseña se hashea con bcrypt en la API y
 *       llega a PostgreSQL ya hasheada.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             documento: '2000000102'
 *             nombres: Prueba
 *             apellidos: Bibliotecario
 *             correo: prueba.bibliotecario@test.com
 *             telefono: '3000000102'
 *             contrasena: biblioteca2026
 *             tipo_usuario: Bibliotecario
 *           schema:
 *             type: object
 *             required: [documento, nombres, apellidos, correo, telefono, contrasena, tipo_usuario]
 *             properties:
 *               documento: { type: string, example: '2000000102' }
 *               nombres: { type: string, example: Prueba }
 *               apellidos: { type: string, example: Bibliotecario }
 *               correo: { type: string, format: email, example: prueba.bibliotecario@test.com }
 *               telefono: { type: string, example: '3000000102' }
 *               contrasena: { type: string, format: password, example: biblioteca2026 }
 *               tipo_usuario: { type: string, enum: [Bibliotecario, Auditor], example: Bibliotecario }
 *     responses:
 *       201: { description: Cuenta creada }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.post('/personal', requiere('administrador'), async (req, res) => {
  const { documento, nombres, apellidos, correo, telefono, contrasena, tipo_usuario } = req.body ?? {};
  // Validar formato de entrada ANTES de ejecutar bcrypt.hash o consultar la base.
  if (responderSiInvalido(res, {
    documento: validarDocumento(documento),
    nombres: validarTexto(nombres, 80),
    apellidos: validarTexto(apellidos, 80),
    correo: validarCorreo(correo),
    telefono: validarTelefono(telefono),
    contrasena: validarContrasena(contrasena),
    tipo_usuario: validarTipoPersonal(tipo_usuario),
  })) {
    return;
  }
  const hash = await bcrypt.hash(contrasena, 10);
  await req.db.query(
    'CALL crear_personal($1, $2, $3, $4, $5, $6, $7)',
    [
      limpiarCadena(documento),
      limpiarCadena(nombres),
      limpiarCadena(apellidos),
      limpiarCadena(correo),
      limpiarCadena(telefono),
      hash,
      limpiarCadena(tipo_usuario),
    ]);
  res.status(201).json({ mensaje: 'Cuenta de personal creada' });
});

/**
 * @openapi
 * /personal/{documento}:
 *   put:
 *     tags: [Personal]
 *     summary: Actualizar los datos de contacto de una cuenta de personal
 *     description: Solo administrador. Los campos ausentes conservan su valor actual.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             nombres: Beatriz
 *             apellidos: Bibliotecaria
 *             correo: bibliotecario@test.com
 *             telefono: '3008888888'
 *           schema:
 *             type: object
 *             properties:
 *               nombres: { type: string, example: Beatriz }
 *               apellidos: { type: string, example: Bibliotecaria }
 *               correo: { type: string, format: email, example: bibliotecario@test.com }
 *               telefono: { type: string, example: '3008888888' }
 *     responses:
 *       200: { description: Cuenta actualizada }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.put('/personal/:documento', requiere('administrador'), async (req, res) => {
  const { nombres, apellidos, correo, telefono } = req.body ?? {};
  const errores = {
    documento: validarDocumento(req.params.documento),
  };
  if (nombres !== undefined) errores.nombres = validarTexto(nombres, 80);
  if (apellidos !== undefined) errores.apellidos = validarTexto(apellidos, 80);
  if (correo !== undefined) errores.correo = validarCorreo(correo);
  if (telefono !== undefined) errores.telefono = validarTelefono(telefono);
  if (responderSiInvalido(res, errores)) {
    return;
  }
  await req.db.query(
    'CALL editar_personal($1, $2, $3, $4, $5)',
    [
      limpiarCadena(req.params.documento),
      nombres !== undefined ? limpiarCadena(nombres) : null,
      apellidos !== undefined ? limpiarCadena(apellidos) : null,
      correo !== undefined ? limpiarCadena(correo) : null,
      telefono !== undefined ? limpiarCadena(telefono) : null,
    ]);
  res.json({ mensaje: 'Datos de la cuenta actualizados' });
});

/**
 * @openapi
 * /personal/{documento}:
 *   delete:
 *     tags: [Personal]
 *     summary: Inactivar una cuenta de personal
 *     description: Solo administrador. Inactiva la cuenta sin borrar sus datos.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       204: { description: Cuenta inactivada }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.delete('/personal/:documento', requiere('administrador'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  await req.db.query('CALL desactivar_personal($1)', [limpiarCadena(req.params.documento)]);
  res.status(204).end();
});

/**
 * @openapi
 * /personal/{documento}/activar:
 *   patch:
 *     tags: [Personal]
 *     summary: Reactivar una cuenta de personal inactiva
 *     description: Solo administrador.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       204: { description: Cuenta reactivada }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.patch('/personal/:documento/activar', requiere('administrador'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  await req.db.query('CALL activar_personal($1)', [limpiarCadena(req.params.documento)]);
  res.status(204).end();
});
