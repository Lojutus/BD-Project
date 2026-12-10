// Recurso /reportes: consultas para el perfil auditor sobre las vistas del
// esquema, más el refresco de las dos vistas materializadas.
//
// La API no consulta tablas base: el rol biblioteca_auditor solo tiene SELECT
// sobre las cuatro vistas y EXECUTE sobre refrescar_reporte().
import { Router } from 'express';
import { requiere } from '../auth.js';

export const rutasReportes = Router();

/**
 * @openapi
 * /reportes/top-prestados:
 *   get:
 *     tags: [Reportes]
 *     summary: Libros más prestados
 *     description: Solo auditor. Lee la vista materializada top_prestados.
 *     responses:
 *       200:
 *         description: Hasta 20 libros con su número de préstamos
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/TopPrestado' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasReportes.get('/reportes/top-prestados', requiere('auditor'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM top_prestados');
  res.json(rows);
});

/**
 * @openapi
 * /reportes/top-lectores:
 *   get:
 *     tags: [Reportes]
 *     summary: Lectores con más libros leídos
 *     description: Solo auditor. Lee la vista materializada top_lectores.
 *     responses:
 *       200:
 *         description: Lector o lectores con el máximo de libros devueltos
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/TopLector' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasReportes.get('/reportes/top-lectores', requiere('auditor'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM top_lectores');
  res.json(rows);
});

/**
 * @openapi
 * /reportes/morosos:
 *   get:
 *     tags: [Reportes]
 *     summary: Cuentas con préstamos vencidos
 *     description: Solo auditor. Vista morosos, que se calcula al consultarla.
 *     responses:
 *       200:
 *         description: Una fila por cuenta en mora
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/Moroso' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasReportes.get('/reportes/morosos', requiere('auditor'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM morosos');
  res.json(rows);
});

/**
 * @openapi
 * /reportes/notificacion-mora:
 *   get:
 *     tags: [Reportes]
 *     summary: Préstamos en mora con sus días de atraso
 *     description: Solo auditor. Vista notificacion_mora, que se calcula al consultarla.
 *     responses:
 *       200:
 *         description: Una fila por préstamo vencido y sin devolver
 *         content:
 *           application/json:
 *             schema:
 *               type: array
 *               items: { $ref: '#/components/schemas/NotificacionMora' }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasReportes.get('/reportes/notificacion-mora', requiere('auditor'), async (req, res) => {
  const { rows } = await req.db.query('SELECT * FROM notificacion_mora');
  res.json(rows);
});

/**
 * @openapi
 * /reportes/refrescar:
 *   post:
 *     tags: [Reportes]
 *     summary: Actualizar las vistas materializadas
 *     description: >
 *       Solo auditor. Llama a refrescar_reporte(); top_prestados y
 *       top_lectores no cambian hasta que se ejecuta.
 *     responses:
 *       204: { description: Reportes actualizados }
 *       401: { $ref: '#/components/responses/NoAutenticado' }
 *       403: { $ref: '#/components/responses/Prohibido' }
 */
rutasReportes.post('/reportes/refrescar', requiere('auditor'), async (req, res) => {
  await req.db.query('SELECT refrescar_reporte()');
  res.status(204).end();
});