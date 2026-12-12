// Traducción de los errores de PostgreSQL a códigos HTTP.
//
// Las validaciones de formato viven en la frontera de la API (validaciones.js).
// Aquí se traducen las excepciones controladas de los procedimientos
// (P0001, P0002 y 23505 sin constraint crudo) y únicamente los errores de
// motor que aún pueden ocurrir en tiempo de ejecución (concurrencia en índices
// únicos y denegación de privilegios del rol), SIN exponer err.detail.
export function manejarError(err, req, res, _next) {
  // Error de JSON mal formado en el cuerpo de la petición
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: 'El cuerpo no es un JSON válido' });
  }

  // RAISE EXCEPTION controlado de negocio (P0001 -> 422)
  if (err.code === 'P0001') {
    return res.status(422).json({ error: err.message });
  }

  // RAISE EXCEPTION controlado de recurso no encontrado (P0002 -> 404)
  if (err.code === 'P0002') {
    return res.status(404).json({ error: err.message });
  }

  // Conflicto/duplicado (23505 -> 409):
  // - Sin err.constraint: viene de un RAISE EXCEPTION controlado del procedimiento.
  // - Con err.constraint: condición de carrera contra un índice UNIQUE / PRIMARY KEY.
  if (err.code === '23505') {
    if (!err.constraint) {
      return res.status(409).json({ error: err.message });
    }
    console.warn('Conflicto de unicidad en BD:', {
      code: err.code,
      constraint: err.constraint,
      detail: err.detail,
      ruta: `${req.method} ${req.originalUrl}`,
    });
    return res.status(409).json({ error: 'Ya existe un registro con ese valor' });
  }

  // Privilegio insuficiente del rol de PostgreSQL (42501 -> 403)
  if (err.code === '42501') {
    console.warn('Permiso denegado por rol de BD:', {
      code: err.code,
      ruta: `${req.method} ${req.originalUrl}`,
    });
    return res.status(403).json({ error: 'El rol de la base de datos no tiene permiso' });
  }

  // Cualquier otra cosa es un error interno: se registra en el servidor sin exponer detalles.
  console.error(err);
  res.status(500).json({ error: 'Error interno del servidor' });
}
