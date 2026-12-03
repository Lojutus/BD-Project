-- ============================================================================
-- PROGRAMACIÓN EN BASE DE DATOS - SISTEMA DE BIBLIOTECA (HITO 4)
-- ============================================================================
--
-- GUÍA DE ESTILO Y CONVENCIONES OBLIGATORIAS PARA TODO EL EQUIPO:
--   1. Esquema: mantener SET search_path TO Biblioteca al inicio del archivo y
--      SET search_path = Biblioteca en el encabezado de cada función/procedimiento.
--   2. Idempotencia: usar siempre CREATE OR REPLACE FUNCTION / PROCEDURE y
--      DROP TRIGGER IF EXISTS <trigger> ON <tabla>; antes de cada CREATE TRIGGER,
--      para poder re-ejecutar este archivo varias veces sin errores.
--   3. Nombres: todo en snake_case.
--      - Parámetros de entrada: prefijo p_ (ej. p_documento, p_isbn, p_id_prestamo).
--      - Variables locales en PL/pgSQL: prefijo v_ (ej. v_ejemplar, v_id_prestamo).
--   4. Lenguaje:
--      - Funciones de solo consulta: LANGUAGE sql STABLE.
--      - Procedimientos y funciones de trigger: LANGUAGE plpgsql.
--   5. Mensajes:
--      - Errores de regla de negocio: RAISE EXCEPTION 'Mensaje claro con el valor %', p_param;
--      - Confirmaciones útiles en procedimientos: RAISE NOTICE 'Mensaje con datos clave';
--   6. Reglas activas en este proyecto:
--      - SÍ: solo cuentas sin mora pueden pedir préstamos nuevos.
--      - SÍ: préstamo y devolución encapsulados en procedimientos.
--      - SÍ: validación en BEFORE INSERT y sincronización de libro.ejemplares_disponibles
--            en AFTER sobre prestamo y ejemplar.
--      - NO: no existe límite de máximo 3 préstamos abiertos.
--   7. Nota de esquema: prestamo.documento_usuario referencia a cuenta(documento).
--      Validar existencia de lectores contra la tabla cuenta.
--   8. Respetar exactamente los nombres y firmas definidos abajo (la batería
--      pruebas-programacion.sql depende de ellos).
--
-- CONVENCIONES NUEVAS (HITO 5: ROLES Y PERMISOS):
--   9. SECURITY DEFINER: toda rutina que sea la "única puerta" a una tabla
--      lleva SECURITY DEFINER (corre con los permisos del dueño, curso) y
--      SET search_path = Biblioteca, pg_temp (incluir pg_temp al final para
--      que nadie pueda suplantar tablas con objetos temporales).
--      Aplica a TODAS las rutinas de las secciones 4, 5 y 6, y además se debe
--      agregar a registrar_prestamo, registrar_devolucion y
--      actualizar_disponibles (el trigger corre con los permisos de quien lo
--      dispara; sin esto el INSERT de un ejemplar por el bibliotecario falla
--      al actualizar libro.ejemplares_disponibles).
--  10. Sin DELETE: las bajas se hacen con usuario.activo = false. Ningún
--      procedimiento borra filas.
--  11. Contraseñas: los procedimientos reciben p_contrasena YA hasheada con
--      bcrypt por la API. La base nunca recibe ni guarda texto plano.
--  12. Sin validación de tipo de usuario: las rutinas NO validan tipo_usuario
--      ni distinguen quién las llama. Los permisos se otorgan después, en
--      roles.sql, que se ejecuta una vez corridos programacion.sql y
--      biblioteca.sql (EXECUTE solo para el rol que corresponde).
--      Única excepción: crear_lector inserta tipo_usuario = 'Lector' como
--      valor fijo (la columna es NOT NULL), no como validación.
--  13. Validar existencia antes de actuar y usar IF NOT FOUND tras UPDATE,
--      igual que registrar_devolucion.
--  14. Los GRANT/REVOKE NO van en este archivo: van en roles.sql, que se
--      ejecuta después de programacion.sql y biblioteca.sql.
--  16. Responsables (ver la etiqueta "Responsable:" de cada rutina):
--      Jose (secciones 4 y 5), Miguel (sección 6), Carlos (sección 7 y las
--      vistas en biblioteca.sql).
-- ============================================================================

