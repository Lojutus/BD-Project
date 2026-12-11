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
--      - Errores de regla de negocio: usar RAISE EXCEPTION con USING ERRCODE.
--      - Reglas de negocio usan P0001; duplicados, 23505; datos no encontrados, P0002.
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
--   12. Las rutinas administrativas crean y modifican cuentas de personal
--       (bibliotecarios y auditores); crear_lector fija tipo_usuario = 'Lector'.
--       Los permisos EXECUTE se otorgan después, en roles.sql.
--  13. Validar existencia antes de actuar y usar IF NOT FOUND tras UPDATE,
--      igual que registrar_devolucion.
--  14. Los GRANT/REVOKE NO van en este archivo: van en roles.sql, que se
--      ejecuta después de programacion.sql y biblioteca.sql.
--  16. Modularización: toda operación SQL (SELECT de validación, INSERT,
--      UPDATE) que usan los procedimientos vive en una función de la
--      SECCIÓN 1. Los procedimientos solo validan llamando a esas funciones,
--       lanzan los errores y muestran los mensajes. Las funciones internas de
--       apoyo son SECURITY INVOKER; las consultas expuestas directamente a la
--       API son SECURITY DEFINER y se conceden por rol en roles.sql.
-- ============================================================================

SET search_path TO Biblioteca;

ALTER TABLE libro
    ADD COLUMN IF NOT EXISTS activo boolean NOT NULL DEFAULT true;
ALTER TABLE ejemplar
    ADD COLUMN IF NOT EXISTS activo boolean NOT NULL DEFAULT true;

-- ============================================================================
-- SECCIÓN 1: FUNCIONES DE APOYO
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1.1 Consultas sobre préstamos y libros
-- ---------------------------------------------------------------------------

-- Retorna true si la cuenta tiene al menos un préstamo abierto con fecha_limite
-- ya vencida (fecha_limite < CURRENT_DATE). Si la fecha_limite es HOY, todavía
-- NO está en mora.
CREATE OR REPLACE FUNCTION en_mora(p_documento varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM prestamo
        WHERE documento_usuario = p_documento
          AND fecha_devolucion IS NULL
          AND fecha_limite < CURRENT_DATE
    );
$$;

-- Retorna cuántos préstamos abiertos (sin devolver) tiene la cuenta.
CREATE OR REPLACE FUNCTION prestamos_abiertos(p_documento varchar)
RETURNS bigint
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT COUNT(*)
    FROM prestamo
    WHERE documento_usuario = p_documento
      AND fecha_devolucion IS NULL;
$$;

-- Retorna el menor numero_ejemplar libre del libro, o NULL si el libro no
-- existe o todos sus ejemplares están prestados.
CREATE OR REPLACE FUNCTION ejemplar_disponible(p_isbn varchar)
RETURNS smallint
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT e.numero_ejemplar
    FROM ejemplar e
    WHERE e.isbn_libro = p_isbn
      AND e.activo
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

