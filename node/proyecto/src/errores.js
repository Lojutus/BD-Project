// Traducción de los errores de PostgreSQL a códigos HTTP.
//
// Las validaciones de formato viven en la frontera de la API (validaciones.js).
// Aquí se traducen las excepciones controladas de los procedimientos
// (P0001, P0002 y 23505 sin constraint crudo) y cualquier error de tabla
// subyacente, SIN exponer nunca err.detail ni información interna de la base.
const porCodigo = {
  '23505': [409, 'Ya existe un registro con ese valor'],                          // unique_violation
  '23503': [409, 'El registro se relaciona con otro que no existe o que lo usa'], // foreign_key_violation
  '23514': [400, 'Un valor no cumple una regla de la tabla'],                     // check_violation
  '23502': [400, 'Falta un dato obligatorio'],                                    // not_null_violation
  '22P02': [400, 'Un valor no tiene el formato esperado'],                        // invalid_text_representation
  '22001': [400, 'Un texto es más largo de lo permitido'],                        // string_data_right_truncation
  '22007': [400, 'Una fecha no tiene el formato esperado'],                       // invalid_datetime_format
  '42501': [403, 'El rol de la base de datos no tiene permiso'],                  // insufficient_privilege
};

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

  // RAISE EXCEPTION controlado de conflicto/duplicado desde procedimiento (23505 sin constraint de tabla)
  if (err.code === '23505' && !err.constraint) {
    return res.status(409).json({ error: err.message });
  }

  const conocido = porCodigo[err.code];
  if (conocido) {
    const [estado, mensaje] = conocido;
    // Registrar detalles técnicos únicamente en los logs del servidor, nunca en la respuesta HTTP.
    console.warn('Error SQL controlado:', {
      code: err.code,
      constraint: err.constraint,
      detail: err.detail,
      ruta: `${req.method} ${req.originalUrl}`,
    });
    return res.status(estado).json({ error: mensaje });
  }

  // Cualquier otra cosa es un error interno: se registra en el servidor sin exponer detalles.
  console.error(err);
  res.status(500).json({ error: 'Error interno del servidor' });
}
