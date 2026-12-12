-- ============================================================================
-- ROLES Y PRIVILEGIOS DEL SISTEMA DE BIBLIOTECA
-- Requiere haber corrido antes biblioteca.sql y programacion.sql.
--
-- Uso (desde entorno-docker/, con este archivo copiado en postgres/scripts/):
--   docker compose exec postgres psql -U curso -d curso -f /scripts/roles.sql
--
-- Crea cinco roles con LOGIN, uno por perfil de la aplicación más uno para
-- el login, y les da exactamente lo que cada perfil necesita.
--
-- Contraseñas de los roles (solo para el curso; en un servidor real serían
-- largas, distintas y no estarían en un archivo del repositorio):
--   biblioteca_lector / lector2026
--   biblioteca_bibliotecario / bibliotecario2026
--   biblioteca_administrador / admin2026
--   biblioteca_auditor / auditor2026
--   biblioteca_autenticador / login2026
-- ============================================================================

\set ON_ERROR_STOP on

-- 1. Borrar los roles si ya existen. Un rol con permisos no se deja borrar:
--    DROP OWNED BY le quita primero todo lo que tenga en esta base.
DO $$
DECLARE
    r text;
BEGIN
    FOREACH r IN ARRAY ARRAY['biblioteca_lector', 'biblioteca_bibliotecario',
                             'biblioteca_administrador', 'biblioteca_auditor',
                             'biblioteca_autenticador']
    LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('DROP OWNED BY %I', r);
            EXECUTE format('DROP ROLE %I', r);
        END IF;
    END LOOP;
END;
$$;

-- 2. Los roles. Un rol con LOGIN es lo que en otros motores se llama "usuario".
CREATE ROLE biblioteca_lector        LOGIN PASSWORD 'lector2026';
CREATE ROLE biblioteca_bibliotecario LOGIN PASSWORD 'bibliotecario2026';
CREATE ROLE biblioteca_administrador LOGIN PASSWORD 'admin2026';
CREATE ROLE biblioteca_auditor       LOGIN PASSWORD 'auditor2026';
CREATE ROLE biblioteca_autenticador  LOGIN PASSWORD 'login2026';

-- 3. Entrar al esquema. Sin USAGE, ningún GRANT sobre sus tablas o vistas sirve.
GRANT USAGE ON SCHEMA Biblioteca
    TO biblioteca_lector, biblioteca_bibliotecario,
       biblioteca_administrador, biblioteca_auditor, biblioteca_autenticador;

-- 4. Las funciones y procedimientos nacen ejecutables por PUBLIC (todos).
--    Se quita ese permiso y se da uno por uno.
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA Biblioteca FROM PUBLIC;

