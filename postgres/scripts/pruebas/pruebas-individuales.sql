SET search_path TO Biblioteca;

SELECT * FROM (
  SELECT 1 AS orden, 'libros con disponibilidad mal calculada' AS verificacion,
         (SELECT count(*) FROM libro l
          WHERE l.ejemplares_disponibles <> (
                SELECT count(*) FROM ejemplar e
                WHERE e.isbn_libro = l.isbn AND e.activo
                  AND NOT EXISTS (SELECT 1 FROM prestamo p
                                  WHERE p.isbn_libro = e.isbn_libro
                                    AND p.numero_ejemplar = e.numero_ejemplar
                                    AND p.fecha_devolucion IS NULL)))::text AS resultado,
         '0' AS esperado
  UNION ALL
  SELECT 2, 'cuentas sin usuario',
         (SELECT count(*) FROM cuenta c
          WHERE NOT EXISTS (SELECT 1 FROM usuario u WHERE u.documento_usuario = c.documento))::text,
         '0'
  UNION ALL
  SELECT 3, 'contraseñas que no son bcrypt',
         (SELECT count(*) FROM usuario
          WHERE contrasena !~ '^[$]2[aby][$][0-9]{2}[$].{53}$')::text,
         '0'
  UNION ALL
  SELECT 4, 'teléfonos que incumplen 7-10 dígitos',
         (SELECT count(*) FROM cuenta
          WHERE telefono IS NOT NULL AND telefono !~ '^[0-9]{7,10}$')::text,
         '0'
  UNION ALL
  SELECT 5, 'libros / ejemplares / cuentas / usuarios',
         (SELECT count(*) FROM libro) || ' / ' || (SELECT count(*) FROM ejemplar) || ' / ' ||
         (SELECT count(*) FROM cuenta) || ' / ' || (SELECT count(*) FROM usuario),
         'informativo'
  UNION ALL
  SELECT 6, 'rechazos registrados por archivo',
         COALESCE((SELECT string_agg(archivo || '=' || n, ', ')
                   FROM (SELECT archivo, count(*) AS n FROM rechazo_carga GROUP BY archivo) t),
                  'ninguno'),
         'informativo'
) r ORDER BY orden;

\d cuenta
\d usuario