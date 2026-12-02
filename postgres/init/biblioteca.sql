DROP SCHEMA IF EXISTS Biblioteca CASCADE;
CREATE SCHEMA Biblioteca;
SET search_path TO Biblioteca;

CREATE TABLE cuenta (
    documento  varchar(10)   PRIMARY KEY CHECK (documento ~ '^[0-9]{8,10}$'),
    nombres    varchar(80)   NOT NULL CHECK (nombres <> ''),
    apellidos  varchar(80)   NOT NULL CHECK (apellidos <> ''),
    correo     varchar(120)  NOT NULL UNIQUE CHECK (correo ~ '^[^@ ]+@[^@ ]+\.[^@ ]+$'),
    telefono   varchar(10)   NOT NULL CHECK (telefono ~ '^[0-9]{10}$')
);

CREATE TABLE libro (
    isbn                    varchar(13)   PRIMARY KEY CHECK (isbn ~ '^[0-9]{13}$'),
    titulo                  varchar(200)  NOT NULL CHECK (titulo <> ''),
    autor                   varchar(120)  NOT NULL CHECK (autor <> ''),
    categoria               varchar(40)   NOT NULL CHECK (categoria <> ''),
    anio_publicacion        smallint      NOT NULL CHECK (anio_publicacion BETWEEN 1000 AND 2100),
    ejemplares_disponibles  smallint      NOT NULL DEFAULT 0 CHECK (ejemplares_disponibles >= 0)
);

CREATE TABLE ejemplar(
    numero_ejemplar     smallint        NOT NULL CHECK(numero_ejemplar > 0),
    isbn_libro          varchar(13)     REFERENCES libro(isbn),
    estado_ejemplar     smallint        NOT NULL CHECK(estado_ejemplar BETWEEN 1 AND 10) DEFAULT 10,
    PRIMARY KEY         (numero_ejemplar, isbn_libro) 
);

CREATE TABLE usuario (
    documento_usuario   varchar(10)   PRIMARY KEY  REFERENCES cuenta(documento) ,
    contrasena          varchar(255)  NOT NULL ,
    tipo_usuario        varchar(20)   NOT NULL CHECK(tipo_usuario IN ('Lector','Bibliotecario','Administrador','Auditor')),
    activo              boolean       NOT NULL DEFAULT true   -- Hito 5: baja/inactivación sin DELETE
);

CREATE TABLE prestamo (
    id_prestamo         SERIAL        PRIMARY KEY,
    numero_ejemplar     smallint      NOT NULL,
    isbn_libro          varchar(13)   NOT NULL,
    documento_usuario   varchar(10)   NOT NULL REFERENCES cuenta(documento),
    fecha_inicio        date          NOT NULL,
    fecha_limite        date          NOT NULL,
    fecha_devolucion    date          DEFAULT NULL,
    CHECK               (fecha_limite >= fecha_inicio AND (fecha_devolucion IS NULL OR fecha_devolucion >= fecha_inicio)),
    FOREIGN KEY         (numero_ejemplar, isbn_libro)  REFERENCES ejemplar(numero_ejemplar, isbn_libro)

  
);

CREATE UNIQUE INDEX idx_ejemplar_prestamo_activo 
ON prestamo (numero_ejemplar, isbn_libro) 
WHERE fecha_devolucion IS NULL;

-- copia deliberada de un dato derivado (ver documento de normalización, sección 5)
-- si devuelve filas, la copia se desincronizó del cálculo real
CREATE VIEW descuadre AS
SELECT l.isbn, l.titulo,
       l.ejemplares_disponibles AS guardado,
         (SELECT count(*) FROM ejemplar  e WHERE e.isbn_libro = l.isbn)
       - (SELECT count(*) FROM prestamo p
          WHERE p.isbn_libro = l.isbn AND p.fecha_devolucion IS NULL) AS calculado
FROM   libro l
WHERE  l.ejemplares_disponibles <>
         (SELECT count(*) FROM ejemplar  e WHERE e.isbn_libro = l.isbn)
       - (SELECT count(*) FROM prestamo p
          WHERE p.isbn_libro = l.isbn AND p.fecha_devolucion IS NULL);

