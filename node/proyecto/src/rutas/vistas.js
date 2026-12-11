import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasVistas = Router();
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

rutasVistas.get('/login', (req, res) => {
  res.sendFile('login.html', { root: 'resources/views' });
});
for (const perfil of ['lector', 'bibliotecario', 'administrador', 'auditor']) {
  rutasVistas.get(`/${perfil}`, (req, res) => {
    res.sendFile(`${perfil}.html`, { root: 'resources/views' });
  });
}