-- 5. Procedimientos y funciones con SECURITY DEFINER: corren con los
--    permisos de su dueño (curso), así que quien los llama no necesita
--    permiso sobre las tablas. Fijar search_path evita que alguien los
--    engañe con una tabla homónima en otro esquema.
ALTER PROCEDURE Biblioteca.registrar_prestamo(varchar, varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.registrar_devolucion(integer)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.crear_lector(varchar, varchar, varchar, varchar, varchar, varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.editar_lector(varchar, varchar, varchar, varchar, varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.desactivar_lector(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.activar_lector(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.obtener_lector(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.desactivar_libro(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.activar_libro(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.crear_libro(varchar, varchar, varchar, varchar, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.editar_libro(varchar, varchar, varchar, varchar, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.crear_ejemplar(varchar, smallint, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.editar_ejemplar(varchar, smallint, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.desactivar_ejemplar(varchar, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.activar_ejemplar(varchar, smallint)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;

ALTER PROCEDURE Biblioteca.crear_personal(varchar, varchar, varchar, varchar, varchar, varchar, varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.editar_personal(varchar, varchar, varchar, varchar, varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.desactivar_personal(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER PROCEDURE Biblioteca.activar_personal(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;

ALTER FUNCTION Biblioteca.listar_personal()
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER FUNCTION Biblioteca.listar_lectores()
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER FUNCTION Biblioteca.obtener_personal(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER FUNCTION Biblioteca.existe_libro(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;

ALTER FUNCTION Biblioteca.refrescar_reporte()
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER FUNCTION Biblioteca.historial_lector(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;
ALTER FUNCTION Biblioteca.usuario_login(varchar)
    SECURITY DEFINER SET search_path = Biblioteca, pg_temp;

-- 6. Lector: consulta el catálogo y su historial mediante una rutina; no tiene
--    acceso directo a las tablas.
GRANT SELECT ON Biblioteca.catalogo TO biblioteca_lector;
GRANT EXECUTE ON FUNCTION Biblioteca.historial_lector(varchar)
    TO biblioteca_lector;

-- 7. Bibliotecario: consulta el catálogo y realiza operaciones del mostrador
--    y gestión de lectores/libros únicamente a través de los procedimientos.
GRANT SELECT ON Biblioteca.catalogo TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.registrar_prestamo(varchar, varchar),
                           Biblioteca.registrar_devolucion(integer),
                           Biblioteca.crear_lector(varchar, varchar, varchar, varchar, varchar, varchar),
                           Biblioteca.editar_lector(varchar, varchar, varchar, varchar, varchar),
                           Biblioteca.desactivar_lector(varchar),
                           Biblioteca.activar_lector(varchar),
                           Biblioteca.obtener_lector(varchar),
                           Biblioteca.desactivar_libro(varchar),
                           Biblioteca.activar_libro(varchar),
                           Biblioteca.crear_libro(varchar, varchar, varchar, varchar, smallint),
                           Biblioteca.editar_libro(varchar, varchar, varchar, varchar, smallint),
                           Biblioteca.crear_ejemplar(varchar, smallint, smallint),
                           Biblioteca.editar_ejemplar(varchar, smallint, smallint),
                           Biblioteca.desactivar_ejemplar(varchar, smallint),
                           Biblioteca.activar_ejemplar(varchar, smallint)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON FUNCTION Biblioteca.existe_libro(varchar),
                           Biblioteca.listar_libros(),
                           Biblioteca.listar_lectores(),
                           Biblioteca.listar_ejemplares(varchar),
                           Biblioteca.obtener_ejemplar(varchar, smallint),
                           Biblioteca.historial_lector(varchar)
    TO biblioteca_bibliotecario;

-- 8. Administrador: gestión y consulta protegida de cuentas de personal.
GRANT EXECUTE ON PROCEDURE Biblioteca.crear_personal(varchar, varchar, varchar, varchar, varchar, varchar, varchar),
                           Biblioteca.editar_personal(varchar, varchar, varchar, varchar, varchar),
                           Biblioteca.desactivar_personal(varchar),
                           Biblioteca.activar_personal(varchar)
    TO biblioteca_administrador;
GRANT EXECUTE ON FUNCTION Biblioteca.listar_personal(),
                           Biblioteca.obtener_personal(varchar)
    TO biblioteca_administrador;

-- 9. Auditor: lectura de reportes y actualización de las vistas materializadas.
GRANT SELECT ON Biblioteca.top_prestados, Biblioteca.top_lectores,
                Biblioteca.morosos, Biblioteca.notificacion_mora
    TO biblioteca_auditor;
GRANT EXECUTE ON FUNCTION Biblioteca.refrescar_reporte()
    TO biblioteca_auditor;

-- 10. Autenticador: lo único que hace es leer la cuenta que intenta entrar.
GRANT EXECUTE ON FUNCTION Biblioteca.usuario_login(varchar)
    TO biblioteca_autenticador;

-- Resumen: qué puede hacer cada rol sobre cada tabla o vista del esquema
SELECT grantee AS rol, table_name AS objeto,
       string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privilegios
FROM   information_schema.role_table_grants
WHERE  table_schema = 'biblioteca' AND grantee LIKE 'biblioteca_%'
GROUP BY grantee, table_name
ORDER BY grantee, table_name;