SET search_path TO Biblioteca;

-- ============================================================================
-- SECCIÓN 1: FUNCIONES DE APOYO 
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Regla de negocio: Determina si una cuenta tiene mora activa. Una cuenta está
-- en mora cuando tiene al menos un préstamo abierto (fecha_devolucion IS NULL)
-- cuya fecha_limite ya pasó estrictamente (fecha_limite < CURRENT_DATE).
-- Si la fecha_limite es HOY, todavía NO está en mora.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION en_mora(p_documento varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM prestamo
        WHERE documento_usuario = p_documento
          AND fecha_devolucion IS NULL
          AND fecha_limite < CURRENT_DATE
    );
$$;

-- ----------------------------------------------------------------------------
-- Regla de negocio: Cuenta cuántos préstamos abiertos (sin devolver) tiene
-- actualmente una cuenta. Sirve como apoyo de consulta y diagnóstico.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION prestamos_abiertos(p_documento varchar)
RETURNS bigint
LANGUAGE sql
STABLE
SET search_path = Biblioteca
AS $$
    SELECT COUNT(*)
    FROM prestamo
    WHERE documento_usuario = p_documento
      AND fecha_devolucion IS NULL;
$$;

-- ----------------------------------------------------------------------------
-- Regla de negocio: Selecciona un ejemplar libre de un libro (ISBN) para poder
-- prestarlo. Retorna el menor numero_ejemplar que no tenga un préstamo abierto
-- en prestamo, o NULL si el libro no existe o todos sus ejemplares están
-- prestados.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ejemplar_disponible(p_isbn varchar)
RETURNS smallint
LANGUAGE sql
STABLE
SET search_path = Biblioteca
AS $$
    SELECT e.numero_ejemplar
    FROM ejemplar e
    WHERE e.isbn_libro = p_isbn
      AND NOT EXISTS (
          SELECT 1
          FROM prestamo p
          WHERE p.isbn_libro = e.isbn_libro
            AND p.numero_ejemplar = e.numero_ejemplar
            AND p.fecha_devolucion IS NULL
      )
    ORDER BY e.numero_ejemplar
    LIMIT 1;
$$;