CREATE MATERIALIZED VIEW top_prestados AS
SELECT l.isbn, l.titulo, count(pr.id_prestamo) AS num_prestamos
FROM   libro l
LEFT JOIN prestamo pr ON pr.isbn_libro = l.isbn
GROUP BY l.isbn, l.titulo
ORDER BY num_prestamos DESC
FETCH FIRST 20 ROWS WITH TIES;

CREATE MATERIALIZED VIEW top_lectores AS
WITH leidos AS (
    SELECT c.documento, c.nombres, c.apellidos, c.correo,
           count(pr.id_prestamo) AS libros_leidos
    FROM cuenta c
    LEFT JOIN prestamo pr ON pr.documento_usuario = c.documento
                          AND pr.fecha_devolucion IS NOT NULL
    GROUP BY c.documento, c.nombres, c.apellidos
)
SELECT documento, nombres, apellidos, correo, libros_leidos
FROM leidos
WHERE libros_leidos = (SELECT max(libros_leidos) FROM leidos)
ORDER BY apellidos, nombres;


-- ============================================================================
-- VISTAS DEL HITO 5 (ROLES Y PERMISOS)                  Responsable: Carlos
-- ============================================================================
--
-- CONVENCIONES PARA ESTA SECCIÓN:
--   1. Vistas NORMALES (CREATE OR REPLACE VIEW), no materializadas: morosos y
--      notificacion_mora dependen de CURRENT_DATE y deben estar siempre al día.
--      Una vista materializada guardaría el resultado del día en que se refrescó
--      y además quedaría vacía porque se crea antes de cargar datos-prueba.sql.
--   2. Las vistas no exponen nunca usuario.contrasena.
--   3. Los permisos (GRANT SELECT) NO van aquí: van en roles.sql, que se
--      ejecuta después de biblioteca.sql y programacion.sql.
--   4. La mora se define igual que en en_mora(): fecha_devolucion IS NULL y
--      fecha_limite < CURRENT_DATE (si la fecha límite es HOY, aún no hay mora).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Vista: catalogo                                       Responsable: Carlos
-- Rol que la lee: biblioteca_lector y biblioteca_bibliotecario.
-- Propósito: catálogo público de libros con su disponibilidad, para que el
-- lector lo consulte sin tener acceso a la tabla libro.
-- Debe retornar una fila por libro con las columnas:
--   isbn, titulo, autor, categoria, anio_publicacion, ejemplares_disponibles.
-- Reglas:
--   - Tomar ejemplares_disponibles de libro (lo mantiene el trigger
--     actualizar_disponibles; no recalcular).
--   - Ordenar por titulo.
--   - No incluir datos de préstamos ni de lectores.
-- ----------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- Vista: morosos                                        Responsable: Carlos
-- Rol que la lee: biblioteca_auditor.
-- Propósito: reporte "lista de usuarios morosos" (sección 3.1): usuarios con al
-- menos un préstamo vencido y no devuelto.
-- Debe retornar una fila por usuario moroso con las columnas:
--   documento, nombres, apellidos, correo,
--   prestamos_en_mora  (cantidad de préstamos vencidos y abiertos),
--   max_dias_mora      (días de mora del préstamo más atrasado:
--                       CURRENT_DATE - fecha_limite mínima).
-- Reglas:
--   - Usar la misma condición de mora de la convención 4.
--   - Ordenar por max_dias_mora DESC, luego apellidos, nombres.
-- ----------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- Vista: notificacion_mora                              Responsable: Carlos
-- Rol que la lee: biblioteca_auditor.
-- Propósito: reporte "notificación de préstamos en mora" (sección 3.1). La GUI
-- muestra esta lista con el botón "Enviar notificación" (sin acción real).
-- Debe retornar una fila POR PRÉSTAMO en mora con las columnas:
--   id_prestamo, documento, nombres, apellidos, correo, telefono,
--   isbn, titulo, numero_ejemplar, fecha_limite,
--   dias_mora (CURRENT_DATE - fecha_limite).
-- Reglas:
--   - Misma condición de mora de la convención 4.
--   - Ordenar por dias_mora DESC.
-- ----------------------------------------------------------------------------