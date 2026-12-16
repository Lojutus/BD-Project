
-- Carga lectores desde CSV, crea su cuenta y un usuario activo de tipo Lector.
-- La contraseña inicial es el documento y se almacena con hash bcrypt.
--
-- Uso desde la raíz de BD-Project:
--   docker compose exec postgres psql -U biblioteca -d biblioteca -v archivo_lectores=/scripts/datos/lectores_semilla.csv -f /scripts/carga-lectores.sql
--
-- Si no se especifica archivo_lectores, carga /scripts/datos/lectores_semilla.csv.
\set ON_ERROR_STOP on
\if :{?archivo_lectores}
\else
    \set archivo_lectores /scripts/datos/lectores_semilla.csv
\endif


CREATE EXTENSION IF NOT EXISTS pgcrypto;
SET search_path TO biblioteca, public;


BEGIN;

TRUNCATE stg_cuenta, stg_linea RESTART IDENTITY;

-- 1. Leer el archivo tal cual: una fila por línea
COPY stg_linea (linea) FROM :'archivo_lectores' WITH (FORMAT text);
DELETE FROM stg_linea WHERE n = 1;          -- encabezado

-- 2. Partir cada línea en sus campos
INSERT INTO stg_cuenta (linea_csv, contenido, num_campos,
                        documento, nombres, apellidos, correo, telefono)
SELECT n, linea,
       array_length(string_to_array(linea, ','), 1),
       trim(split_part(linea, ',', 1)),
       trim(split_part(linea, ',', 2)),
       trim(split_part(linea, ',', 3)),
       lower(trim(split_part(linea, ',', 4))),
       trim(split_part(linea, ',', 5))
FROM stg_linea;

-- 3. Validar (la primera regla que falla da el motivo)
UPDATE stg_cuenta SET motivo = CASE
    WHEN num_campos <> 5                          THEN 'tiene ' || num_campos || ' columnas, se esperaban 5'
    WHEN documento = ''                           THEN 'documento vacío'
    WHEN documento !~ '^[0-9]{8,10}$'             THEN 'documento no numérico o de longitud inválida'
    WHEN nombres = ''                             THEN 'nombres vacío'
    WHEN length(nombres) > 80                     THEN 'nombres excede 80 caracteres'
    WHEN apellidos = ''                           THEN 'apellidos vacío'
    WHEN length(apellidos) > 80                    THEN 'apellidos excede 80 caracteres'
    WHEN correo = ''                              THEN 'correo vacío'
    WHEN correo !~ '^[^@ ]+@[^@ ]+\.[^@ ]+$'      THEN 'correo mal formado'
    WHEN length(correo) > 120                     THEN 'correo excede 120 caracteres'
    WHEN telefono !~ '^[0-9]{10}$'                THEN 'teléfono debe contener exactamente 10 dígitos'
    WHEN EXISTS (SELECT 1 FROM cuenta l WHERE l.documento = stg_cuenta.documento)
                                                  THEN 'documento ya existe'
    WHEN EXISTS (SELECT 1 FROM cuenta l WHERE l.correo = stg_cuenta.correo)
                                                  THEN 'correo ya registrado por otro lector'
END;

-- 4. Duplicados dentro del mismo archivo (por documento o por correo)
UPDATE stg_cuenta SET motivo = 'documento o correo repetido en el archivo'
WHERE motivo IS NULL
  AND EXISTS (SELECT 1 FROM stg_cuenta s2
              WHERE (s2.documento = stg_cuenta.documento OR s2.correo = stg_cuenta.correo)
                AND s2.motivo IS NULL
                AND s2.linea_csv < stg_cuenta.linea_csv);

-- 5. Filas válidas a la tabla final
INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
SELECT documento, nombres, apellidos, correo, telefono
FROM stg_cuenta
WHERE motivo IS NULL;

-- 5.1. Crear el usuario activo de tipo Lector para cada cuenta cargada.
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario, activo)
SELECT documento, crypt(documento, gen_salt('bf')), 'Lector', true
FROM stg_cuenta
WHERE motivo IS NULL;


-- 6. Rechazadas a la bitácora
INSERT INTO rechazo_carga (archivo, linea, contenido, motivo)
SELECT :'archivo_lectores', linea_csv, contenido, motivo
FROM stg_cuenta
WHERE motivo IS NOT NULL;

COMMIT;

-- Resumen de la carga
SELECT count(*) FILTER (WHERE motivo IS NULL)     AS cargadas,
       count(*) FILTER (WHERE motivo IS NOT NULL) AS rechazadas
FROM stg_cuenta;

SELECT linea_csv AS linea, motivo, contenido
FROM stg_cuenta
WHERE motivo IS NOT NULL
ORDER BY linea_csv;
