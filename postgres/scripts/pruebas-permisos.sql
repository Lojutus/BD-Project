-- ============================================================================
-- BATERÍA DE PRUEBAS - ROLES Y PRIVILEGIOS
-- Ejecutar como superusuario/propietario después de crear esquema, datos,
-- rutinas y roles. Los errores señalados son resultados esperados.
-- ============================================================================

SET search_path TO Biblioteca;

-- Lector: puede consultar catálogo, pero no tablas, reportes ni escrituras.
SET ROLE biblioteca_lector;
SELECT * FROM catalogo;                                                        -- pasa
SELECT * FROM historial_lector('1000000007');                                 -- pasa
SELECT * FROM listar_lectores();                                               -- falla: permiso
SELECT * FROM libro;                                                           -- falla: permiso
SELECT * FROM morosos;                                                         -- falla: permiso
CALL registrar_prestamo('1000000007', '9784444444444');                       -- falla: permiso
CALL desactivar_libro('9784444444444');                                       -- falla: permiso
SELECT existe_libro('9786666666666');                                          -- falla: permiso
SELECT * FROM obtener_ejemplar('9786666666666', 4::smallint);                 -- falla: permiso
RESET ROLE;

-- Bibliotecario: catálogo, préstamos/devoluciones y gestión operativa.
SET ROLE biblioteca_bibliotecario;
SELECT * FROM catalogo;                                                        -- pasa
SELECT * FROM listar_lectores();                                               -- pasa; sin contrasenas
SELECT * FROM listar_personal();                                               -- falla: permiso
BEGIN;
CALL crear_lector('2000000104', 'Prueba', 'Lector', 'prueba.obtener@test.com',
                  '3000000104', '$2b$10$hashdeprueba');
CALL obtener_lector('2000000104', NULL, NULL, NULL, NULL, NULL, NULL);        -- pasa
ROLLBACK;
BEGIN;
CALL crear_libro('9790000000000', 'Libro CRUD', 'Autor de prueba',
                 'Pruebas', 2026::smallint);                                  -- pasa
SELECT isbn, activo FROM listar_libros()
WHERE isbn = '9790000000000';                                                 -- activo = true
SELECT existe_libro('9790000000000');                                         -- true
CALL crear_ejemplar('9790000000000', 1::smallint);                            -- pasa; activo = true
CALL editar_libro('9790000000000', 'Libro CRUD editado', 'Autor de prueba',
                  'Pruebas', 2025::smallint);                                 -- pasa
CALL editar_ejemplar('9790000000000', 1::smallint, 8::smallint);             -- pasa
SELECT * FROM listar_ejemplares('9790000000000');                             -- activo = true, estado = 8
SELECT * FROM obtener_ejemplar('9790000000000', 1::smallint);                 -- pasa
CALL desactivar_ejemplar('9790000000000', 1::smallint);                       -- pasa; disponibilidad = 0
CALL activar_ejemplar('9790000000000', 1::smallint);                          -- pasa; disponibilidad = 1
CALL desactivar_libro('9790000000000');                                       -- pasa
CALL activar_libro('9790000000000');                                          -- pasa
ROLLBACK;
BEGIN;
CALL desactivar_libro('9781111111111');                                       -- pasa
SELECT * FROM catalogo WHERE isbn = '9781111111111';                          -- 0 filas
CALL activar_libro('9781111111111');                                          -- pasa
SELECT * FROM catalogo WHERE isbn = '9781111111111';                          -- 1 fila
ROLLBACK;
BEGIN;
CALL crear_lector('2000000101', 'Prueba', 'Lector', 'prueba.lector@test.com',
                  '3000000101', '$2b$10$hashdeprueba');                        -- pasa
CALL registrar_prestamo('1000000007', '9784444444444');                       -- pasa
ROLLBACK;
BEGIN;
CALL registrar_devolucion(12);                                                -- pasa
ROLLBACK;
UPDATE libro SET activo = false WHERE isbn = '9781111111111';                 -- falla: permiso
SELECT * FROM morosos;                                                         -- falla: permiso
RESET ROLE;

-- Administrador: gestiona personal, no opera libros/préstamos ni ve reportes.
SET ROLE biblioteca_administrador;
BEGIN;
CALL crear_personal('2000000102', 'Prueba', 'Bibliotecario',
                    'prueba.bibliotecario@test.com', '3000000102',
                    '$2b$10$hashdeprueba', 'Bibliotecario');                   -- pasa
CALL crear_personal('2000000103', 'Prueba', 'Auditor',
                    'prueba.auditor@test.com', '3000000103',
                    '$2b$10$hashdeprueba', 'Auditor');                         -- pasa
CALL editar_personal('2000000103', 'Auditor', 'Prueba',
                     'prueba.auditor.actualizado@test.com', '3000000104');    -- pasa
CALL desactivar_personal('2000000103');                                       -- pasa
CALL activar_personal('2000000103');                                          -- pasa
SELECT * FROM listar_personal();                                              -- pasa; sin contrasena
SELECT * FROM obtener_personal('2000000102');                                 -- pasa; solo esa cuenta
SELECT * FROM listar_lectores();                                               -- falla: permiso
ROLLBACK;
SELECT * FROM usuario;                                                        -- falla: permiso
CALL editar_personal('1000000001', 'Juan', 'Perez',
                     'juan.nuevo@test.com', '3001111111');                    -- falla: no es personal de biblioteca
CALL desactivar_libro('9781111111111');                                       -- falla: permiso
CALL registrar_prestamo('1000000007', '9784444444444');                       -- falla: permiso
SELECT * FROM catalogo;                                                        -- falla: permiso
SELECT * FROM top_prestados;                                                   -- falla: permiso
RESET ROLE;

-- Auditor: consulta reportes y puede refrescarlos; no modifica tablas.
SET ROLE biblioteca_auditor;
SELECT * FROM top_prestados;                                                   -- pasa
SELECT * FROM top_lectores;                                                    -- pasa
SELECT * FROM morosos;                                                         -- pasa
SELECT * FROM notificacion_mora;                                               -- pasa
SELECT * FROM listar_lectores();                                               -- falla: permiso
SELECT refrescar_reporte();                                                    -- pasa
SELECT * FROM prestamo;                                                        -- falla: permiso
CALL registrar_devolucion(12);                                                -- falla: permiso
RESET ROLE;

-- Autenticador: puede consultar el registro de inicio de sesión por correo,
-- pero no leer directamente la tabla de usuarios.
BEGIN;
SET ROLE biblioteca_autenticador;
SELECT * FROM usuario_login('pedro@test.com');                                -- pasa
SELECT * FROM usuario;                                                        -- falla: permiso
ROLLBACK;
