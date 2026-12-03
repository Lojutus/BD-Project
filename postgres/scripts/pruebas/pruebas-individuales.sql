SET search_path TO Biblioteca;

-- Aqui voy a probar  las funciones que hice ( Soy jose )
-- comando:
-- docker compose exec postgres psql -U biblioteca -d biblioteca -f /init/biblioteca.sql
--- docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/pruebas/pruebas-individuales.sql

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

--a probar:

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
    INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario , activo)
    VALUES (p_documento, p_contrasena, p_tipo_usuario, true);

    RAISE NOTICE 'Cuenta creada: % - Tipo: %', p_documento, p_tipo_usuario;
END;
$$;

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
$$;CREATE OR REPLACE PROCEDURE crear_lector(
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
--pruebas:
--administrativos
-- Crear un nuevo personal
CALL crear_personal('12345678','Jose','Lopez','jose.lopez@example.com','1234567890','hashed_password','Bibliotecario');
SELECT * FROM cuenta WHERE documento = '12345678'; -- Verificar la creación

-- Editar el personal existente

CALL editar_personal('12345678','Jose Luis','Lopez','jose.luis.lopez@example.com',NULL);

SELECT * FROM cuenta where documento = '12345678'; -- Verificar los cambios


--- Desactivar el personal
CALL desactivar_personal('12345678');
SELECT activo FROM usuario WHERE documento_usuario = '12345678'; -- Verificar que activo = false

--- Activar el personal
CALL activar_personal('12345678');
SELECT activo FROM usuario WHERE documento_usuario = '12345678'; -- Verificar que activo = true





-- lectores
-- Crear un nuevo lector
CALL crear_lector('87654321','Maria','Gomez','maria.gomez@example.com','0987654321','hashed_password');
SELECT * FROM cuenta WHERE documento = '87654321'; -- Verificar la creación


-- Editar el lector existente
CALL editar_lector('87654321','Maria Fernanda','Gomez',NULL,'1234567890');
SELECT * FROM cuenta WHERE documento = '87654321'; -- Verificar los cambios

-- Desactivar el lector
CALL desactivar_lector('87654321');
SELECT activo FROM usuario WHERE documento_usuario = '87654321'; -- Verificar que activo = false

-- Activar el lector
CALL activar_lector('87654321');
SELECT activo FROM usuario WHERE documento_usuario = '87654321'; -- Verificar que activo = true
