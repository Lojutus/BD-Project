
// Recurso /personal: administración de cuentas de bibliotecario y auditor.
//
// La API solo hashea la contraseña y llama a los procedimientos de la sección
// 4; el rol biblioteca_administrador no puede leer ni escribir tablas. No hay
// GET: no existe una rutina de lectura de personal (ver README).
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasPersonal = Router();

/**
 * @openapi
 * /personal:
 *   post:
 *     tags: [Personal]
 *     summary: Crear una cuenta de bibliotecario o auditor
 *     description: >
 *       Solo administrador. La contraseña se hashea con bcrypt en la API y
 *       llega a PostgreSQL ya hasheada. El tipo solo puede ser Bibliotecario
 *       o Auditor.
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [documento, nombres, apellidos, correo, telefono, contrasena, tipo_usuario]
 *             properties:
 *               documento: { type: string, example: '2000000102' }
 *               nombres: { type: string, example: 'Prueba' }
 *               apellidos: { type: string, example: 'Bibliotecario' }
 *               correo: { type: string, format: email, example: 'prueba.bibliotecario@test.com' }
 *               telefono: { type: string, example: '3000000102' }
 *               contrasena: { type: string, format: password }
 *               tipo_usuario: { type: string, enum: [Bibliotecario, Auditor] }
 *     responses:
 *       201:
 *         description: Cuenta creada
 *         content:
 *           application/json:
 *             schema: { $ref: '#/components/schemas/Error' }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       409: { $ref: '#/components/responses/Conflicto' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.post('/personal', requiere('administrador'), async (req, res) => {
  const { documento, nombres, apellidos, correo, telefono, contrasena, tipo_usuario } = req.body ?? {};
  if (typeof contrasena !== 'string' || contrasena === '') {
    return res.status(400).json({ error: 'Se requiere la contraseña inicial del personal' });
  }
  const hash = await bcrypt.hash(contrasena, 10);
  await req.db.query(
    'CALL crear_personal($1, $2, $3, $4, $5, $6, $7)',
    [documento, nombres, apellidos, correo, telefono, hash, tipo_usuario]);
  res.status(201).json({ mensaje: 'Cuenta de personal creada' });
});

/**
 * @openapi
 * /personal/{documento}:
 *   put:
 *     tags: [Personal]
 *     summary: Actualizar los datos de contacto de una cuenta de personal
 *     description: >
 *       Solo administrador. Un campo ausente conserva su valor actual.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               nombres: { type: string }
 *               apellidos: { type: string }
 *               correo: { type: string, format: email }
 *               telefono: { type: string }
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
  await req.db.query(
    'CALL editar_personal($1, $2, $3, $4, $5)',
    [req.params.documento, nombres ?? null, apellidos ?? null, correo ?? null, telefono ?? null]);
  res.json({ mensaje: 'Datos de la cuenta actualizados' });
});

/**
 * @openapi
 * /personal/{documento}:
 *   delete:
 *     tags: [Personal]
 *     summary: Inactivar una cuenta de personal
 *     description: >
 *       Solo administrador. No borra la fila: deja usuario.activo = false y
 *       la cuenta ya no puede iniciar sesión.
 *     parameters:
 *       - $ref: '#/components/parameters/Documento'
 *     responses:
 *       204: { description: Cuenta inactivada }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.delete('/personal/:documento', requiere('administrador'), async (req, res) => {
  await req.db.query('CALL desactivar_personal($1)', [req.params.documento]);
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
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasPersonal.patch('/personal/:documento/activar', requiere('administrador'), async (req, res) => {
  await req.db.query('CALL activar_personal($1)', [req.params.documento]);
  res.status(204).end();
});

