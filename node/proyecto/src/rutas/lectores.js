// Recurso /lectores: gestión de lectores por el bibliotecario.
// Los datos del cliente van siempre como parámetros ($1, $2, ...), nunca
// pegados dentro del texto del SQL. La contraseña se convierte a hash bcrypt
// antes de llegar a la base y nunca se guarda ni se registra en texto plano.
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasLectores = Router();

/**
 * @openapi
 * /lectores/{documento}:
 *   get:
 *     tags: [Lectores]
 *     summary: Consultar un lector por documento
 *     description: Solo bibliotecario.
 *     parameters:
 *       - in: path
 *         name: documento
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       200:
 *         description: Datos del lector
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 documento: { type: string }
 *                 nombres: { type: string }
 *                 apellidos: { type: string }
 *                 correo: { type: string, format: email }
 *                 telefono: { type: string }
 *                 activo: { type: boolean }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       404: { $ref: '#/components/responses/NoEncontrado' }
 */
rutasLectores.get('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
  const { rows } = await req.db.query(
    'CALL obtener_lector($1, NULL, NULL, NULL, NULL, NULL, NULL)',
    [req.params.documento]);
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
 *           schema:
 *             type: object
 *             required: [documento, nombres, apellidos, correo, contrasena]
 *             properties:
 *               documento: { type: string, example: '1001234567' }
 *               nombres: { type: string, example: Juan }
 *               apellidos: { type: string, example: Pérez }
 *               correo: { type: string, format: email, example: juan@test.com }
 *               telefono: { type: string, example: '3001234567' }
 *               contrasena: { type: string }
 *     responses:
 *       201: { description: Lector creado }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.post('/lectores', requiere('bibliotecario'), async (req, res) => {
  const { documento, nombres, apellidos, correo, telefono, contrasena } = req.body ?? {};
  if (!documento || !nombres || !apellidos || !correo || typeof contrasena !== 'string' || !contrasena) {
    return res.status(400).json({
      error: 'Se requieren documento, nombres, apellidos, correo y contrasena' });
  }
  const hash = await bcrypt.hash(contrasena, 10);
  await req.db.query(
    'CALL crear_lector($1, $2, $3, $4, $5, $6)',
    [documento, nombres, apellidos, correo, telefono ?? null, hash]);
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
 *       - in: path
 *         name: documento
 *         required: true
 *         schema: { type: string }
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
 *       204: { description: Lector actualizado }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.put('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
  const { nombres, apellidos, correo, telefono } = req.body ?? {};
  await req.db.query(
    'CALL editar_lector($1, $2, $3, $4, $5)',
    [req.params.documento, nombres ?? null, apellidos ?? null, correo ?? null, telefono ?? null]);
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
 *       - in: path
 *         name: documento
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       204: { description: Lector inactivado }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.delete('/lectores/:documento', requiere('bibliotecario'), async (req, res) => {
  await req.db.query('CALL desactivar_lector($1)', [req.params.documento]);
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
 *       - in: path
 *         name: documento
 *         required: true
 *         schema: { type: string }
 *     responses:
 *       204: { description: Lector activado }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 *       422: { $ref: '#/components/responses/ReglaNegocio' }
 */
rutasLectores.patch('/lectores/:documento/activar', requiere('bibliotecario'), async (req, res) => {
  await req.db.query('CALL activar_lector($1)', [req.params.documento]);
  res.status(204).end();
});