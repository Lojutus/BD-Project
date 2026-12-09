SET search_path TO biblioteca;
-- ----------------------------------------------------------------------------
-- Función: historial_lector                             Responsable: Miguel
-- Rol que la ejecuta: biblioteca_lector.
-- Regla de negocio: Permite que un lector vea SU historial y estado de
-- préstamos (incluida su mora) sin tener SELECT sobre prestamo. La API pasa
-- el documento del usuario autenticado, nunca un valor enviado por el cliente.
-- Parámetros:
--   p_documento  varchar
-- Retorna: TABLE con una fila por préstamo de ese documento:
--   id_prestamo, isbn, titulo, numero_ejemplar,
--   fecha_inicio, fecha_limite, fecha_devolucion,
--   estado  -- 'Devuelto'  si fecha_devolucion IS NOT NULL
--           -- 'En mora'   si está abierto y fecha_limite < CURRENT_DATE
--           -- 'Activo'    en otro caso
-- Reglas:
--   - Filtrar estrictamente por documento_usuario = p_documento.
--   - Ordenar por fecha_inicio DESC.
--   - Si el documento no existe o no tiene préstamos, retorna 0 filas (sin error).
-- ----------------------------------------------------------------------------
-- funcion historial_lector para ver los lectores que tienen prestamos en mora activos o devueltos ya
CREATE OR REPLACE FUNCTION historial_lectorp3(documento varchar) 
RETURNS TABLE (
    numero_ejemplar smallint, fecha_inicio date, fecha_limite date, fecha_devolucion date, estado text
)
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN QUERY
    SELECT  (documento_usuario,
            numero_ejemplar,
            fecha_inicio,
            fecha_limite,
            fecha_devolucion, 
            CASE 
                when fecha_limite < CURRENT_DATE then 'En mora',
                when fecha_devolucion is not null then 'Devuelto',
                else 'activo'
            ENDestado)
    FROM prestamo
    WHERE documento = documento_usuario;
	-- SELECT id_prestamo, isbn, titulo, numero_ejemplar, fecha_inicio, fecha_limite, fecha_devolucion, estado into f_esperada, f_devolucion from prestamo where p_documento = documentousuario
	-- select p_documento, fecha_inicio, fecha_devolucion from prestamo where p_documento = documentousuario groupby fecha_inicio
    -- IF NOT FOUND THEN  RETURN 'este documento no tiene prestamos: %', documento; 
END; $$;

SELECT historial_lectorp3('1000000006');
-- debugging para ver si sale lo esperado

SET search_path TO biblioteca;
-- ----------------------------------------------------------------------------
-- Función: historial_lector                             Responsable: Miguel
-- Rol que la ejecuta: biblioteca_lector.
-- Regla de negocio: Permite que un lector vea SU historial y estado de
-- préstamos (incluida su mora) sin tener SELECT sobre prestamo. La API pasa
-- el documento del usuario autenticado, nunca un valor enviado por el cliente.
-- Parámetros:
--   p_documento  varchar
-- Retorna: TABLE con una fila por préstamo de ese documento:
--   id_prestamo, isbn, titulo, numero_ejemplar,
--   fecha_inicio, fecha_limite, fecha_devolucion,
--   estado  -- 'Devuelto'  si fecha_devolucion IS NOT NULL
--           -- 'En mora'   si está abierto y fecha_limite < CURRENT_DATE
--           -- 'Activo'    en otro caso
-- Reglas:
--   - Filtrar estrictamente por documento_usuario = p_documento.
--   - Ordenar por fecha_inicio DESC.
--   - Si el documento no existe o no tiene préstamos, retorna 0 filas (sin error).
-- ----------------------------------------------------------------------------
-- funcion historial_lector para ver los lectores que tienen prestamos en mora activos o devueltos ya
CREATE OR REPLACE FUNCTION historial_lectorp4(documento varchar) 
RETURNS TABLE (
    documento_usuario varchar, numero_ejemplar smallint, fecha_inicio date, fecha_limite date, fecha_devolucion date, estado varchar
)
LANGUAGE plpgsql 
STABLE 
AS $$
BEGIN
    RETURN QUERY
    SELECT  p.documento_usuario,
            p.numero_ejemplar,
            p.fecha_inicio,
            p.fecha_limite,
            p.fecha_devolucion,
			case
				when p.fecha_limite < CURRENT_DATE then 'En mora'
                when p.fecha_devolucion is not null then 'Devuelto'
                else 'activo' 
			end::varchar as estado
    FROM prestamo p 
	WHERE p.documento_usuario = documento;
END; $$;