-- ============================================================================
-- ROLES Y PRIVILEGIOS DEL SISTEMA DE BIBLIOTECA
-- Ejecutar después de biblioteca.sql y programacion.sql.
-- ============================================================================

DO $$
DECLARE
    v_role text;
BEGIN
    FOREACH v_role IN ARRAY ARRAY[
        'biblioteca_lector',
        'biblioteca_bibliotecario',
        'biblioteca_administrador',
        'biblioteca_auditor'
    ]
    LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_role) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', v_role);
        ELSE
            EXECUTE format('ALTER ROLE %I NOLOGIN', v_role);
        END IF;
    END LOOP;
END;
$$;

SET search_path TO Biblioteca;

REVOKE ALL ON SCHEMA Biblioteca
    FROM PUBLIC, biblioteca_lector, biblioteca_bibliotecario,
         biblioteca_administrador, biblioteca_auditor;
GRANT USAGE ON SCHEMA Biblioteca
    TO biblioteca_lector, biblioteca_bibliotecario,
       biblioteca_administrador, biblioteca_auditor;

REVOKE ALL ON ALL TABLES IN SCHEMA Biblioteca
    FROM PUBLIC, biblioteca_lector, biblioteca_bibliotecario,
         biblioteca_administrador, biblioteca_auditor;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA Biblioteca
    FROM PUBLIC, biblioteca_lector, biblioteca_bibliotecario,
         biblioteca_administrador, biblioteca_auditor;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA Biblioteca
    FROM PUBLIC, biblioteca_lector, biblioteca_bibliotecario,
         biblioteca_administrador, biblioteca_auditor;

-- Lector y bibliotecario consultan el catálogo; no tienen acceso a tablas.
GRANT SELECT ON Biblioteca.catalogo
    TO biblioteca_lector, biblioteca_bibliotecario;

-- Operaciones del mostrador y gestión de lectores/libros.
GRANT EXECUTE ON PROCEDURE Biblioteca.registrar_prestamo(varchar, varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.registrar_devolucion(integer)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.crear_lector(varchar, varchar, varchar, varchar, varchar, varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.editar_lector(varchar, varchar, varchar, varchar, varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.desactivar_lector(varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.activar_lector(varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.desactivar_libro(varchar)
    TO biblioteca_bibliotecario;
GRANT EXECUTE ON PROCEDURE Biblioteca.activar_libro(varchar)
    TO biblioteca_bibliotecario;

-- Administración de cuentas de personal.
GRANT EXECUTE ON PROCEDURE Biblioteca.crear_personal(varchar, varchar, varchar, varchar, varchar, varchar, varchar)
    TO biblioteca_administrador;
GRANT EXECUTE ON PROCEDURE Biblioteca.editar_personal(varchar, varchar, varchar, varchar, varchar)
    TO biblioteca_administrador;
GRANT EXECUTE ON PROCEDURE Biblioteca.desactivar_personal(varchar)
    TO biblioteca_administrador;
GRANT EXECUTE ON PROCEDURE Biblioteca.activar_personal(varchar)
    TO biblioteca_administrador;

-- Lectura de reportes y actualización de las vistas materializadas.
GRANT SELECT ON Biblioteca.top_prestados, Biblioteca.top_lectores,
                Biblioteca.morosos, Biblioteca.notificacion_mora
    TO biblioteca_auditor;
GRANT EXECUTE ON FUNCTION Biblioteca.refrescar_reporte()
    TO biblioteca_auditor;

-- El historial personal queda pendiente de una rutina que vincule de forma
-- segura la consulta con el lector autenticado.