-- Retorna true si existe un libro con el ISBN dado. La API puede usar esta
-- consulta sin recibir permiso de lectura directa sobre la tabla libro.
CREATE OR REPLACE FUNCTION existe_libro(p_isbn varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (SELECT 1 FROM libro WHERE isbn = p_isbn);
$$;

-- Retorna true si la cuenta corresponde a personal de biblioteca.
CREATE OR REPLACE FUNCTION es_personal(p_documento varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM usuario
        WHERE documento_usuario = p_documento
          AND tipo_usuario IN ('Bibliotecario', 'Auditor')
    );
$$;

-- Retorna true si el libro existe y está activo.
CREATE OR REPLACE FUNCTION libro_activo(p_isbn varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM libro
        WHERE isbn = p_isbn
          AND activo
    );
$$;

-- Retorna todos los libros, incluidos los desactivados, para administración.
CREATE OR REPLACE FUNCTION listar_libros()
RETURNS TABLE (
    isbn varchar,
    titulo varchar,
    autor varchar,
    categoria varchar,
    anio_publicacion smallint,
    ejemplares_disponibles smallint,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT l.isbn, l.titulo, l.autor, l.categoria,
           l.anio_publicacion, l.ejemplares_disponibles, l.activo
    FROM   libro l
    ORDER BY l.titulo, l.isbn;
$$;

-- Retorna todos los ejemplares del libro, incluidos los desactivados.
CREATE OR REPLACE FUNCTION listar_ejemplares(p_isbn varchar)
RETURNS TABLE (
    numero_ejemplar smallint,
    isbn_libro varchar,
    estado_ejemplar smallint,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT e.numero_ejemplar, e.isbn_libro, e.estado_ejemplar, e.activo
    FROM   ejemplar e
    WHERE  e.isbn_libro = p_isbn
    ORDER BY e.numero_ejemplar;
$$;

-- Retorna un ejemplar por su clave, esté activo o inactivo.
CREATE OR REPLACE FUNCTION obtener_ejemplar(
    p_isbn varchar,
    p_numero smallint
)
RETURNS TABLE (
    numero_ejemplar smallint,
    isbn_libro varchar,
    estado_ejemplar smallint,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT e.numero_ejemplar, e.isbn_libro, e.estado_ejemplar, e.activo
    FROM   ejemplar e
    WHERE  e.isbn_libro = p_isbn
      AND  e.numero_ejemplar = p_numero;
$$;

-- Retorna true si existe el ejemplar indicado, esté activo o inactivo.
CREATE OR REPLACE FUNCTION existe_ejemplar(
    p_isbn varchar,
    p_numero smallint
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1 FROM ejemplar
        WHERE isbn_libro = p_isbn AND numero_ejemplar = p_numero
    );
$$;

-- Retorna true si existe el ejemplar indicado y está activo.
CREATE OR REPLACE FUNCTION ejemplar_activo(
    p_isbn varchar,
    p_numero smallint
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1 FROM ejemplar
        WHERE isbn_libro = p_isbn
          AND numero_ejemplar = p_numero
          AND activo
    );
$$;

-- Retorna true si el ejemplar tiene un préstamo que aún no se ha devuelto.
CREATE OR REPLACE FUNCTION ejemplar_tiene_prestamo_abierto(
    p_isbn varchar,
    p_numero smallint
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1 FROM prestamo
        WHERE isbn_libro = p_isbn
          AND numero_ejemplar = p_numero
          AND fecha_devolucion IS NULL
    );
$$;

-- ---------------------------------------------------------------------------
-- 1.2 Consultas sobre cuentas y usuarios
-- ---------------------------------------------------------------------------

-- Retorna true si existe una cuenta con ese documento O ese correo.
-- Pasar NULL en uno de los dos para buscar solo por el otro.
CREATE OR REPLACE FUNCTION validacion_cuenta(p_documento varchar, p_correo varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM cuenta
        WHERE documento = p_documento
           OR correo = p_correo
    );
$$;

-- Retorna true si el correo NO pertenece a una cuenta distinta de p_documento.
CREATE OR REPLACE FUNCTION validacion_documento_correo(p_documento varchar, p_correo varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT NOT EXISTS (
        SELECT 1
        FROM cuenta
        WHERE correo = p_correo
          AND documento <> p_documento
    );
$$;

-- Retorna true si el usuario existe y está activo.
CREATE OR REPLACE FUNCTION cuenta_activa(p_documento varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM usuario
        WHERE documento_usuario = p_documento
          AND activo = true
    );
$$;

-- Retorna true si el usuario existe y está inactivo.
CREATE OR REPLACE FUNCTION cuenta_inactiva(p_documento varchar)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM usuario
        WHERE documento_usuario = p_documento
          AND activo = false
    );
$$;

-- ---------------------------------------------------------------------------
-- 1.3 Operaciones de escritura (INSERT / UPDATE)
-- Son plpgsql y VOLATILE porque modifican datos (no pueden ser STABLE).
-- ---------------------------------------------------------------------------

-- Inserta un préstamo abierto con plazo de 14 días y retorna su id_prestamo.
-- Nota: la fecha límite debería contar solo días hábiles, pero por
-- simplicidad se usa CURRENT_DATE + 14.
CREATE OR REPLACE FUNCTION insertar_prestamo(
    p_documento varchar,
    p_isbn      varchar,
    p_ejemplar  smallint
)
RETURNS integer
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
DECLARE
    v_id_prestamo integer;
BEGIN
    INSERT INTO prestamo (documento_usuario, isbn_libro, numero_ejemplar, fecha_inicio, fecha_limite)
    VALUES (p_documento, p_isbn, p_ejemplar, CURRENT_DATE, CURRENT_DATE + 14)
    RETURNING id_prestamo INTO v_id_prestamo;

    RETURN v_id_prestamo;
END;
$$;

-- Cierra un préstamo abierto (fecha_devolucion = hoy) y retorna el libro y
-- ejemplar devueltos. Si no existe o ya estaba cerrado, ambos salen NULL.
CREATE OR REPLACE FUNCTION cerrar_prestamo(
    p_id_prestamo integer,
    OUT o_isbn     varchar,
    OUT o_ejemplar smallint
)
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE prestamo
    SET    fecha_devolucion = CURRENT_DATE
    WHERE  id_prestamo = p_id_prestamo
      AND  fecha_devolucion IS NULL
    RETURNING isbn_libro, numero_ejemplar INTO o_isbn, o_ejemplar;
END;
$$;

-- Inserta los datos de contacto de una cuenta nueva.
CREATE OR REPLACE FUNCTION insertar_cuenta(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
    VALUES (p_documento, p_nombres, p_apellidos, p_correo, p_telefono);
END;
$$;

-- Inserta el usuario de acceso (hash bcrypt, tipo) de una cuenta, activo.
CREATE OR REPLACE FUNCTION insertar_usuario(
    p_documento     varchar,
    p_contrasena    varchar,
    p_tipo_usuario  varchar
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario, activo)
    VALUES (p_documento, p_contrasena, p_tipo_usuario, true);
END;
$$;

-- Actualiza los datos de contacto de una cuenta; un parámetro NULL conserva
-- el valor actual. Retorna true si se actualizó una fila.
CREATE OR REPLACE FUNCTION actualizar_contacto(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE cuenta
    SET nombres   = COALESCE(p_nombres,   nombres),
        apellidos = COALESCE(p_apellidos, apellidos),
        correo    = COALESCE(p_correo,    correo),
        telefono  = COALESCE(p_telefono,  telefono)
    WHERE documento = p_documento;

    RETURN FOUND;
END;
$$;

-- Cambia usuario.activo al valor dado. Retorna true si se actualizó una fila.
CREATE OR REPLACE FUNCTION cambiar_estado_usuario(
    p_documento  varchar,
    p_activo     boolean
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE usuario
    SET activo = p_activo
    WHERE documento_usuario = p_documento;

    RETURN FOUND;
END;
$$;

-- Cambia el estado activo de un libro. Retorna true si actualizó una fila.
CREATE OR REPLACE FUNCTION cambiar_estado_libro(
    p_isbn   varchar,
    p_activo boolean
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE libro
    SET activo = p_activo
    WHERE isbn = p_isbn
      AND activo <> p_activo;

    RETURN FOUND;
END;
$$;

-- Inserta un libro activo; ejemplares_disponibles inicia en cero.
CREATE OR REPLACE FUNCTION insertar_libro(
    p_isbn varchar,
    p_titulo varchar,
    p_autor varchar,
    p_categoria varchar,
    p_anio_publicacion smallint
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    INSERT INTO libro (isbn, titulo, autor, categoria, anio_publicacion, activo)
    VALUES (p_isbn, p_titulo, p_autor, p_categoria, p_anio_publicacion, true);
END;
$$;

-- Actualiza los datos descriptivos del libro sin cambiar su ISBN ni estado.
CREATE OR REPLACE FUNCTION actualizar_libro(
    p_isbn varchar,
    p_titulo varchar,
    p_autor varchar,
    p_categoria varchar,
    p_anio_publicacion smallint
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE libro
    SET titulo = p_titulo,
        autor = p_autor,
        categoria = p_categoria,
        anio_publicacion = p_anio_publicacion
    WHERE isbn = p_isbn;

    RETURN FOUND;
END;
$$;

-- Inserta un ejemplar activo; el trigger sincroniza disponibilidad del libro.
CREATE OR REPLACE FUNCTION insertar_ejemplar(
    p_isbn varchar,
    p_numero smallint,
    p_estado smallint
)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    INSERT INTO ejemplar (numero_ejemplar, isbn_libro, estado_ejemplar, activo)
    VALUES (p_numero, p_isbn, p_estado, true);
END;
$$;

-- Cambia el estado físico del ejemplar. Retorna true si se actualizó.
CREATE OR REPLACE FUNCTION actualizar_ejemplar(
    p_isbn varchar,
    p_numero smallint,
    p_estado smallint
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE ejemplar
    SET estado_ejemplar = p_estado
    WHERE isbn_libro = p_isbn
      AND numero_ejemplar = p_numero;

    RETURN FOUND;
END;
$$;

-- Activa o desactiva un ejemplar sin borrar su relación con el historial.
CREATE OR REPLACE FUNCTION cambiar_estado_ejemplar(
    p_isbn varchar,
    p_numero smallint,
    p_activo boolean
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    UPDATE ejemplar
    SET activo = p_activo
    WHERE isbn_libro = p_isbn
      AND numero_ejemplar = p_numero
      AND activo <> p_activo;

    RETURN FOUND;
END;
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
--   3. El libro debe estar activo.
--   4. La cuenta no debe estar en mora (usar en_mora(p_documento)).
--   5. Debe existir un ejemplar libre (usar ejemplar_disponible(p_isbn)).
-- Si pasa todo, inserta en prestamo y muestra un RAISE NOTICE con
-- id_prestamo, p_isbn y v_ejemplar.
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
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. El libro debe existir.
    IF NOT existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    -- 3. El libro debe estar activo.
    IF NOT libro_activo(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % está desactivado.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    -- 4. La cuenta no debe estar en mora.
    IF en_mora(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % está en mora.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 5. Debe existir un ejemplar libre.
    v_ejemplar := ejemplar_disponible(p_isbn);
    IF v_ejemplar IS NULL THEN
        RAISE EXCEPTION 'No hay ejemplares disponibles para el libro con ISBN %.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    -- 6. La cuenta no debe estar inactiva.
    IF cuenta_inactiva(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % está inactiva.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 7. Insertar el préstamo.
    v_id_prestamo := insertar_prestamo(p_documento, p_isbn, v_ejemplar);

    RAISE NOTICE 'Préstamo registrado: id_prestamo = %, isbn = %, ejemplar = %',
        v_id_prestamo, p_isbn, v_ejemplar;
END;
$$;

-- ----------------------------------------------------------------------------
-- Regla de negocio: Registra la devolución de un préstamo abierto marcando
-- fecha_devolucion = CURRENT_DATE.
-- Validaciones obligatorias:
--   - El préstamo p_id_prestamo debe existir y seguir abierto. Si no existe o
--     ya fue devuelto, lanzar RAISE EXCEPTION claro.
-- Nota: libro.ejemplares_disponibles lo actualiza el trigger AFTER.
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
    -- 1. Cerrar el préstamo (solo si existe y sigue abierto).
    SELECT o_isbn, o_ejemplar
    INTO   v_isbn, v_ejemplar
    FROM   cerrar_prestamo(p_id_prestamo);

    -- 2. Si no se cerró nada, el préstamo no existe o ya fue devuelto.
    IF v_isbn IS NULL THEN
        RAISE EXCEPTION 'El préstamo % no existe o ya fue devuelto.', p_id_prestamo USING ERRCODE = 'P0001';
    END IF;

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
--   1. Completa fecha_inicio y fecha_limite si vienen NULL.
--   2. Si el préstamo es abierto, bloquea cuentas en mora y libros
--      o ejemplares desactivados. Los bloqueos de fila serializan la
--      validación con las rutinas de inactivación. Los registros históricos
--      ya cerrados se permiten.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION validar_prestamo()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    NEW.fecha_inicio := COALESCE(NEW.fecha_inicio, CURRENT_DATE);
    NEW.fecha_limite := COALESCE(NEW.fecha_limite, NEW.fecha_inicio + 14);

    IF NEW.fecha_devolucion IS NULL AND en_mora(NEW.documento_usuario) THEN
        RAISE EXCEPTION 'La cuenta con documento % está en mora.', NEW.documento_usuario USING ERRCODE = 'P0001';
    END IF;

    IF NEW.fecha_devolucion IS NULL THEN
        PERFORM 1
        FROM   libro
        WHERE  isbn = NEW.isbn_libro
          AND  activo
        FOR UPDATE;
        IF NOT FOUND THEN
            IF NOT existe_libro(NEW.isbn_libro) THEN
                RAISE EXCEPTION 'El libro con ISBN % no existe.', NEW.isbn_libro USING ERRCODE = 'P0001';
            END IF;
            RAISE EXCEPTION 'El libro con ISBN % está desactivado.', NEW.isbn_libro USING ERRCODE = 'P0001';
        END IF;

        PERFORM 1
        FROM   ejemplar
        WHERE  isbn_libro = NEW.isbn_libro
          AND  numero_ejemplar = NEW.numero_ejemplar
          AND  activo
        FOR UPDATE;
        IF NOT FOUND THEN
            IF NOT existe_ejemplar(NEW.isbn_libro, NEW.numero_ejemplar) THEN
                RAISE EXCEPTION 'El ejemplar % del libro % no existe.',
                    NEW.numero_ejemplar, NEW.isbn_libro USING ERRCODE = 'P0001';
            END IF;
            RAISE EXCEPTION 'El ejemplar % del libro % está desactivado.',
                NEW.numero_ejemplar, NEW.isbn_libro USING ERRCODE = 'P0001';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS prestamo_validar ON prestamo;
-- Aplica la validación de préstamos a cualquier INSERT, incluido el directo.
CREATE TRIGGER prestamo_validar
BEFORE INSERT ON prestamo
FOR EACH ROW
EXECUTE FUNCTION validar_prestamo();

-- ----------------------------------------------------------------------------
-- Regla de negocio: Mantiene sincronizada libro.ejemplares_disponibles con
-- los ejemplares activos sin préstamo abierto, ante cambios en prestamo o
-- ejemplar. En UPDATE que cambie isbn_libro recalcula ambos libros.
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
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        v_isbn_nuevo := NEW.isbn_libro;
    END IF;
    IF TG_OP IN ('DELETE', 'UPDATE') THEN
        v_isbn_viejo := OLD.isbn_libro;
    END IF;

    UPDATE libro l
    SET    ejemplares_disponibles =
           (SELECT count(*)
            FROM   ejemplar e
            WHERE  e.isbn_libro = l.isbn
              AND  e.activo
              AND  NOT EXISTS (
                  SELECT 1
                  FROM   prestamo p
                  WHERE  p.isbn_libro = e.isbn_libro
                    AND  p.numero_ejemplar = e.numero_ejemplar
                    AND  p.fecha_devolucion IS NULL
              ))
    WHERE  l.isbn IN (v_isbn_nuevo, v_isbn_viejo);

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS prestamo_disponibles ON prestamo;
-- Recalcula la disponibilidad al crear, cerrar, borrar o reasignar un préstamo.
CREATE TRIGGER prestamo_disponibles
AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, fecha_devolucion ON prestamo
FOR EACH ROW
EXECUTE FUNCTION actualizar_disponibles();

DROP TRIGGER IF EXISTS ejemplar_disponibles ON ejemplar;
-- Recalcula la disponibilidad al crear, borrar o cambiar el estado de un ejemplar.
CREATE TRIGGER ejemplar_disponibles
AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, activo ON ejemplar
FOR EACH ROW
EXECUTE FUNCTION actualizar_disponibles();

-- ============================================================================
-- SECCIÓN 4: GESTIÓN DE CUENTAS DE PERSONAL (HITO 5)   
-- Rol que las ejecuta: biblioteca_administrador (el EXECUTE se otorga en
-- roles.sql). Administra cuentas de bibliotecario y auditor.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Procedimiento: crear_personal                         
-- Crea una cuenta de personal (bibliotecario o auditor): inserta en cuenta y
-- en usuario en la misma transacción.
-- Validaciones: tipo de personal permitido; no debe existir documento ni correo.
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
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    IF p_tipo_usuario IS NULL OR p_tipo_usuario NOT IN ('Bibliotecario', 'Auditor') THEN
        RAISE EXCEPTION 'Solo se pueden crear cuentas de bibliotecario o auditor.' USING ERRCODE = 'P0001';
    END IF;

    -- 1. No debe existir una cuenta con p_documento.
    IF validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el documento %.', p_documento
            USING ERRCODE = '23505';
    END IF;

    -- 2. No debe existir una cuenta con p_correo.
    IF validacion_cuenta(NULL, p_correo) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el correo %.', p_correo
            USING ERRCODE = '23505';
    END IF;

    PERFORM insertar_cuenta(p_documento, p_nombres, p_apellidos, p_correo, p_telefono);
    PERFORM insertar_usuario(p_documento, p_contrasena, p_tipo_usuario);

    RAISE NOTICE 'Cuenta creada: % - Tipo: %', p_documento, p_tipo_usuario;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: editar_personal                       
-- Modifica los datos de contacto de una cuenta de personal (no cambia
-- documento, contraseña, tipo ni estado).
-- Validaciones: la cuenta debe existir y ser bibliotecario; p_correo no debe
-- pertenecer a OTRA cuenta.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE editar_personal(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT es_personal(p_documento) THEN
        RAISE EXCEPTION 'La cuenta % no corresponde a personal de biblioteca.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. p_correo no debe pertenecer a OTRA cuenta.
    IF NOT validacion_documento_correo(p_documento, p_correo) THEN
        RAISE EXCEPTION 'El correo % ya pertenece a otra cuenta.', p_correo
            USING ERRCODE = '23505';
    END IF;

    IF NOT actualizar_contacto(p_documento, p_nombres, p_apellidos, p_correo, p_telefono) THEN
        RAISE EXCEPTION 'No se pudo editar la cuenta %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Cuenta editada: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: desactivar_personal                    
-- Da de baja una cuenta de personal sin borrarla (activo = false).
-- Validaciones: la cuenta debe existir, ser personal y estar activa.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE desactivar_personal(
    p_documento  varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT es_personal(p_documento) THEN
        RAISE EXCEPTION 'La cuenta % no corresponde a personal de biblioteca.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. La cuenta debe estar activa.
    IF NOT cuenta_activa(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está inactiva.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_usuario(p_documento, false) THEN
        RAISE EXCEPTION 'No se pudo desactivar la cuenta %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Cuenta desactivada: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: activar_personal                       
-- Reactiva una cuenta de personal desactivada (activo = true).
-- Validaciones: la cuenta debe existir, ser personal y estar inactiva.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE activar_personal(
    p_documento  varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT es_personal(p_documento) THEN
        RAISE EXCEPTION 'La cuenta % no corresponde a personal de biblioteca.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. La cuenta debe estar inactiva.
    IF NOT cuenta_inactiva(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está activa.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_usuario(p_documento, true) THEN
        RAISE EXCEPTION 'No se pudo activar la cuenta %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Cuenta activada: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Consultas protegidas de personal para el administrador.
-- No devuelven usuario.contrasena y permiten revisar cuentas inactivas.
-- ----------------------------------------------------------------------------
-- Lista cuentas de bibliotecarios y auditores, incluidas las inactivas.
CREATE OR REPLACE FUNCTION listar_personal()
RETURNS TABLE (
    documento varchar,
    nombres varchar,
    apellidos varchar,
    correo varchar,
    telefono varchar,
    tipo_usuario varchar,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
           u.tipo_usuario, u.activo
    FROM cuenta c
    JOIN usuario u ON u.documento_usuario = c.documento
    WHERE es_personal(c.documento)
    ORDER BY c.apellidos, c.nombres, c.documento;
$$;

-- Retorna los datos de una cuenta de personal concreta, sin su contraseña.
CREATE OR REPLACE FUNCTION obtener_personal(p_documento varchar)
RETURNS TABLE (
    documento varchar,
    nombres varchar,
    apellidos varchar,
    correo varchar,
    telefono varchar,
    tipo_usuario varchar,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
           u.tipo_usuario, u.activo
    FROM cuenta c
    JOIN usuario u ON u.documento_usuario = c.documento
    WHERE c.documento = p_documento
      AND es_personal(c.documento);
$$;

-- ============================================================================
-- SECCIÓN 5: GESTIÓN DE LECTORES (HITO 5)             
-- Rol que las ejecuta: biblioteca_bibliotecario (el EXECUTE se otorga en
-- roles.sql). Las rutinas no validan el tipo de usuario. La carga masiva por
-- CSV llama a crear_lector una vez por fila (el bibliotecario no tiene INSERT
-- en cuenta ni en usuario).
-- ============================================================================

-- Lista todos los lectores, incluidos los inactivos, sin exponer contraseñas.
CREATE OR REPLACE FUNCTION listar_lectores()
RETURNS TABLE (
    documento varchar,
    nombres varchar,
    apellidos varchar,
    correo varchar,
    telefono varchar,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono, u.activo
    FROM cuenta c
    JOIN usuario u ON u.documento_usuario = c.documento
    WHERE u.tipo_usuario = 'Lector'
    ORDER BY c.apellidos, c.nombres, c.documento;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: crear_lector                          
-- Registra un lector nuevo (tipo_usuario = 'Lector' fijo, activo = true).
-- Validaciones: no debe existir cuenta con p_documento ni con p_correo.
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
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. No debe existir una cuenta con p_documento.
    IF validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el documento %.', p_documento USING ERRCODE = '23505';
    END IF;

    -- 2. No debe existir una cuenta con p_correo.
    IF validacion_cuenta(NULL, p_correo) THEN
        RAISE EXCEPTION 'Ya existe una cuenta con el correo %.', p_correo USING ERRCODE = '23505';
    END IF;

    PERFORM insertar_cuenta(p_documento, p_nombres, p_apellidos, p_correo, p_telefono);
    PERFORM insertar_usuario(p_documento, p_contrasena, 'Lector');

    RAISE NOTICE 'Lector creado: %, %', p_documento, p_nombres;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: editar_lector                          
-- Modifica los datos de contacto de un lector.
-- Validaciones: la cuenta debe existir; p_correo no debe ser de OTRA cuenta.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE editar_lector(
    p_documento  varchar,
    p_nombres    varchar,
    p_apellidos  varchar,
    p_correo     varchar,
    p_telefono   varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. p_correo no debe pertenecer a OTRA cuenta.
    IF NOT validacion_documento_correo(p_documento, p_correo) THEN
        RAISE EXCEPTION 'El correo % ya está en uso por otra cuenta.', p_correo USING ERRCODE = '23505';
    END IF;

    IF NOT actualizar_contacto(p_documento, p_nombres, p_apellidos, p_correo, p_telefono) THEN
        RAISE EXCEPTION 'No se pudo editar el lector %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Lector actualizado: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: desactivar_lector                     
-- Da de baja a un lector sin borrar su historial (activo = false).
-- Validaciones: debe existir, estar activo y no tener préstamos abiertos.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE desactivar_lector(
    p_documento  varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
DECLARE
    v_abiertos bigint;
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. Debe estar activa.
    IF NOT cuenta_activa(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está inactiva.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 3. No debe tener préstamos abiertos.
    v_abiertos := prestamos_abiertos(p_documento);
    IF v_abiertos > 0 THEN
        RAISE EXCEPTION 'La cuenta con documento % tiene % préstamos abiertos. Debe devolverlos primero.',
            p_documento, v_abiertos USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_usuario(p_documento, false) THEN
        RAISE EXCEPTION 'No se pudo desactivar el lector %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Lector desactivado: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: activar_lector                         
-- Reactiva a un lector desactivado (activo = true).
-- Validaciones: debe existir y estar inactivo.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE activar_lector(
    p_documento  varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    -- 1. La cuenta debe existir.
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'La cuenta con documento % no existe.', p_documento USING ERRCODE = 'P0001';
    END IF;

    -- 2. Debe estar inactiva.
    IF NOT cuenta_inactiva(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % ya está activa.', p_documento USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_usuario(p_documento, true) THEN
        RAISE EXCEPTION 'No se pudo activar el lector %.', p_documento USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Lector activado: %', p_documento;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: obtener_lector
-- Consulta los datos de un lector sin exponer su contraseña.
-- Los lectores inactivos también se pueden consultar para gestión.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE obtener_lector(
    p_documento varchar,
    OUT documento varchar,
    OUT nombres varchar,
    OUT apellidos varchar,
    OUT correo varchar,
    OUT telefono varchar,
    OUT activo boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    IF NOT validacion_cuenta(p_documento, NULL) THEN
        RAISE EXCEPTION 'No existe una cuenta con documento %.', p_documento
            USING ERRCODE = 'P0002';
    END IF;

    IF es_personal(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no es un lector.', p_documento
            USING ERRCODE = 'P0002';
    END IF;

    IF NOT cuenta_activa(p_documento) AND NOT cuenta_inactiva(p_documento) THEN
        RAISE EXCEPTION 'La cuenta con documento % no tiene un usuario asociado.', p_documento
            USING ERRCODE = 'P0002';
    END IF;

    -- Lectores inactivos también se consultan; activo se incluye en la salida.
    SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono, u.activo
    INTO documento, nombres, apellidos, correo, telefono, activo
    FROM cuenta c
    JOIN usuario u ON u.documento_usuario = c.documento
    WHERE c.documento = p_documento
      AND u.tipo_usuario = 'Lector';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La cuenta con documento % no es un lector.', p_documento
            USING ERRCODE = 'P0002';
    END IF;
END;
$$;

-- ============================================================================
-- SECCIÓN 6: CONSULTAS PROTEGIDAS (HITO 5)         
-- Funciones de solo consulta: LANGUAGE sql STABLE SECURITY DEFINER.
-- ============================================================================
-- Función: historial_lector                                 
-- Rol que la ejecuta: biblioteca_lector.
-- Regla de negocio: Permite que un lector vea SU historial y estado de
-- préstamos (incluida su mora) sin tener SELECT sobre prestamo. La API pasa
-- el documento del usuario autenticado, nunca un valor enviado por el cliente.

-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION historial_lector(p_documento varchar)
RETURNS TABLE (
    id_prestamo integer,
    isbn varchar,
    titulo varchar,
    numero_ejemplar smallint,
    fecha_inicio date,
    fecha_limite date,
    fecha_devolucion date,
    estado text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT p.id_prestamo,
           l.isbn,
           l.titulo,
           p.numero_ejemplar,
           p.fecha_inicio,
           p.fecha_limite,
           p.fecha_devolucion,
           CASE
               WHEN p.fecha_devolucion IS NOT NULL THEN 'Devuelto'
               WHEN p.fecha_limite < CURRENT_DATE THEN 'En mora'
               ELSE 'Activo'
           END AS estado
    FROM   prestamo p
    JOIN   libro l ON l.isbn = p.isbn_libro
    WHERE  p.documento_usuario = p_documento
    ORDER BY p.fecha_inicio DESC, p.id_prestamo DESC;
$$;

-- ----------------------------------------------------------------------------
-- Función: usuario_login                                
-- Regla de negocio: Única forma de leer el hash de una contraseña. Ningún
-- perfil tiene SELECT sobre usuario; la API obtiene el hash de UNA cuenta,
-- lo compara con bcrypt.compare y, según tipo_usuario, se conecta con el rol
-- del perfil correspondiente.

-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION usuario_login(p_correo varchar)
RETURNS TABLE (
    documento_usuario varchar,
    contrasena varchar,
    tipo_usuario varchar,
    activo boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
    SELECT u.documento_usuario, u.contrasena, u.tipo_usuario, u.activo
    FROM   usuario u
    JOIN   cuenta c ON c.documento = u.documento_usuario
    WHERE  c.correo = p_correo;
$$;

-- ============================================================================
-- SECCIÓN 5.1: ACTIVACIÓN E INACTIVACIÓN DE LIBROS (HITO 5) 
-- Rol que las ejecuta: biblioteca_bibliotecario (EXECUTE en roles.sql).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Procedimiento: desactivar_libro
-- Desactiva un libro sin eliminarlo. Los libros desactivados no aparecen en el
-- catálogo y no pueden recibir préstamos nuevos.
-- Validaciones: el libro debe existir y estar activo.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE desactivar_libro(
    p_isbn varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    PERFORM 1 FROM libro WHERE isbn = p_isbn FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT libro_activo(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % ya está desactivado.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_libro(p_isbn, false) THEN
        RAISE EXCEPTION 'No se pudo desactivar el libro con ISBN %.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Libro desactivado: %', p_isbn;
END;
$$;

-- ----------------------------------------------------------------------------
-- Procedimiento: activar_libro
-- Reactiva un libro previamente desactivado.
-- Validaciones: el libro debe existir y estar desactivado.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE activar_libro(
    p_isbn varchar
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    PERFORM 1 FROM libro WHERE isbn = p_isbn FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF libro_activo(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % ya está activo.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT cambiar_estado_libro(p_isbn, true) THEN
        RAISE EXCEPTION 'No se pudo activar el libro con ISBN %.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Libro activado: %', p_isbn;
END;
$$;

-- ----------------------------------------------------------------------------
-- CRUD de libros: las bajas son lógicas; no se borra el historial.
-- Rol que las ejecuta: biblioteca_bibliotecario.
-- ----------------------------------------------------------------------------
-- Crea un libro activo sin ejemplares asociados.
CREATE OR REPLACE PROCEDURE crear_libro(
    p_isbn varchar,
    p_titulo varchar,
    p_autor varchar,
    p_categoria varchar,
    p_anio_publicacion smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    IF existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'Ya existe un libro con ISBN %.', p_isbn USING ERRCODE = '23505';
    END IF;

    PERFORM insertar_libro(
        p_isbn, p_titulo, p_autor, p_categoria, p_anio_publicacion
    );
    RAISE NOTICE 'Libro creado: %', p_isbn;
END;
$$;

-- Actualiza los datos descriptivos de un libro existente.
CREATE OR REPLACE PROCEDURE editar_libro(
    p_isbn varchar,
    p_titulo varchar,
    p_autor varchar,
    p_categoria varchar,
    p_anio_publicacion smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    IF NOT existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT actualizar_libro(
        p_isbn, p_titulo, p_autor, p_categoria, p_anio_publicacion
    ) THEN
        RAISE EXCEPTION 'No se pudo editar el libro con ISBN %.', p_isbn USING ERRCODE = 'P0001';
    END IF;
    RAISE NOTICE 'Libro actualizado: %', p_isbn;
END;
$$;

-- ----------------------------------------------------------------------------
-- CRUD de ejemplares: la baja lógica conserva las referencias de préstamos.
-- ----------------------------------------------------------------------------
-- Crea un ejemplar activo para un libro activo.
CREATE OR REPLACE PROCEDURE crear_ejemplar(
    p_isbn varchar,
    p_numero smallint,
    p_estado smallint DEFAULT 10
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    IF NOT existe_libro(p_isbn) THEN
        RAISE EXCEPTION 'El libro con ISBN % no existe.', p_isbn USING ERRCODE = 'P0001';
    END IF;
    PERFORM 1 FROM libro WHERE isbn = p_isbn AND activo FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se puede agregar un ejemplar a un libro desactivado (%).', p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF existe_ejemplar(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'Ya existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = '23505';
    END IF;

    PERFORM insertar_ejemplar(p_isbn, p_numero, p_estado);
    RAISE NOTICE 'Ejemplar creado: libro %, ejemplar %.', p_isbn, p_numero;
END;
$$;

-- Cambia el estado físico de un ejemplar activo sin préstamo abierto.
CREATE OR REPLACE PROCEDURE editar_ejemplar(
    p_isbn varchar,
    p_numero smallint,
    p_estado smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    PERFORM 1
    FROM   ejemplar
    WHERE  isbn_libro = p_isbn
      AND  numero_ejemplar = p_numero
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT existe_ejemplar(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF NOT ejemplar_activo(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'El ejemplar % del libro % está desactivado.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF ejemplar_tiene_prestamo_abierto(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'No se puede editar un ejemplar con un préstamo abierto.' USING ERRCODE = 'P0001';
    END IF;
    IF NOT actualizar_ejemplar(p_isbn, p_numero, p_estado) THEN
        RAISE EXCEPTION 'No se pudo editar el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Ejemplar actualizado: libro %, ejemplar %.', p_isbn, p_numero;
END;
$$;

-- Desactiva un ejemplar sin préstamo abierto y conserva su historial.
CREATE OR REPLACE PROCEDURE desactivar_ejemplar(
    p_isbn varchar,
    p_numero smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    PERFORM 1
    FROM   ejemplar
    WHERE  isbn_libro = p_isbn
      AND  numero_ejemplar = p_numero
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT existe_ejemplar(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF NOT ejemplar_activo(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'El ejemplar % del libro % ya está desactivado.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF ejemplar_tiene_prestamo_abierto(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'No se puede desactivar un ejemplar con un préstamo abierto.' USING ERRCODE = 'P0001';
    END IF;
    IF NOT cambiar_estado_ejemplar(p_isbn, p_numero, false) THEN
        RAISE EXCEPTION 'No se pudo desactivar el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Ejemplar desactivado: libro %, ejemplar %.', p_isbn, p_numero;
END;
$$;

-- Reactiva un ejemplar previamente desactivado.
CREATE OR REPLACE PROCEDURE activar_ejemplar(
    p_isbn varchar,
    p_numero smallint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    PERFORM 1
    FROM   ejemplar
    WHERE  isbn_libro = p_isbn
      AND  numero_ejemplar = p_numero
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    IF NOT existe_ejemplar(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'No existe el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF ejemplar_activo(p_isbn, p_numero) THEN
        RAISE EXCEPTION 'El ejemplar % del libro % ya está activo.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;
    IF NOT cambiar_estado_ejemplar(p_isbn, p_numero, true) THEN
        RAISE EXCEPTION 'No se pudo activar el ejemplar % del libro %.', p_numero, p_isbn USING ERRCODE = 'P0001';
    END IF;

    RAISE NOTICE 'Ejemplar activado: libro %, ejemplar %.', p_isbn, p_numero;
END;
$$;



-- ============================================================================
-- SECCIÓN 7: MANTENIMIENTO DE REPORTES (HITO 5)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Función: refrescar_reporte
-- Regla: refresca las vistas materializadas top_prestados y top_lectores.
-- Excepción a la convención 4: LANGUAGE plpgsql y VOLATILE (REFRESH modifica
-- datos). SECURITY DEFINER porque solo el dueño puede hacer REFRESH; incluye
-- pg_temp en search_path para evitar suplantación con objetos temporales.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION refrescar_reporte()
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = Biblioteca, pg_temp
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW top_prestados;
    REFRESH MATERIALIZED VIEW top_lectores;
    RAISE NOTICE 'Reportes refrescados: top_prestados y top_lectores';
END;
$$;
