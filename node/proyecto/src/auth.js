// Login y control de acceso por perfil.
//
// Sesión simple (el proyecto no exige JWT ni OAuth): al iniciar sesión se
// entrega un token al azar, que se guarda en memoria junto con el perfil.
// El cliente lo manda en cada petición: "Authorization: Bearer <token>".
// Si el servidor se reinicia, las sesiones se pierden y hay que volver a
// entrar; para un proyecto de curso es suficiente.
import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { pools } from './db.js';
import {
  limpiarCadena,
  responderSiInvalido,
  validarContrasena,
  validarCorreo,
} from './validaciones.js';

const sesiones = new Map();   // token → { correo, documento, perfil }

export const rutasAuth = Router();

/**
 * @openapi
 * /login:
 *   post:
 *     tags: [Sesión]
 *     summary: Iniciar sesión
 *     description: Verifica correo y contraseña contra la cuenta de biblioteca y devuelve un token.
 *     security: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           example:
 *             correo: juan@test.com
 *             contrasena: biblioteca2026
 *           schema:
 *             type: object
 *             required: [correo, contrasena]
 *             properties:
 *               correo: { type: string, format: email, example: juan@test.com }
 *               contrasena: { type: string, format: password, example: biblioteca2026 }
 *     responses:
 *       200:
 *         description: Sesión iniciada
 *         content:
 *           application/json:
 *             schema:
 *               type: object
 *               properties:
 *                 token: { type: string }
 *                 perfil: { type: string, enum: [lector, bibliotecario, administrador, auditor] }
 *       400: { $ref: '#/components/responses/Invalido' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 */
rutasAuth.post('/login', async (req, res) => {
  const { correo, contrasena } = req.body ?? {};
  if (responderSiInvalido(res, {
    correo: validarCorreo(correo),
    contrasena: validarContrasena(contrasena),
  })) {
    return;
  }
  const correoLimpio = limpiarCadena(correo);
  const { rows } = await pools.autenticador.query(
    'SELECT documento_usuario, contrasena, tipo_usuario, activo FROM usuario_login($1)', [correoLimpio]);

  const perfiles = {
    Lector: 'lector',
    Bibliotecario: 'bibliotecario',
    Administrador: 'administrador',
    Auditor: 'auditor',
  };
  const cuenta = rows[0];
  if (!cuenta || !cuenta.activo ||
    !perfiles[cuenta.tipo_usuario] ||
    !(await bcrypt.compare(contrasena, cuenta.contrasena))) {
    return res.status(401).json({ error: 'Correo o contraseña incorrectos' });
  }

  const token = randomUUID();
  const perfil = perfiles[cuenta.tipo_usuario];
  sesiones.set(token, { correo: correoLimpio, documento: cuenta.documento_usuario, perfil });
  res.json({ token, perfil });
});

/**
 * @openapi
 * /logout:
 *   post:
 *     tags: [Sesión]
 *     summary: Cerrar sesión
 *     responses:
 *       204: { description: Sesión cerrada }
 */
rutasAuth.post('/logout', (req, res) => {
  sesiones.delete(tokenDe(req));
  res.status(204).end();
});

function tokenDe(req) {
  const [tipo, token] = (req.get('Authorization') ?? '').split(' ');
  return tipo === 'Bearer' ? token : undefined;
}

// Middleware: deja pasar solo a los perfiles indicados, y deja en req.db el
// pool del perfil. Así cada consulta de la ruta corre con el rol de
// PostgreSQL de quien está conectado, y si la ruta se equivoca, la base dice
// "permission denied" (403) en vez de obedecer.
export function requiere(...perfiles) {
  return (req, res, next) => {
    const sesion = sesiones.get(tokenDe(req));
    if (!sesion) {
      return res.status(401).json({ error: 'Debe iniciar sesión' });
    }
    if (!perfiles.includes(sesion.perfil)) {
      return res.status(403).json({ error: `El perfil ${sesion.perfil} no puede hacer esta operación` });
    }
    req.sesion = sesion;
    req.db = pools[sesion.perfil];
    next();
  };
}
