// Recurso /lectores: gestión de lectores por el bibliotecario.
// Los datos del cliente van siempre como parámetros ($1, $2, ...), nunca
// pegados dentro del texto del SQL. La contraseña se convierte a hash bcrypt
// antes de llegar a la base y nunca se guarda ni se registra en texto plano.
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
} from '../validaciones.js';

export const rutasLectores = Router();

/**
 * @openapi
 * components:
 *   schemas:
 *     Lector:
 *       type: object
 *       properties:
 *         documento: { type: string, example: '1000000001' }
 *         nombres: { type: string, example: Juan }
 *         apellidos: { type: string, example: Perez }
 *         correo: { type: string, format: email, example: juan@test.com }
 *         telefono: { type: string, example: '3001111111' }
 *         activo: { type: boolean, example: true }
 */

/**
 * @openapi
 * /lectores:
 *   get:
 *     tags: [Lectores]
 *     summary: Listar todos los lectores
 *     description: Solo bibliotecario. Incluye lectores activos e inactivos; no expone contraseñas.
 *     responses:
 *       200:
 *         description: Lista de lectores
 *         content:
 *           application/json:
 *             example:
 *               - documento: '1000000001'
 *                 nombres: Juan
 *                 apellidos: Perez
 *                 correo: juan@test.com
 *                 telefono: '3001111111'
 *                 activo: true
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/Lector' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasLectores.get('/lectores', requiere('bibliotecario'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM listar_lectores()');
  res.json(rows);
});

/**
 * @openapi
 * /lectores/{documento}:
 *   get:
 *     tags: [Lectores]
 *     summary: Consultar un lector por documento
 *     description: Solo bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       200:
 *         description: Datos del lector
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Lector' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasLectores.get('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  const { rows } = await req.db.query(
    'CALL obtener_lector($1, NULL, NULL, NULL, NULL, NULL, NULL)',
    [limpiarCadena(req.params.documento)]);
  res.json(rows[0]);
});

/**
 * @openapi
 * /lectores:
 *   post:
 *     tags: [Lectores]
 *     summary: Crear un lector
 *     description: >
 *       Llama al procedimiento crear_lector. La contraseña se convierte a hash
 *       bcrypt antes de llegar a la base. Perfil bibliotecario.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             documento: '1000000011'
 *             nombres: Laura
 *             apellidos: Prueba
 *             correo: laura.prueba@test.com
 *             telefono: '3000000011'
 *             contrasena: biblioteca2026
 *           schema:
 *             type: object
 *             required: [documento, nombres, apellidos, correo, contrasena]
 *             properties:
 *               documento: { type: string, example: '1000000011' }
 *               nombres: { type: string, example: Laura }
 *               apellidos: { type: string, example: Prueba }
 *               correo: { type: string, format: email, example: laura.prueba@test.com }
 *               telefono: { type: string, example: '3000000011' }
 *               contrasena: { type: string, format: password, example: biblioteca2026 }
 *     responses:
 *       201: { description: Lector creado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.post('/lectores', requiere('bibliotecario'), async (req, res) => {
  const { documento, nombres, apellidos, correo, telefono, contrasena } = req.body ?? {};
  // Validar formato de entrada ANTES de ejecutar bcrypt.hash o consultar la base.
  if (responderSiInvalido(res, {
    documento: validarDocumento(documento),
    nombres: validarTexto(nombres, 80),
    apellidos: validarTexto(apellidos, 80),
    correo: validarCorreo(correo),
    telefono: validarTelefono(telefono),
    contrasena: validarContrasena(contrasena),
  })) {
    return;
  }
  const hash = await bcrypt.hash(contrasena, 10);
  await req.db.query(
    'CALL crear_lector($1, $2, $3, $4, $5, $6)',
    [
      limpiarCadena(documento),
      limpiarCadena(nombres),
      limpiarCadena(apellidos),
      limpiarCadena(correo),
      limpiarCadena(telefono),
      hash,
    ]);
  res.status(201).end();
});

/**
 * @openapi
 * /lectores/{documento}:
 *   put:
 *     tags: [Lectores]
 *     summary: Editar los datos de contacto de un lector
 *     description: >
 *       Llama al procedimiento editar_lector. Los campos que no se envíen
 *       conservan su valor actual. No cambia la contraseña. Perfil bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             nombres: Juan
 *             apellidos: Perez
 *             correo: juan@test.com
 *             telefono: '3001111111'
 *           schema:
 *             type: object
 *             properties:
 *               nombres: { type: string, example: Juan }
 *               apellidos: { type: string, example: Perez }
 *               correo: { type: string, format: email, example: juan@test.com }
 *               telefono: { type: string, example: '3001111111' }
 *     responses:
 *       204: { description: Lector actualizado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.put('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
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
    'CALL editar_lector($1, $2, $3, $4, $5)',
    [
      limpiarCadena(req.params.documento),
      nombres !== undefined ? limpiarCadena(nombres) : null,
      apellidos !== undefined ? limpiarCadena(apellidos) : null,
      correo !== undefined ? limpiarCadena(correo) : null,
      telefono !== undefined ? limpiarCadena(telefono) : null,
    ]);
  res.status(204).end();
});

/**
 * @openapi
 * /lectores/{documento}:
 *   delete:
 *     tags: [Lectores]
 *     summary: Inactivar un lector
 *     description: >
 *       Llama al procedimiento desactivar_lector. No borra la cuenta ni el
 *       historial, y falla si el lector tiene préstamos abiertos. Perfil bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       204: { description: Lector inactivado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.delete('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  await req.db.query('CALL desactivar_lector($1)', [limpiarCadena(req.params.documento)]);
  res.status(204).end();
});

/**
 * @openapi
 * /lectores/{documento}/activar:
 *   patch:
 *     tags: [Lectores]
 *     summary: Activar un lector
 *     description: Llama al procedimiento activar_lector. Perfil bibliotecario.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       204: { description: Lector activado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.patch('/lectores/:documento/activar', requiere('bibliotecario'), async (req, res) => {
  if (responderSiInvalido(res, { documento: validarDocumento(req.params.documento) })) {
    return;
  }
  await req.db.query('CALL activar_lector($1)', [limpiarCadena(req.params.documento)]);
  res.status(204).end();
});