-- ============================================================================
-- SECCIÓN 2: PROCEDIMIENTOS 
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Regla de negocio: Registra un préstamo nuevo asignando automáticamente un
-- ejemplar disponible del libro solicitado, con plazo de 14 días desde hoy.
-- Validaciones obligatorias (en orden, con RAISE EXCEPTION claro):
--   1. La cuenta p_documento debe existir en la tabla cuenta.
--   2. El libro p_isbn debe existir en la tabla libro.
--   3. La cuenta no debe estar en mora (usar en_mora(p_documento)).
--   4. Debe existir un ejemplar libre (usar ejemplar_disponible(p_isbn)).
-- Si pasa todo, inserta en prestamo (fecha_inicio = CURRENT_DATE,
-- fecha_limite = CURRENT_DATE + 14) recuperando el id_prestamo generado y
-- muestra un RAISE NOTICE con id_prestamo, p_isbn y v_ejemplar.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE registrar_prestamo(
    p_documento varchar,
    p_isbn      varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
DECLARE
    v_ejemplar    smallint;
    v_id_prestamo integer;
BEGIN
    -- 1. La cuenta p_documento debe existir en la tabla cuenta.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. El libro p_isbn debe existir en la tabla libro.
    IF NOT EXISTS (SELECT 1 FROM libro WHERE isbn = p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn;
    END IF;

    -- 3. La cuenta no debe estar en mora.
    IF en_mora(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % está en mora.', p_documento;
    END IF;

    -- 4. Debe existir un ejemplar libre.
    v_ejemplar := ejemplar_disponible(p_isbn);
    IF v_ejemplar IS NULL THEN
        RAISE EXCEPTION 'No hay ejemplares disponibles para el libro con ISBN %.', p_isbn;
    END IF;

    -- 5. Insertar el préstamo y recuperar el id_prestamo generado.
    -- Nota: la fecha límite debería contar solo días hábiles, pero por
    -- simplicidad se usa CURRENT_DATE + 14.
    INSERT INTO prestamo (documento_usuario, isbn_libro, numero_ejemplar, fecha_inicio, fecha_limite)
    VALUES (p_documento, p_isbn, v_ejemplar, CURRENT_DATE, CURRENT_DATE + 14)
    RETURNING id_prestamo INTO v_id_prestamo;

    -- 6. Mostrar un mensaje informativo.
    RAISE NOTICE 'Préstamo registrado: id_prestamo = %, isbn = %, ejemplar = %',
        v_id_prestamo, p_isbn, v_ejemplar;
END;
$$;

-- ----------------------------------------------------------------------------
-- Regla de negocio: Registra la devolución de un préstamo abierto marcando
-- fecha_devolucion = CURRENT_DATE.
-- Validaciones obligatorias:
--   - El préstamo p_id_prestamo debe existir y seguir abierto
--     (fecha_devolucion IS NULL). Si no existe o ya fue devuelto, lanzar
--     RAISE EXCEPTION claro usando IF NOT FOUND.
-- Si actualiza correctamente, mostrar un RAISE NOTICE confirmando la devolución.
-- Nota: no hace falta actualizar libro.ejemplares_disponibles aquí porque de eso
-- se encarga el trigger AFTER.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE registrar_devolucion(
    p_id_prestamo integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
DECLARE
    v_isbn     varchar(13);
    v_ejemplar smallint;
BEGIN
    -- 1. Cerrar el préstamo solo si existe y sigue abierto, recuperando
    --    el libro y el ejemplar devueltos para el mensaje informativo.
    UPDATE prestamo
    SET    fecha_devolucion = CURRENT_DATE
    WHERE  id_prestamo = p_id_prestamo
      AND  fecha_devolucion IS NULL
    RETURNING isbn_libro, numero_ejemplar INTO v_isbn, v_ejemplar;

    -- 2. Si no se actualizó ninguna fila, el préstamo no existe o ya fue devuelto.
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El préstamo % no existe o ya fue devuelto.', p_id_prestamo;
    END IF;

    -- 3. Mostrar un mensaje informativo.
    RAISE NOTICE 'Devolución registrada: id_prestamo = %, isbn = %, ejemplar = %, fecha = %',
        p_id_prestamo, v_isbn, v_ejemplar, CURRENT_DATE;
END;
$$;


-- ============================================================================
-- SECCIÓN 3: TRIGGERS 
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Regla de negocio: Protege la tabla prestamo ante cualquier INSERT (venga del
-- procedimiento o de un INSERT directo):
--   1. Completa valores por defecto si vienen NULL:
--        - NEW.fecha_inicio := COALESCE(NEW.fecha_inicio, CURRENT_DATE);
--        - NEW.fecha_limite := COALESCE(NEW.fecha_limite, NEW.fecha_inicio + 14);
--   2. Si el préstamo que se inserta es abierto (NEW.fecha_devolucion IS NULL),
--      verifica en_mora(NEW.documento_usuario) y lanza RAISE EXCEPTION si la
--      cuenta está en mora.
--      (Si NEW.fecha_devolucion IS NOT NULL, se trata de un registro histórico
--      ya cerrado y debe permitirse).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION validar_prestamo()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = Biblioteca
AS $$
BEGIN
    -- Rellena fechas por defecto y bloquea préstamos abiertos de cuentas en mora.    
    NEW.fecha_inicio := COALESCE(NEW.fecha_inicio, CURRENT_DATE);
    NEW.fecha_limite := COALESCE(NEW.fecha_limite, NEW.fecha_inicio + 14);
    IF NEW.fecha_devolucion IS NULL THEN
        IF en_mora(NEW.documento_usuario) THEN
         RAISE EXCEPTION 'La cuenta con documento % está en mora.', NEW.documento_usuario;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prestamo_validar ON prestamo;
CREATE TRIGGER prestamo_validar
BEFORE INSERT ON prestamo
FOR EACH ROW
EXECUTE FUNCTION validar_prestamo();

-- ----------------------------------------------------------------------------
-- Regla de negocio: Mantiene sincronizada la columna desnormalizada
-- libro.ejemplares_disponibles ante cualquier cambio en prestamo o ejemplar
-- (INSERT, DELETE o UPDATE de columnas relevantes), usando la fórmula exacta:
--   total de ejemplares del libro - préstamos abiertos del libro.
-- IMPORTANTE sobre TG_OP:
--   - Solo consultar NEW.isbn_libro cuando TG_OP IN ('INSERT', 'UPDATE').
--   - Solo consultar OLD.isbn_libro cuando TG_OP IN ('DELETE', 'UPDATE').
--   (En UPDATE donde cambie isbn_libro, deben recalcularse AMBOS libros: el
--   anterior OLD.isbn_libro y el nuevo NEW.isbn_libro).
-- Ambos tables (prestamo y ejemplar) tienen la columna isbn_libro, así que
-- esta misma función puede servir para los dos triggers.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION actualizar_disponibles()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
DECLARE
    v_isbn_nuevo varchar(13) := NULL;
    v_isbn_viejo varchar(13) := NULL;
BEGIN
    -- Recalcula ejemplares_disponibles para el/los libros afectados.
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        v_isbn_nuevo := NEW.isbn_libro;
    END IF;
    IF TG_OP IN ('DELETE', 'UPDATE') THEN
     v_isbn_viejo := OLD.isbn_libro;
    END IF;
    UPDATE libro l
    SET    ejemplares_disponibles =
           (SELECT count(*) FROM ejemplar e
            WHERE  e.isbn_libro = l.isbn)
         - (SELECT count(*) FROM prestamo p
            WHERE  p.isbn_libro = l.isbn
              AND  p.fecha_devolucion IS NULL)
WHERE  l.isbn IN (v_isbn_nuevo, v_isbn_viejo);
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS prestamo_disponibles ON prestamo;
CREATE TRIGGER prestamo_disponibles
AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, fecha_devolucion ON prestamo
FOR EACH ROW
EXECUTE FUNCTION actualizar_disponibles();

DROP TRIGGER IF EXISTS ejemplar_disponibles ON ejemplar;
CREATE TRIGGER ejemplar_disponibles
AFTER INSERT OR DELETE OR UPDATE OF isbn_libro ON ejemplar
FOR EACH ROW
EXECUTE FUNCTION actualizar_disponibles();

-- ============================================================================
-- SECCIÓN 4: GESTIÓN DE CUENTAS DE PERSONAL (HITO 5)    Responsable: Jose
-- Rol que las ejecuta: biblioteca_administrador (el EXECUTE se otorga en
-- roles.sql). Las rutinas no validan el tipo de usuario.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Procedimiento: crear_personal                         Responsable: Jose
-- Regla de negocio: Crea una cuenta de personal (bibliotecario o auditor):
-- inserta en cuenta y en usuario en la misma transacción.
-- Parámetros:
--   p_documento     varchar  -- documento (8 a 10 dígitos)
--   p_nombres       varchar
--   p_apellidos     varchar
--   p_correo        varchar
--   p_telefono      varchar  -- 10 dígitos
--   p_contrasena    varchar  -- hash bcrypt generado por la API
--   p_tipo_usuario  varchar  -- tipo de usuario de la cuenta nueva
-- Validaciones obligatorias (en orden, con RAISE EXCEPTION claro):
--   1. No debe existir una cuenta con p_documento.
--   2. No debe existir una cuenta con p_correo.
--   (Los formatos de documento, correo y teléfono los validan los CHECK.)
-- Resultado: una fila en cuenta y una en usuario con activo = true.
-- RAISE NOTICE con documento y tipo de usuario creado.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE crear_personal(
    p_documento     varchar,
    p_nombres       varchar,
    p_apellidos     varchar,
    p_correo        varchar,
    p_telefono      varchar,
    p_contrasena    varchar,
    p_tipo_usuario  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. No debe existir una cuenta con p_documento.
    IF EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el documento %', p_documento;
    END IF;

    -- 2. No debe existir una cuenta con p_correo.
    IF EXISTS (SELECT 1 FROM cuenta WHERE correo = p_correo) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el correo %', p_correo;
    END IF;
    --
    -- Insertar en la tabla cuenta
    INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
    VALUES (p_documento, p_nombres, p_apellidos, p_correo, p_telefono);

    -- Insertar en la tabla usuario
    INSERT INTO usuario (documento, contrasena, tipo_usuario , activo)
    VALUES (p_documento, p_contrasena, p_tipo_usuario, true);

    RAISE NOTICE 'Cuenta creada: % - Tipo: %', p_documento, p_tipo_usuario;
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: editar_personal                        Responsable: Jose
-- Regla de negocio: Modifica los datos de contacto de una cuenta de personal.
-- No cambia documento, contraseña, tipo de usuario ni estado activo.
-- Parámetros:
--   p_documento  varchar  -- cuenta a editar
--   p_nombres    varchar
--   p_apellidos  varchar
--   p_correo     varchar
--   p_telefono   varchar
-- Validaciones obligatorias:
--   1. La cuenta debe existir.
--   2. p_correo no debe pertenecer a OTRA cuenta.
-- Resultado: UPDATE de cuenta (nombres, apellidos, correo, telefono).
-- RAISE NOTICE confirmando la edición.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE editar_personal(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. p_correo no debe pertenecer a OTRA cuenta.
    IF EXISTS (SELECT 1 FROM cuenta WHERE correo = p_correo AND documento <> p_documento) THEN
        RAISE EXCEPTION 'El correo % ya pertenece a otra cuenta.', p_correo;
    END IF;
   
    -- Actualizar los datos de contacto
        UPDATE cuenta
    SET nombres   = COALESCE(p_nombres,   nombres),
        apellidos = COALESCE(p_apellidos, apellidos),
        correo    = COALESCE(p_correo,    correo),
        telefono  = COALESCE(p_telefono,  telefono)
    WHERE documento = p_documento;
    RAISE NOTICE 'Cuenta editada: %', p_documento;
    -- el COALESCE dvuelve el primer valor no nulo
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: desactivar_personal                    Responsable: Jose
-- Regla de negocio: Da de baja una cuenta de personal sin borrarla; la cuenta
-- deja de poder iniciar sesión (datos_login devuelve activo = false).
-- Parámetros:
--   p_documento  varchar
-- Validaciones obligatorias:
--   1. La cuenta debe existir.
--   2. La cuenta debe estar activa (si ya está inactiva, RAISE EXCEPTION).
-- Resultado: usuario.activo = false. RAISE NOTICE confirmando.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE desactivar_personal(
    p_documento  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. La cuenta debe estar activa.
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE documento_usuario = p_documento AND activo = true) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está inactiva.', p_documento;
    END IF;

    -- Desactivar la cuenta
    UPDATE usuario
    SET activo = false
    WHERE documento_usuario = p_documento;

    RAISE NOTICE 'Cuenta desactivada: %', p_documento;
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: activar_personal                       Responsable: Jose
-- Regla de negocio: Reactiva una cuenta de personal desactivada.
-- Parámetros:
--   p_documento  varchar
-- Validaciones obligatorias:
--   1. La cuenta debe existir.
--   2. La cuenta debe estar inactiva (si ya está activa, RAISE EXCEPTION).
-- Resultado: usuario.activo = true. RAISE NOTICE confirmando.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE activar_personal(
    p_documento  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. La cuenta debe estar inactiva.
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE documento_usuario = p_documento AND activo = false) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está activa.', p_documento;
    END IF;

    -- Activar la cuenta
    UPDATE usuario
    SET activo = true
    WHERE documento_usuario = p_documento;

    RAISE NOTICE 'Cuenta activada: %', p_documento;
END;
$$;

-- ============================================================================
-- SECCIÓN 5: GESTIÓN DE LECTORES (HITO 5)               Responsable: Jose
-- Rol que las ejecuta: biblioteca_bibliotecario (el EXECUTE se otorga en
-- roles.sql). Las rutinas no validan el tipo de usuario. La carga masiva por
-- CSV llama a crear_lector una vez por fila (el bibliotecario no tiene INSERT
-- en cuenta ni en usuario).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Procedimiento: crear_lector                           Responsable: Jose
-- Regla de negocio: Registra un lector nuevo con su cuenta de acceso:
-- inserta en cuenta y en usuario (tipo_usuario = 'Lector') en la misma
-- transacción.
-- Parámetros:
--   p_documento   varchar
--   p_nombres     varchar
--   p_apellidos   varchar
--   p_correo      varchar
--   p_telefono    varchar
--   p_contrasena  varchar  -- hash bcrypt generado por la API
-- Validaciones obligatorias (en orden):
--   1. No debe existir una cuenta con p_documento.
--   2. No debe existir una cuenta con p_correo.
-- Resultado: una fila en cuenta y una en usuario con tipo 'Lector' (fijo en
-- el código, no es parámetro) y activo = true. RAISE NOTICE con el documento.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE crear_lector(
    p_documento   varchar,
    p_nombres     varchar,
    p_apellidos   varchar,
    p_correo      varchar,
    p_telefono    varchar,
    p_contrasena  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. No debe existir una cuenta con p_documento.
    IF EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el documento %.', p_documento;
    END IF;

    -- 2. No debe existir una cuenta con p_correo.
    IF EXISTS (SELECT 1 FROM cuenta WHERE correo = p_correo) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el correo %.', p_correo;
    END IF;

    -- Insertar en la tabla cuenta
    INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
    VALUES (p_documento, p_nombres, p_apellidos, p_correo, p_telefono);

    -- Insertar en la tabla usuario
    INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario, activo)
    VALUES (p_documento, p_contrasena, 'Lector', true);

    RAISE NOTICE 'Lector creado: % , %', p_documento, p_nombres;
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: editar_lector                          Responsable: Jose
-- Regla de negocio: Modifica los datos de contacto de un lector.
-- No cambia documento, contraseña, tipo de usuario ni estado activo.
-- Parámetros:
--   p_documento  varchar
--   p_nombres    varchar
--   p_apellidos  varchar
--   p_correo     varchar
--   p_telefono   varchar
-- Validaciones obligatorias:
--   1. La cuenta debe existir.
--   2. p_correo no debe pertenecer a OTRA cuenta.
-- Resultado: UPDATE de cuenta (nombres, apellidos, correo, telefono).
-- RAISE NOTICE confirmando la edición.
-- ----------------------------------------------------------------------------
CREATE PROCEDURE editar_lector(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. p_correo no debe pertenecer a OTRA cuenta.
    IF EXISTS (SELECT 1 FROM cuenta WHERE correo = p_correo AND documento <> p_documento) THEN
        RAISE EXCEPTION 'El correo % ya está en uso por otra cuenta.', p_correo;
    END IF;

    -- Actualizar la tabla cuenta
    UPDATE cuenta
    SET nombres   = COALESCE(p_nombres,   nombres),
        apellidos = COALESCE(p_apellidos, apellidos),
        correo    = COALESCE(p_correo,    correo),
        telefono  = COALESCE(p_telefono,  telefono)
    WHERE documento = p_documento;
    RAISE NOTICE 'Lector actualizado: % , %', p_documento, p_nombres;
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: desactivar_lector                      Responsable: Jose
-- Regla de negocio: Da de baja a un lector sin borrar su historial. Un lector
-- inactivo no puede iniciar sesión ni recibir préstamos.
-- Parámetros:
--   p_documento  varchar
-- Validaciones obligatorias (en orden):
--   1. La cuenta debe existir.
--   2. Debe estar activa.
--   3. No debe tener préstamos abiertos (usar prestamos_abiertos(p_documento));
--      si tiene, RAISE EXCEPTION indicando cuántos (primero debe devolverlos).
-- Resultado: usuario.activo = false. RAISE NOTICE confirmando.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE desactivar_lector(
    p_documento  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. Debe estar activa.
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE documento_usuario = p_documento AND activo = true) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está inactiva.', p_documento;
    END IF;

    -- 3. No debe tener préstamos abiertos.
    IF prestamos_abiertos(p_documento) > 0 THEN
        RAISE EXCEPTION 'La cuenta con documento % tiene % préstamos abiertos. Debe devolverlos primero.',
            p_documento, prestamos_abiertos(p_documento);
    END IF;

    -- Desactivar la cuenta
    UPDATE usuario
    SET activo = false
    WHERE documento_usuario = p_documento;

    RAISE NOTICE 'Lector desactivado: %', p_documento;
END;
$$;
-- ----------------------------------------------------------------------------
-- Procedimiento: activar_lector                         Responsable: Jose
-- Regla de negocio: Reactiva a un lector desactivado.
-- Parámetros:
--   p_documento  varchar
-- Validaciones obligatorias:
--   1. La cuenta debe existir.
--   2. Debe estar inactiva.
-- Resultado: usuario.activo = true. RAISE NOTICE confirmando.
-- ----------------------------------------------------------------------------

CREATE OR REPLACE PROCEDURE activar_lector(
    p_documento  varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT EXISTS (SELECT 1 FROM cuenta WHERE documento = p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento;
    END IF;

    -- 2. Debe estar inactiva.
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE documento_usuario = p_documento AND activo = false) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está activa.', p_documento;
    END IF;

    -- Activar la cuenta
    UPDATE usuario
    SET activo = true
    WHERE documento_usuario = p_documento;

    RAISE NOTICE 'Lector activado: %', p_documento;
END;
$$;
-- ============================================================================
-- SECCIÓN 6: CONSULTAS PROTEGIDAS (HITO 5)              Responsable: Miguel
-- Funciones de solo consulta: LANGUAGE sql STABLE SECURITY DEFINER.
-- ============================================================================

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

-- ----------------------------------------------------------------------------
-- Función: datos_login                                  Responsable: Miguel
-- Rol que la ejecuta: biblioteca_autenticador (único privilegio de ese rol).
-- Regla de negocio: Única forma de leer el hash de una contraseña. Ningún
-- perfil tiene SELECT sobre usuario; la API obtiene el hash de UNA cuenta,
-- lo compara con bcrypt.compare y, según tipo_usuario, se conecta con el rol
-- del perfil correspondiente.
-- Parámetros:
--   p_documento  varchar
-- Retorna: TABLE (contrasena, tipo_usuario, activo) con 0 o 1 fila.
-- Reglas:
--   - No retorna nombres, correo ni ningún otro dato.
--   - Si el documento no existe, retorna 0 filas (sin error, para no revelar
--     qué documentos existen). La API responde "credenciales inválidas" tanto
--     si no hay fila como si activo = false o el hash no coincide.
-- ----------------------------------------------------------------------------


-- ============================================================================
-- SECCIÓN 7: MANTENIMIENTO DE REPORTES (HITO 5)         Responsable: Carlos
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Función: refrescar_reporte                            Responsable: Carlos
-- Rol que la ejecuta: biblioteca_auditor.
-- Regla de negocio: Actualiza las vistas materializadas top_prestados y
-- top_lectores (se mantienen materializadas por rendimiento). Solo el dueño
-- puede hacer REFRESH, por eso es SECURITY DEFINER. La API la llama antes de
-- mostrar los reportes.
-- Parámetros: ninguno.
-- Retorna: void.
-- Reglas:
--   - Excepción a la convención 4: LANGUAGE plpgsql y VOLATILE (un REFRESH
--     modifica datos, no puede ser STABLE).
--   - Refrescar top_prestados y top_lectores. No toca morosos ni
--     notificacion_mora (son vistas normales).
--   - RAISE NOTICE indicando que los reportes se refrescaron.
--   - Recordatorio: datos-prueba.sql debe terminar con REFRESH MATERIALIZED
--     VIEW de ambas, porque se crean antes de cargar los datos.
-- ----------------------------------------------------------------------------