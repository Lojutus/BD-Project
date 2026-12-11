-- ============================================================================
-- BATERÍA DE PRUEBAS - PROGRAMACIÓN EN BASE DE DATOS (HITOS 4 Y 5)
-- ============================================================================

SET search_path TO Biblioteca;

-- ============================================================================
-- 0. VERIFICACIÓN BASE DE DESNORMALIZACIÓN (consulta de S20)
-- ============================================================================
-- Descripción: Comprueba que tras cargar datos-prueba.sql no existe ningún
-- descuadre en libro.ejemplares_disponibles antes de iniciar las pruebas.
-- Resultado esperado: 0 filas.
SELECT * FROM descuadre;


-- ============================================================================
-- 1. PRUEBAS DE FUNCIONES DE APOYO
-- ============================================================================

-- 1.1 en_mora y prestamos_abiertos sobre todas las cuentas de datos-prueba.sql
-- Descripción: Verifica lectores sin préstamos (Pedro), con préstamos cerrados
-- (Juan, Maria, Ana), con varios abiertos al día (Carlos = 4), caso borde que
-- vence HOY sin mora (Luis) y lector con préstamos vencidos en mora (Elena).
-- Resultado esperado (7 filas):
--   1000000001 | Juan   | mora = f | abiertos = 0
--   1000000002 | Maria  | mora = f | abiertos = 0
--   1000000003 | Carlos | mora = f | abiertos = 4
--   1000000004 | Ana    | mora = f | abiertos = 0
--   1000000005 | Luis   | mora = f | abiertos = 1  (vence hoy -> NO está en mora)
--   1000000006 | Elena  | mora = t | abiertos = 2  (2 préstamos vencidos)
--   1000000007 | Pedro  | mora = f | abiertos = 0
SELECT documento,
       nombres,
       en_mora(documento)            AS mora,
       prestamos_abiertos(documento) AS abiertos
FROM   cuenta
ORDER BY documento;

-- 1.2 ejemplar_disponible sobre todos los libros y un ISBN inexistente
-- Descripción: Comprueba que retorna el menor ejemplar libre o NULL si no hay.
-- Resultado esperado:
--   9781111111111 Cien Anos de Soledad      -> 1
--   9782222222222 1984                      -> 1
--   9783333333333 Fahrenheit 451            -> 1
--   9784444444444 El Hobbit                 -> 1
--   9785555555555 Don Quijote de la Mancha  -> 1  (ejemplar 3 prestado a Luis)
--   9786666666666 Rayuela                   -> 4  (ejemplares 1, 2 y 3 prestados)
--   9787777777777 Ficciones                 -> 4  (ejemplares 1, 2 y 3 prestados)
SELECT isbn,
       titulo,
       ejemplar_disponible(isbn) AS ejemplar_libre
FROM   libro
ORDER BY isbn;

-- Caso borde: ISBN que no existe
-- Resultado esperado: 1 fila con ejemplar_libre = NULL.
SELECT ejemplar_disponible('9780000000000') AS ejemplar_libre;


-- ============================================================================
-- 2. PRUEBAS DEL PROCEDIMIENTO registrar_prestamo
-- ============================================================================

-- 2.1 [DEBE FALLAR] Cuenta inexistente
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL registrar_prestamo('9999999999', '9784444444444');
ROLLBACK;

-- 2.2 [DEBE FALLAR] Libro inexistente
-- Resultado esperado: ERROR indicando que el libro 9780000000000 no existe.
BEGIN;
CALL registrar_prestamo('1000000007', '9780000000000');
ROLLBACK;

-- 2.3 [DEBE FALLAR] Regla de mora: Elena tiene 2 préstamos vencidos
-- Resultado esperado: ERROR indicando que la cuenta 1000000006 está en mora.
BEGIN;
CALL registrar_prestamo('1000000006', '9784444444444');
ROLLBACK;

-- 2.4 [DEBE PASAR] Préstamo limpio: Pedro pide El Hobbit (disponibles 3 -> 2)
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; El Hobbit tiene ejemplares_disponibles = 3.
--   - CALL: NOTICE confirmando préstamo del ejemplar 1.
--   - Después: El Hobbit tiene ejemplares_disponibles = 2; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 3
CALL registrar_prestamo('1000000007', '9784444444444');                       -- NOTICE: ejemplar 1
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 2
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 2.5 [DEBE PASAR - CASO BORDE] Luis vence HOY (no está en mora), puede pedir
-- Resultado esperado:
--   - CALL: NOTICE confirmando préstamo del ejemplar 1 de El Hobbit.
--   - Después: El Hobbit baja de 3 a 2; descuadre = 0 filas.
BEGIN;
CALL registrar_prestamo('1000000005', '9784444444444');                       -- NOTICE: OK
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 2
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 2.6 [DEBE PASAR - SIN LÍMITE DE 3] Carlos tiene 4 abiertos al día y pide un 5to
-- Descripción: Confirma que no hay restricción de máximo 3 préstamos abiertos.
-- Resultado esperado:
--   - CALL: NOTICE confirmando préstamo del ejemplar 1 de El Hobbit.
--   - prestamos_abiertos('1000000003') = 5; descuadre = 0 filas.
BEGIN;
CALL registrar_prestamo('1000000003', '9784444444444');                       -- NOTICE: OK
SELECT prestamos_abiertos('1000000003') AS abiertos_carlos;                   -- 5
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 2.7 [DEBE FALLAR] Libro sin ejemplares disponibles (Cien Anos solo tiene 1)
-- Descripción: Pedro toma el único ejemplar; luego Juan intenta pedir el mismo.
-- Resultado esperado:
--   - Primer CALL: NOTICE OK, ejemplares_disponibles pasa de 1 a 0,
--     ejemplar_disponible('9781111111111') retorna NULL.
--   - Segundo CALL: ERROR indicando que no hay ejemplares disponibles.
BEGIN;
CALL registrar_prestamo('1000000007', '9781111111111');                       -- OK (1 -> 0)
SELECT ejemplares_disponibles, ejemplar_disponible(isbn) AS libre
FROM   libro WHERE isbn = '9781111111111';                                    -- 0 | NULL
CALL registrar_prestamo('1000000001', '9781111111111');                       -- ERROR: sin ejemplares
ROLLBACK;

-- 2.8 Activación e inactivación de libros
-- 2.8.1 [DEBE FALLAR] Desactivar un libro inexistente.
BEGIN;
CALL desactivar_libro('9780000000000');                                       -- ERROR: no existe
ROLLBACK;

-- 2.8.2 [DEBE FALLAR] Activar un libro inexistente.
BEGIN;
CALL activar_libro('9780000000000');                                          -- ERROR: no existe
ROLLBACK;

-- 2.8.3 [DEBE FALLAR] No se puede desactivar dos veces el mismo libro.
BEGIN;
CALL desactivar_libro('9781111111111');
CALL desactivar_libro('9781111111111');                                       -- ERROR: ya desactivado
ROLLBACK;

-- 2.8.4 [DEBE FALLAR] No se puede activar dos veces el mismo libro.
BEGIN;
CALL activar_libro('9781111111111');                                          -- ERROR: ya activo
ROLLBACK;

-- 2.8.5 [DEBE FALLAR] Un libro desactivado se oculta del catálogo y no admite
-- préstamos nuevos.
BEGIN;
CALL desactivar_libro('9781111111111');                                       -- NOTICE: OK
SELECT activo FROM libro WHERE isbn = '9781111111111';                        -- f
SELECT count(*) FROM catalogo WHERE isbn = '9781111111111';                   -- 0
CALL registrar_prestamo('1000000007', '9781111111111');                       -- ERROR: desactivado
ROLLBACK;

-- 2.8.6 [DEBE PASAR] Reactivar el libro permite volver a consultarlo y prestarlo.
BEGIN;
CALL desactivar_libro('9781111111111');                                       -- NOTICE: OK
CALL activar_libro('9781111111111');                                          -- NOTICE: OK
SELECT activo FROM libro WHERE isbn = '9781111111111';                        -- t
SELECT count(*) FROM catalogo WHERE isbn = '9781111111111';                   -- 1
CALL registrar_prestamo('1000000007', '9781111111111');                       -- NOTICE: OK
ROLLBACK;


-- ============================================================================
-- 3. PRUEBAS DEL PROCEDIMIENTO registrar_devolucion
-- ============================================================================

-- 3.1 [DEBE FALLAR] Préstamo inexistente
-- Resultado esperado: ERROR indicando que el préstamo 99999 no existe o ya fue devuelto.
BEGIN;
CALL registrar_devolucion(99999);
ROLLBACK;

-- 3.2 [DEBE FALLAR] Préstamo ya devuelto (id_prestamo = 1, Juan)
-- Resultado esperado: ERROR indicando que el préstamo 1 no existe o ya fue devuelto.
BEGIN;
CALL registrar_devolucion(1);
ROLLBACK;

-- 3.3 [DEBE PASAR] Devolución de préstamo abierto (id 12: Luis devuelve Don Quijote)
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; Don Quijote tiene ejemplares_disponibles = 2.
--   - CALL: NOTICE confirmando devolución del préstamo 12.
--   - Después: fecha_devolucion = CURRENT_DATE; Don Quijote sube a 3; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9785555555555';  -- 2
CALL registrar_devolucion(12);                                                -- NOTICE: OK
SELECT id_prestamo, fecha_devolucion FROM prestamo WHERE id_prestamo = 12;    -- 12 | HOY
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9785555555555';  -- 3
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 3.4 [DEBE PASAR - FLUJO COMPLETO] Elena devuelve sus 2 vencidos (13 y 14) y sale de mora
-- Resultado esperado:
--   - Tras devolver id 13 (Rayuela 1 -> 2): en_mora('1000000006') sigue en t.
--   - Tras devolver id 14 (Ficciones 1 -> 2): en_mora('1000000006') pasa a f.
--   - Luego Elena puede pedir El Hobbit (3 -> 2) y descuadre = 0 filas.
BEGIN;
CALL registrar_devolucion(13);                                                -- OK (Rayuela 1 -> 2)
SELECT en_mora('1000000006') AS sigue_en_mora;                                -- t
CALL registrar_devolucion(14);                                                -- OK (Ficciones 1 -> 2)
SELECT en_mora('1000000006') AS sigue_en_mora;                                -- f
CALL registrar_prestamo('1000000006', '9784444444444');                       -- OK (Hobbit 3 -> 2)
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;


-- ============================================================================
-- 4. PRUEBAS DEL TRIGGER BEFORE INSERT: prestamo_validar
-- ============================================================================

-- 4.1 [DEBE FALLAR] INSERT directo para cuenta en mora (Elena)
-- Descripción: Aunque se salte el procedimiento, el trigger bloquea el préstamo.
-- Resultado esperado: ERROR indicando que la cuenta 1000000006 está en mora.
BEGIN;
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario, fecha_inicio, fecha_limite)
VALUES (1, '9784444444444', '1000000006', CURRENT_DATE, CURRENT_DATE + 14);
ROLLBACK;

-- 4.2 [DEBE PASAR - CASO BORDE] INSERT directo para Luis (vence hoy, sin mora)
-- Resultado esperado: INSERT 0 1; descuadre = 0 filas.
BEGIN;
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario, fecha_inicio, fecha_limite)
VALUES (1, '9784444444444', '1000000005', CURRENT_DATE, CURRENT_DATE + 14);
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 4.3 [DEBE PASAR] INSERT histórico (ya devuelto) para cuenta en mora (Elena)
-- Descripción: Un préstamo que entra ya cerrado (fecha_devolucion IS NOT NULL)
-- no debe bloquearse por mora ni alterar ejemplares_disponibles.
-- Resultado esperado: INSERT 0 1; El Hobbit se mantiene en 3; descuadre = 0 filas.
BEGIN;
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario, fecha_inicio, fecha_limite, fecha_devolucion)
VALUES (1, '9784444444444', '1000000006', CURRENT_DATE - 30, CURRENT_DATE - 20, CURRENT_DATE - 18);
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 3
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 4.4 [DEBE PASAR] INSERT sin fecha_inicio ni fecha_limite (valores por defecto)
-- Descripción: El trigger completa fecha_inicio = HOY y fecha_limite = HOY + 14.
-- Resultado esperado: 1 fila con fecha_inicio = CURRENT_DATE y
-- fecha_limite = CURRENT_DATE + 14 (diferencia = 14).
BEGIN;
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario)
VALUES (1, '9784444444444', '1000000007')
RETURNING id_prestamo, fecha_inicio, fecha_limite, (fecha_limite - fecha_inicio) AS dias_plazo;
ROLLBACK;

-- 4.5 [DEBE FALLAR] El trigger bloquea también el INSERT directo de préstamos
-- para libros desactivados.
BEGIN;
CALL desactivar_libro('9781111111111');
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario)
VALUES (1, '9781111111111', '1000000007');                                    -- ERROR: desactivado
ROLLBACK;


-- ============================================================================
-- 5. PRUEBAS DE TRIGGERS AFTER: prestamo_disponibles y ejemplar_disponibles
--    (Incluyen consulta de verificación descuadre de S20 antes y después)
-- ============================================================================

-- 5.1 [DEBE PASAR] INSERT directo en prestamo decrementa ejemplares_disponibles
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; El Hobbit = 3.
--   - Después: El Hobbit = 2; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 3
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario)
VALUES (1, '9784444444444', '1000000007');
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9784444444444';  -- 2
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 5.2 [DEBE PASAR] UPDATE reabriendo préstamo (fecha_devolucion -> NULL)
-- Descripción: En id 1 (1984, Juan) se anula la devolución.
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; 1984 = 1.
--   - Después: 1984 = 0; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9782222222222';  -- 1
UPDATE prestamo SET fecha_devolucion = NULL WHERE id_prestamo = 1;
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9782222222222';  -- 0
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 5.3 [DEBE PASAR] DELETE de préstamo abierto libera el ejemplar
-- Descripción: Se elimina id 12 (Don Quijote, Luis).
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; Don Quijote = 2.
--   - Después: Don Quijote = 3; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9785555555555';  -- 2
DELETE FROM prestamo WHERE id_prestamo = 12;
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9785555555555';  -- 3
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 5.4 [DEBE PASAR] UPDATE cambiando el libro de un préstamo abierto (id 12)
-- Descripción: Se reasigna id 12 de Don Quijote a El Hobbit ejemplar 1.
-- Ambos libros deben recalcularse.
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; El Hobbit = 3, Don Quijote = 2.
--   - Después: El Hobbit = 2, Don Quijote = 3; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro
WHERE  isbn IN ('9784444444444', '9785555555555')
ORDER BY isbn;                                                                -- Hobbit 3 | Quijote 2
UPDATE prestamo
SET    numero_ejemplar = 1, isbn_libro = '9784444444444'
WHERE  id_prestamo = 12;
SELECT isbn, ejemplares_disponibles FROM libro
WHERE  isbn IN ('9784444444444', '9785555555555')
ORDER BY isbn;                                                                -- Hobbit 2 | Quijote 3
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 5.5 [DEBE PASAR] INSERT y DELETE en tabla ejemplar actualiza ejemplares_disponibles
-- Descripción: Se agrega un segundo ejemplar físico de Cien Anos y luego se borra.
-- Resultado esperado:
--   - Antes: descuadre = 0 filas; Cien Anos = 1.
--   - Tras INSERT ejemplar 2: Cien Anos = 2; descuadre = 0 filas.
--   - Tras DELETE ejemplar 2: Cien Anos = 1; descuadre = 0 filas.
BEGIN;
SELECT * FROM descuadre;                                                      -- 0 filas
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9781111111111';  -- 1
INSERT INTO ejemplar (numero_ejemplar, isbn_libro, estado_ejemplar)
VALUES (2, '9781111111111', 10);
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9781111111111';  -- 2
SELECT * FROM descuadre;                                                      -- 0 filas
DELETE FROM ejemplar WHERE numero_ejemplar = 2 AND isbn_libro = '9781111111111';
SELECT isbn, ejemplares_disponibles FROM libro WHERE isbn = '9781111111111';  -- 1
SELECT * FROM descuadre;                                                      -- 0 filas
ROLLBACK;

-- 5.6 [DEBE PASAR] CRUD lógico de libros y ejemplares y disponibilidad activa
-- Las bajas conservan las filas; ejemplares inactivos no se prestan ni cuentan
-- como disponibles. Todo se revierte al final.
BEGIN;
CALL crear_libro('9790000000000', 'Libro CRUD', 'Autor de prueba',
                 'Pruebas', 2026::smallint);
CALL crear_ejemplar('9790000000000', 1::smallint);
SELECT activo FROM libro WHERE isbn = '9790000000000';                        -- true
SELECT activo FROM ejemplar
WHERE isbn_libro = '9790000000000' AND numero_ejemplar = 1;                   -- true
CALL editar_libro('9790000000000', 'Libro CRUD editado', 'Autor actualizado',
                  'Pruebas', 2025::smallint);
CALL editar_ejemplar('9790000000000', 1::smallint, 8::smallint);
SELECT titulo FROM libro WHERE isbn = '9790000000000';                        -- Libro CRUD editado
SELECT estado_ejemplar FROM ejemplar
WHERE isbn_libro = '9790000000000' AND numero_ejemplar = 1;                   -- 8
SELECT ejemplares_disponibles FROM libro
WHERE isbn = '9790000000000';                                                -- 1

INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
VALUES ('2999999999', 'Prueba', 'CRUD', 'prueba.crud.catalogo@test.com', '2999999999');
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario)
VALUES ('2999999999', 'hash-prueba', 'Lector');
CALL desactivar_ejemplar('9790000000000', 1::smallint);
SELECT activo, ejemplares_disponibles
FROM libro WHERE isbn = '9790000000000';                                      -- true, 0
SELECT activo FROM ejemplar
WHERE isbn_libro = '9790000000000' AND numero_ejemplar = 1;                   -- false
SELECT ejemplar_disponible('9790000000000') IS NULL;                         -- true
SELECT * FROM descuadre WHERE isbn = '9790000000000';                         -- 0 filas
DO $$
BEGIN
    BEGIN
        INSERT INTO prestamo (
            numero_ejemplar, isbn_libro, documento_usuario,
            fecha_inicio, fecha_limite
        )
        VALUES (1, '9790000000000', '2999999999', CURRENT_DATE, CURRENT_DATE + 14);
        RAISE EXCEPTION 'PRUEBA_FALLIDA: se permitió prestar un ejemplar inactivo.';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM = 'PRUEBA_FALLIDA: se permitió prestar un ejemplar inactivo.' THEN
            RAISE;
        END IF;
        IF SQLERRM NOT LIKE 'El ejemplar%' THEN
            RAISE;
        END IF;
    END;
END;
$$;
CALL activar_ejemplar('9790000000000', 1::smallint);
SELECT ejemplares_disponibles FROM libro
WHERE isbn = '9790000000000';                                                -- 1
INSERT INTO prestamo (
    numero_ejemplar, isbn_libro, documento_usuario,
    fecha_inicio, fecha_limite
)
VALUES (1, '9790000000000', '2999999999', CURRENT_DATE, CURRENT_DATE + 14);
DO $$
BEGIN
    BEGIN
        CALL desactivar_ejemplar('9790000000000', 1::smallint);
        RAISE EXCEPTION 'PRUEBA_FALLIDA: se permitió desactivar un ejemplar prestado.';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM = 'PRUEBA_FALLIDA: se permitió desactivar un ejemplar prestado.' THEN
            RAISE;
        END IF;
        IF SQLERRM NOT LIKE 'No se puede desactivar%' THEN
            RAISE;
        END IF;
    END;
END;
$$;
UPDATE prestamo SET fecha_devolucion = CURRENT_DATE
WHERE isbn_libro = '9790000000000' AND numero_ejemplar = 1;
SELECT ejemplares_disponibles FROM libro
WHERE isbn = '9790000000000';                                                -- 1

CALL desactivar_libro('9790000000000');
CALL activar_libro('9790000000000');
ROLLBACK;

-- 5.7 [DEBE FALLAR] ISBN o ejemplar duplicado
-- Resultado esperado: ambas llamadas lanzan SQLSTATE 23505.
BEGIN;
CALL crear_libro('9781111111111', 'Libro duplicado', 'Autor de prueba',
                 'Pruebas', 2026::smallint);
ROLLBACK;

BEGIN;
CALL crear_ejemplar('9781111111111', 1::smallint);
ROLLBACK;


-- ============================================================================
-- HITO 5: ROLES Y PERMISOS (secciones 6 a 16)
-- ============================================================================
-- NOTAS PARA ESTAS PRUEBAS:
--   - datos-prueba.sql NO carga filas en la tabla usuario (solo en cuenta).
--     Cuando una prueba necesita un usuario sobre una cuenta existente, lo
--     inserta al inicio de su propia transacción (se revierte con ROLLBACK).
--   - Las cuentas nuevas usan documentos 2000000001, 2000000002 y 2000000003.
--   - Los hashes son cadenas de prueba; las rutinas no los interpretan.
--   - Se ejecutan con el dueño (curso). Los permisos por rol se verifican
--     aparte, después de correr roles.sql.
--   - HOY = CURRENT_DATE. Los id_prestamo 1 a 14 son los de datos-prueba.sql.
--   - Los ids de préstamos nuevos no se usan (la secuencia no se revierte).


-- ============================================================================
-- 6. PRUEBAS DEL PROCEDIMIENTO crear_personal              Responsable: Jose
-- ============================================================================

-- 6.1 [DEBE FALLAR] Documento ya existente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que ya existe una cuenta con el
-- documento 1000000001 (SQLSTATE 23505).
BEGIN;
CALL crear_personal('1000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
ROLLBACK;

-- 6.2 [DEBE FALLAR] Correo ya existente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que ya existe una cuenta con el correo
-- juan@test.com (SQLSTATE 23505).
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'juan@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
ROLLBACK;

-- 6.3 [DEBE FALLAR] No se permite crear perfiles que no sean personal.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Administrador');
ROLLBACK;

-- 6.4 [DEBE FALLAR] Formato de documento inválido (Responsable: Jose)
-- Descripción: los formatos los validan los CHECK de cuenta.
-- Resultado esperado: ERROR "violates check constraint" sobre cuenta.documento.
BEGIN;
CALL crear_personal('123', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
ROLLBACK;

-- 6.5 [DEBE PASAR] Crear un Bibliotecario (Responsable: Jose)
-- Resultado esperado:
--   - CALL: NOTICE con el documento y el tipo de usuario creado.
--   - 1 fila: cuenta y usuario creados, activo = t y contraseña intacta.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
       u.tipo_usuario, u.activo, (u.contrasena = '$2b$10$hashdeprueba') AS hash_intacto
FROM   cuenta c JOIN usuario u ON u.documento_usuario = c.documento
WHERE  c.documento = '2000000001';
-- 2000000001 | Laura | Rojas | laura@test.com | 3101111111 | Bibliotecario | t | t
ROLLBACK;

-- 6.6 [DEBE PASAR] Crear un Auditor (Responsable: Jose)
-- Resultado esperado: cuenta creada con tipo Auditor y activa.
BEGIN;
CALL crear_personal('2000000002', 'Mario', 'Pardo', 'mario@test.com', '3102222222', '$2b$10$hashdeprueba', 'Auditor');
SELECT c.documento, c.nombres, c.apellidos, u.tipo_usuario, u.activo
FROM   cuenta c JOIN usuario u ON u.documento_usuario = c.documento
WHERE  c.documento = '2000000002';
-- 2000000002 | Mario | Pardo | Auditor | t
ROLLBACK;

-- 6.7 [DEBE PASAR] Consultar personal sin exponer contrasenas
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com',
                    '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
SELECT * FROM listar_personal() WHERE documento = '2000000001';
SELECT * FROM obtener_personal('2000000001');
ROLLBACK;

-- 6.8 [DEBE PASAR] Documento que no es personal
-- Resultado esperado: 0 filas.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario)
VALUES ('1000000001', '$2b$10$hashdeprueba', 'Lector');
SELECT * FROM obtener_personal('1000000001');
ROLLBACK;


-- ============================================================================
-- 7. PRUEBAS DEL PROCEDIMIENTO editar_personal             Responsable: Jose
-- ============================================================================

-- 7.1 [DEBE FALLAR] Cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL editar_personal('9999999999', 'Laura', 'Rojas', 'otro@test.com', '3100000000');
ROLLBACK;

-- 7.2 [DEBE FALLAR] Correo que pertenece a OTRA cuenta (Responsable: Jose)
-- Descripción: Laura intenta quedarse con el correo de Maria.
-- Resultado esperado: ERROR indicando que el correo maria@test.com ya
-- pertenece a otra cuenta (SQLSTATE 23505).
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL editar_personal('2000000001', 'Laura', 'Rojas', 'maria@test.com', '3101111111');
ROLLBACK;

-- 7.3 [DEBE PASAR] Editar datos de contacto (Responsable: Jose)
-- Descripción: solo cambian nombres, apellidos, correo y teléfono; no cambian
-- el tipo de usuario, el estado activo ni la contraseña.
-- Resultado esperado:
--   - CALL: NOTICE confirmando la edición.
--   - 1 fila con los datos nuevos y tipo, activo y contraseña sin cambios.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL editar_personal('2000000001', 'Laura Maria', 'Rojas Diaz', 'laura.nueva@test.com', '3109999999');
SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
       u.tipo_usuario, u.activo, (u.contrasena = '$2b$10$hashdeprueba') AS hash_intacto
FROM   cuenta c JOIN usuario u ON u.documento_usuario = c.documento
WHERE  c.documento = '2000000001';
-- 2000000001 | Laura Maria | Rojas Diaz | laura.nueva@test.com | 3109999999 | Bibliotecario | t | t
ROLLBACK;

-- 7.4 [DEBE PASAR - CASO BORDE] Editar conservando su propio correo (Responsable: Jose)
-- Descripción: el correo no pertenece a OTRA cuenta, así que no es conflicto.
-- Resultado esperado: NOTICE confirmando la edición; teléfono = 3108888888.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL editar_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3108888888');
SELECT documento, correo, telefono FROM cuenta WHERE documento = '2000000001';
-- 2000000001 | laura@test.com | 3108888888
ROLLBACK;

-- 7.5 [DEBE FALLAR] El administrador no puede editar datos de un lector.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario)
VALUES ('1000000001', '$2b$10$hashlector', 'Lector');
CALL editar_personal('1000000001', 'Juan', 'Perez', 'juan.nuevo@test.com', '3001111111');
ROLLBACK;


-- ============================================================================
-- 8. PRUEBAS DE desactivar_personal Y activar_personal     Responsable: Jose
-- ============================================================================

-- 8.1 [DEBE FALLAR] desactivar_personal con cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL desactivar_personal('9999999999');
ROLLBACK;

-- 8.2 [DEBE PASAR] Desactivar una cuenta activa (Responsable: Jose)
-- Resultado esperado:
--   - CALL: NOTICE confirmando.
--   - usuario.activo pasa de t a f.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
SELECT activo FROM usuario WHERE documento_usuario = '2000000001';            -- t
CALL desactivar_personal('2000000001');                                       -- NOTICE: OK
SELECT activo FROM usuario WHERE documento_usuario = '2000000001';            -- f
ROLLBACK;

-- 8.3 [DEBE FALLAR] Desactivar una cuenta que ya está inactiva (Responsable: Jose)
-- Resultado esperado:
--   - Primer CALL: NOTICE OK.
--   - Segundo CALL: ERROR indicando que la cuenta 2000000001 ya está inactiva.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL desactivar_personal('2000000001');                                       -- OK
CALL desactivar_personal('2000000001');                                       -- ERROR: ya inactiva
ROLLBACK;

-- 8.4 [DEBE FALLAR] activar_personal con cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL activar_personal('9999999999');
ROLLBACK;

-- 8.5 [DEBE FALLAR] Activar una cuenta que ya está activa (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 2000000001 ya está activa.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL activar_personal('2000000001');
ROLLBACK;

-- 8.6 [DEBE PASAR - FLUJO COMPLETO] Desactivar y reactivar sin borrar (Responsable: Jose)
-- Resultado esperado:
--   - Tras desactivar: activo = f y la cuenta sigue existiendo (1 fila en cuenta).
--   - Tras activar: activo = t.
BEGIN;
CALL crear_personal('2000000001', 'Laura', 'Rojas', 'laura@test.com', '3101111111', '$2b$10$hashdeprueba', 'Bibliotecario');
CALL desactivar_personal('2000000001');
SELECT activo FROM usuario WHERE documento_usuario = '2000000001';            -- f
SELECT count(*) AS filas_cuenta FROM cuenta WHERE documento = '2000000001';   -- 1
CALL activar_personal('2000000001');
SELECT activo FROM usuario WHERE documento_usuario = '2000000001';            -- t
ROLLBACK;


-- ============================================================================
-- 9. PRUEBAS DEL PROCEDIMIENTO crear_lector                Responsable: Jose
-- ============================================================================

-- 9.1 [DEBE FALLAR] Documento ya existente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que ya existe una cuenta con el
-- documento 1000000001 (SQLSTATE 23505).
BEGIN;
CALL crear_lector('1000000001', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
ROLLBACK;

-- 9.2 [DEBE FALLAR] Correo ya existente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que ya existe una cuenta con el correo
-- pedro@test.com (SQLSTATE 23505).
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'pedro@test.com', '3103333333', '$2b$10$hashdeprueba');
ROLLBACK;

-- 9.3 [DEBE PASAR] Crear un lector (Responsable: Jose)
-- Descripción: el tipo 'Lector' queda fijo en el código (no es parámetro).
-- Resultado esperado:
--   - CALL: NOTICE con el documento.
--   - 1 fila: tipo_usuario = Lector, activo = t y contraseña intacta.
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
       u.tipo_usuario, u.activo, (u.contrasena = '$2b$10$hashdeprueba') AS hash_intacto
FROM   cuenta c JOIN usuario u ON u.documento_usuario = c.documento
WHERE  c.documento = '2000000003';
-- 2000000003 | Sara | Gil | sara@test.com | 3103333333 | Lector | t | t
ROLLBACK;

-- 9.4 [DEBE PASAR] Consultar un lector por documento
-- Resultado esperado: los datos del lector de prueba y activo = t.
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com',
                  '3103333333', '$2b$10$hashdeprueba');
CALL obtener_lector('2000000003', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;

-- 9.5 [DEBE FALLAR] Documento inexistente
-- Resultado esperado: excepción P0002 indicando que no existe la cuenta.
BEGIN;
CALL obtener_lector('9999999999', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;

-- 9.6 [DEBE FALLAR] Una cuenta de personal no es un lector
-- Resultado esperado: excepción P0002 indicando que la cuenta no es lector.
BEGIN;
CALL crear_personal('2000000201', 'Prueba', 'Bibliotecario',
                    'personal.obtener@test.com', '3000000201',
                    '$2b$10$hashdeprueba', 'Bibliotecario');
CALL obtener_lector('2000000201', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;

-- 9.7 [DEBE PASAR] Un lector inactivo sigue siendo consultable
-- Resultado esperado: los datos del lector de prueba y activo = f.
BEGIN;
CALL crear_lector('2000000202', 'Prueba', 'Lector',
                  'lector.inactivo@test.com', '3000000202',
                  '$2b$10$hashdeprueba');
CALL desactivar_lector('2000000202');
CALL obtener_lector('2000000202', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;

-- 9.8 [DEBE FALLAR] Cuenta sin usuario asociado
-- Resultado esperado: excepción P0002 indicando que no tiene usuario asociado.
BEGIN;
INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
VALUES ('2000000203', 'Cuenta', 'Sin usuario', 'sin.usuario@test.com', '3000000203');
CALL obtener_lector('2000000203', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;

-- 9.9 [DEBE FALLAR] Una cuenta de otro tipo tampoco es un lector
-- Resultado esperado: excepción P0002 indicando que la cuenta no es lector.
BEGIN;
INSERT INTO cuenta (documento, nombres, apellidos, correo, telefono)
VALUES ('2000000204', 'Cuenta', 'Administradora', 'administradora.obtener@test.com', '3000000204');
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario)
VALUES ('2000000204', '$2b$10$hashdeprueba', 'Administrador');
CALL obtener_lector('2000000204', NULL, NULL, NULL, NULL, NULL, NULL);
ROLLBACK;


-- ============================================================================
-- 10. PRUEBAS DEL PROCEDIMIENTO editar_lector              Responsable: Jose
-- ============================================================================

-- 10.1 [DEBE FALLAR] Cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL editar_lector('9999999999', 'Sara', 'Gil', 'otro@test.com', '3100000000');
ROLLBACK;

-- 10.2 [DEBE FALLAR] Correo que pertenece a OTRA cuenta (Responsable: Jose)
-- Resultado esperado: ERROR indicando que el correo pedro@test.com ya
-- pertenece a otra cuenta (SQLSTATE 23505).
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
CALL editar_lector('2000000003', 'Sara', 'Gil', 'pedro@test.com', '3103333333');
ROLLBACK;

-- 10.3 [DEBE PASAR] Editar datos de contacto (Responsable: Jose)
-- Resultado esperado:
--   - CALL: NOTICE confirmando la edición.
--   - 1 fila con los datos nuevos y tipo, activo y contraseña sin cambios.
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
CALL editar_lector('2000000003', 'Sara Lucia', 'Gil Mora', 'sara.nueva@test.com', '3108888888');
SELECT c.documento, c.nombres, c.apellidos, c.correo, c.telefono,
       u.tipo_usuario, u.activo, (u.contrasena = '$2b$10$hashdeprueba') AS hash_intacto
FROM   cuenta c JOIN usuario u ON u.documento_usuario = c.documento
WHERE  c.documento = '2000000003';
-- 2000000003 | Sara Lucia | Gil Mora | sara.nueva@test.com | 3108888888 | Lector | t | t
ROLLBACK;

-- 10.4 [DEBE PASAR - CASO BORDE] Editar conservando su propio correo (Responsable: Jose)
-- Resultado esperado: NOTICE confirmando la edición; teléfono = 3107777777.
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
CALL editar_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3107777777');
SELECT documento, correo, telefono FROM cuenta WHERE documento = '2000000003';
-- 2000000003 | sara@test.com | 3107777777
ROLLBACK;


-- ============================================================================
-- 11. PRUEBAS DE desactivar_lector Y activar_lector        Responsable: Jose
--     (datos-prueba.sql no trae filas en usuario: cada prueba las inserta)
-- ============================================================================

-- 11.1 [DEBE FALLAR] desactivar_lector con cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL desactivar_lector('9999999999');
ROLLBACK;

-- 11.2 [DEBE FALLAR] Lector con préstamos abiertos (Carlos tiene 4) (Responsable: Jose)
-- Descripción: primero debe devolverlos.
-- Resultado esperado: ERROR indicando que el lector 1000000003 tiene 4
-- préstamos abiertos.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000003', '$2b$10$hashdeprueba', 'Lector');
CALL desactivar_lector('1000000003');
ROLLBACK;

-- 11.3 [DEBE PASAR - FLUJO COMPLETO] Luis devuelve su único abierto y se desactiva (Responsable: Jose)
-- Descripción: la baja no borra el historial de préstamos.
-- Resultado esperado:
--   - CALL registrar_devolucion(12): NOTICE OK.
--   - CALL desactivar_lector: NOTICE OK; activo = f.
--   - El historial de Luis se conserva (1 préstamo).
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000005', '$2b$10$hashdeprueba', 'Lector');
CALL registrar_devolucion(12);                                                -- OK
CALL desactivar_lector('1000000005');                                         -- NOTICE: OK
SELECT activo FROM usuario WHERE documento_usuario = '1000000005';            -- f
SELECT count(*) AS prestamos_luis FROM prestamo WHERE documento_usuario = '1000000005';  -- 1
ROLLBACK;

-- 11.4 [DEBE PASAR] Lector sin préstamos abiertos pero con historial (Ana) (Responsable: Jose)
-- Resultado esperado:
--   - CALL: NOTICE OK; activo = f.
--   - El historial de Ana se conserva (1 préstamo cerrado).
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000004', '$2b$10$hashdeprueba', 'Lector');
CALL desactivar_lector('1000000004');                                         -- NOTICE: OK
SELECT activo FROM usuario WHERE documento_usuario = '1000000004';            -- f
SELECT count(*) AS prestamos_ana FROM prestamo WHERE documento_usuario = '1000000004';   -- 1
ROLLBACK;

-- 11.5 [DEBE FALLAR] Desactivar un lector que ya está inactivo (Responsable: Jose)
-- Resultado esperado:
--   - Primer CALL: NOTICE OK.
--   - Segundo CALL: ERROR indicando que la cuenta 1000000004 ya está inactiva.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000004', '$2b$10$hashdeprueba', 'Lector');
CALL desactivar_lector('1000000004');                                         -- OK
CALL desactivar_lector('1000000004');                                         -- ERROR: ya inactiva
ROLLBACK;

-- 11.6 [DEBE FALLAR] activar_lector con cuenta inexistente (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 9999999999 no existe.
BEGIN;
CALL activar_lector('9999999999');
ROLLBACK;

-- 11.7 [DEBE FALLAR] Activar un lector que ya está activo (Pedro) (Responsable: Jose)
-- Resultado esperado: ERROR indicando que la cuenta 1000000007 ya está activa.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000007', '$2b$10$hashdeprueba', 'Lector');
CALL activar_lector('1000000007');
ROLLBACK;

-- 11.8 [DEBE PASAR] Reactivar un lector desactivado (Ana) (Responsable: Jose)
-- Resultado esperado:
--   - Tras desactivar: activo = f.
--   - Tras activar: NOTICE OK; activo = t.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000004', '$2b$10$hashdeprueba', 'Lector');
CALL desactivar_lector('1000000004');
SELECT activo FROM usuario WHERE documento_usuario = '1000000004';            -- f
CALL activar_lector('1000000004');                                            -- NOTICE: OK
SELECT activo FROM usuario WHERE documento_usuario = '1000000004';            -- t
ROLLBACK;

-- 11.9 [DEBE FALLAR - REQUIERE LA CONVENCIÓN 15 EN registrar_prestamo] Lector inactivo no recibe préstamos (Responsable: Jose)
-- Descripción: un lector inactivo no puede recibir préstamos. Esta prueba solo
-- pasa cuando registrar_prestamo valida usuario.activo = true (convención 15).
-- Resultado esperado: ERROR indicando que la cuenta 1000000004 está inactiva.
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000004', '$2b$10$hashdeprueba', 'Lector');
CALL desactivar_lector('1000000004');
CALL registrar_prestamo('1000000004', '9784444444444');
ROLLBACK;


-- ============================================================================
-- 12. PRUEBAS DE LA FUNCIÓN historial_lector               Responsable: Miguel
-- ============================================================================
-- Columnas: id_prestamo | isbn | titulo | numero_ejemplar | fecha_inicio |
--           fecha_limite | fecha_devolucion | estado

-- 12.1 Lector con préstamos cerrados (Juan) (Responsable: Miguel)
-- Descripción: todos 'Devuelto', ordenados por fecha_inicio DESC.
-- Resultado esperado (3 filas):
--   3 | 9785555555555 | Don Quijote de la Mancha | 1 | HOY-20 | HOY-10 | HOY-8  | Devuelto
--   2 | 9784444444444 | El Hobbit                | 1 | HOY-30 | HOY-20 | HOY-18 | Devuelto
--   1 | 9782222222222 | 1984                     | 1 | HOY-40 | HOY-30 | HOY-28 | Devuelto
SELECT * FROM historial_lector('1000000001');

-- 12.2 Lector con 4 préstamos abiertos al día (Carlos) (Responsable: Miguel)
-- Resultado esperado (4 filas, todas estado = Activo, fecha_devolucion NULL,
-- fecha_inicio = HOY-5, fecha_limite = HOY+5; el orden entre empates no está
-- definido):
--   7 | 9786666666666 | Rayuela   | 1
--   8 | 9786666666666 | Rayuela   | 2
--   9 | 9787777777777 | Ficciones | 1
--  10 | 9787777777777 | Ficciones | 2
SELECT * FROM historial_lector('1000000003');

-- 12.3 [CASO BORDE] Préstamo que vence HOY (Luis) (Responsable: Miguel)
-- Descripción: vence hoy, todavía NO está en mora.
-- Resultado esperado (1 fila):
--   12 | 9785555555555 | Don Quijote de la Mancha | 3 | HOY-10 | HOY | NULL | Activo
SELECT * FROM historial_lector('1000000005');

-- 12.4 Lector con préstamos vencidos (Elena) (Responsable: Miguel)
-- Resultado esperado (2 filas, ordenadas por fecha_inicio DESC):
--   14 | 9787777777777 | Ficciones | 3 | HOY-20 | HOY-5  | NULL | En mora
--   13 | 9786666666666 | Rayuela   | 3 | HOY-30 | HOY-15 | NULL | En mora
SELECT * FROM historial_lector('1000000006');

-- 12.5 Lector sin préstamos (Pedro) (Responsable: Miguel)
-- Resultado esperado: 0 filas, sin error.
SELECT * FROM historial_lector('1000000007');

-- 12.6 Documento inexistente (Responsable: Miguel)
-- Resultado esperado: 0 filas, sin error.
SELECT * FROM historial_lector('9999999999');

-- 12.7 Aislamiento: cada documento ve solo sus préstamos (Responsable: Miguel)
-- Descripción: la suma de todas las cuentas es 14, el total de datos-prueba.sql.
-- Resultado esperado (7 filas):
--   1000000001 | 3
--   1000000002 | 3
--   1000000003 | 4
--   1000000004 | 1
--   1000000005 | 1
--   1000000006 | 2
--   1000000007 | 0
SELECT c.documento, count(h.id_prestamo) AS filas_historial
FROM   cuenta c
LEFT JOIN LATERAL historial_lector(c.documento) h ON true
GROUP BY c.documento
ORDER BY c.documento;

-- 12.8 [CASO BORDE] El estado cambia con la fecha límite (Luis) (Responsable: Miguel)
-- Descripción: con fecha_limite = HOY es 'Activo'; con fecha_limite = ayer es
-- 'En mora'.
-- Resultado esperado:
--   - Antes del UPDATE: estado = Activo.
--   - Después del UPDATE: estado = En mora.
BEGIN;
SELECT id_prestamo, estado FROM historial_lector('1000000005');               -- 12 | Activo
UPDATE prestamo SET fecha_limite = CURRENT_DATE - 1 WHERE id_prestamo = 12;
SELECT id_prestamo, estado FROM historial_lector('1000000005');               -- 12 | En mora
ROLLBACK;

-- 12.9 [FLUJO] Elena devuelve sus 2 vencidos y ambos pasan a 'Devuelto' (Responsable: Miguel)
-- Resultado esperado (2 filas): 14 | Devuelto y 13 | Devuelto.
BEGIN;
CALL registrar_devolucion(13);
CALL registrar_devolucion(14);
SELECT id_prestamo, estado FROM historial_lector('1000000006');
ROLLBACK;


-- ============================================================================
-- 13. PRUEBAS DE LA FUNCIÓN datos_login                    Responsable: Miguel
--     (datos-prueba.sql no trae filas en usuario: cada prueba las inserta)
-- ============================================================================

-- 13.1 [DEBE PASAR] Cuenta existente (Juan) (Responsable: Miguel)
-- Descripción: retorna solo las 3 columnas contrasena, tipo_usuario y activo.
-- Resultado esperado (1 fila, 3 columnas):
--   $2b$10$hashjuan | Lector | t
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES ('1000000001', '$2b$10$hashjuan', 'Lector');
SELECT * FROM datos_login('1000000001');
ROLLBACK;

-- 13.2 [DEBE PASAR] Cuenta inactiva (Maria) (Responsable: Miguel)
-- Descripción: la función igual la retorna; la API es quien rechaza el login.
-- Resultado esperado (1 fila): $2b$10$hashmaria | Lector | f
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario, activo) VALUES ('1000000002', '$2b$10$hashmaria', 'Lector', false);
SELECT * FROM datos_login('1000000002');
ROLLBACK;

-- 13.3 [DEBE PASAR] Cuenta sin fila en usuario (Pedro) (Responsable: Miguel)
-- Resultado esperado: 0 filas, sin error.
SELECT * FROM datos_login('1000000007');

-- 13.4 [DEBE PASAR] Documento inexistente (Responsable: Miguel)
-- Descripción: 0 filas y no un error, para no revelar qué documentos existen.
-- Resultado esperado: 0 filas, sin error.
SELECT * FROM datos_login('9999999999');

-- 13.5 [DEBE PASAR] Los 4 tipos de usuario (Responsable: Miguel)
-- Descripción: solo salen las cuentas que tienen fila en usuario.
-- Resultado esperado (4 filas):
--   1000000001 | Lector
--   1000000002 | Bibliotecario
--   1000000003 | Administrador
--   1000000004 | Auditor
BEGIN;
INSERT INTO usuario (documento_usuario, contrasena, tipo_usuario) VALUES
('1000000001', '$2b$10$h1', 'Lector'),
('1000000002', '$2b$10$h2', 'Bibliotecario'),
('1000000003', '$2b$10$h3', 'Administrador'),
('1000000004', '$2b$10$h4', 'Auditor');
SELECT c.documento, d.tipo_usuario
FROM   cuenta c
CROSS JOIN LATERAL datos_login(c.documento) d
ORDER BY c.documento;
ROLLBACK;

-- 13.6 [DEBE PASAR] Cuenta creada con crear_personal (Responsable: Miguel)
-- Descripción: el hash guardado es el mismo que recibió el procedimiento.
-- Resultado esperado (1 fila): $2b$10$hashdeprueba | Auditor | t.
BEGIN;
CALL crear_personal('2000000002', 'Mario', 'Pardo', 'mario@test.com', '3102222222', '$2b$10$hashdeprueba', 'Auditor');
SELECT * FROM datos_login('2000000002');
ROLLBACK;

-- 13.7 [DEBE PASAR] Cuenta desactivada con desactivar_lector (Responsable: Miguel)
-- Resultado esperado (1 fila): $2b$10$hashdeprueba | Lector | f
BEGIN;
CALL crear_lector('2000000003', 'Sara', 'Gil', 'sara@test.com', '3103333333', '$2b$10$hashdeprueba');
CALL desactivar_lector('2000000003');
SELECT * FROM datos_login('2000000003');
ROLLBACK;


-- ============================================================================
-- 14. PRUEBAS DE LAS VISTAS (biblioteca.sql)               Responsable: Carlos
--     Nota: datos-prueba.sql no carga filas en usuario, por eso las vistas no
--     deben depender de la tabla usuario para listar morosos.
-- ============================================================================

-- 14.1 catalogo: una fila por libro, ordenada por titulo (Responsable: Carlos)
-- Resultado esperado (7 filas):
--   9782222222222 | 1984                     | George Orwell          | Ficcion  | 1949 | 1
--   9781111111111 | Cien Anos de Soledad     | Gabriel Garcia Marquez | Ficcion  | 1967 | 1
--   9785555555555 | Don Quijote de la Mancha | Miguel de Cervantes    | Clasico  | 1605 | 2
--   9784444444444 | El Hobbit                | J.R.R. Tolkien         | Fantasia | 1937 | 3
--   9783333333333 | Fahrenheit 451           | Ray Bradbury           | Ficcion  | 1953 | 1
--   9787777777777 | Ficciones                | Jorge Luis Borges      | Ficcion  | 1944 | 1
--   9786666666666 | Rayuela                  | Julio Cortazar         | Ficcion  | 1963 | 1
SELECT * FROM catalogo;

-- 14.2 catalogo: solo 6 columnas, sin datos de préstamos ni de lectores (Responsable: Carlos)
-- Resultado esperado: 1 fila con columnas = 6.
SELECT count(*) AS columnas
FROM   information_schema.columns
WHERE  table_schema = 'biblioteca' AND table_name = 'catalogo';

-- 14.3 catalogo toma ejemplares_disponibles de libro (Responsable: Carlos)
-- Descripción: un préstamo nuevo baja el valor porque lo actualiza el trigger.
-- Resultado esperado:
--   - Antes: El Hobbit = 3.
--   - Después de que Pedro pide El Hobbit: El Hobbit = 2.
BEGIN;
SELECT isbn, ejemplares_disponibles FROM catalogo WHERE isbn = '9784444444444';   -- 3
CALL registrar_prestamo('1000000007', '9784444444444');
SELECT isbn, ejemplares_disponibles FROM catalogo WHERE isbn = '9784444444444';   -- 2
ROLLBACK;

-- 14.4 morosos: solo Elena (Responsable: Carlos)
-- Descripción: Luis vence HOY y Carlos tiene fechas futuras, así que no salen.
-- Resultado esperado (1 fila):
--   1000000006 | Elena | Vargas | elena@test.com | 2 | 15
-- (prestamos_en_mora = 2; max_dias_mora = 15, del préstamo 13)
SELECT * FROM morosos;

-- 14.5 morosos: solo 6 columnas (Responsable: Carlos)
-- Resultado esperado: 1 fila con columnas = 6.
SELECT count(*) AS columnas
FROM   information_schema.columns
WHERE  table_schema = 'biblioteca' AND table_name = 'morosos';

-- 14.6 [FLUJO] morosos se actualiza al devolver (Responsable: Carlos)
-- Resultado esperado:
--   - Tras devolver 13: Elena sigue con prestamos_en_mora = 1 y max_dias_mora = 5.
--   - Tras devolver 14: 0 filas.
BEGIN;
CALL registrar_devolucion(13);
SELECT documento, prestamos_en_mora, max_dias_mora FROM morosos;              -- 1000000006 | 1 | 5
CALL registrar_devolucion(14);
SELECT documento, prestamos_en_mora, max_dias_mora FROM morosos;              -- 0 filas
ROLLBACK;

-- 14.7 [CASO BORDE] Orden de morosos y límite de hoy (Responsable: Carlos)
-- Descripción: Luis pasa a mora cuando su fecha_limite es ayer. Se ordena por
-- max_dias_mora DESC.
-- Resultado esperado (2 filas):
--   1000000006 | Elena | Vargas | elena@test.com | 2 | 15
--   1000000005 | Luis  | Torres | luis@test.com  | 1 | 1
BEGIN;
UPDATE prestamo SET fecha_limite = CURRENT_DATE - 1 WHERE id_prestamo = 12;
SELECT * FROM morosos;
ROLLBACK;

-- 14.8 notificacion_mora: una fila por préstamo en mora (Responsable: Carlos)
-- Resultado esperado (2 filas, ordenadas por dias_mora DESC):
--   13 | 1000000006 | Elena | Vargas | elena@test.com | 3006666666 | 9786666666666 | Rayuela   | 3 | HOY-15 | 15
--   14 | 1000000006 | Elena | Vargas | elena@test.com | 3006666666 | 9787777777777 | Ficciones | 3 | HOY-5  | 5
SELECT * FROM notificacion_mora;

-- 14.9 notificacion_mora: solo 11 columnas, sin contraseña (Responsable: Carlos)
-- Resultado esperado: 1 fila con columnas = 11.
SELECT count(*) AS columnas
FROM   information_schema.columns
WHERE  table_schema = 'biblioteca' AND table_name = 'notificacion_mora';

-- 14.10 [FLUJO] notificacion_mora se actualiza al devolver (Responsable: Carlos)
-- Resultado esperado:
--   - Tras devolver 13: 1 fila (id_prestamo = 14, dias_mora = 5).
--   - Tras devolver 14: 0 filas.
BEGIN;
CALL registrar_devolucion(13);
SELECT id_prestamo, dias_mora FROM notificacion_mora;                         -- 14 | 5
CALL registrar_devolucion(14);
SELECT id_prestamo, dias_mora FROM notificacion_mora;                         -- 0 filas
ROLLBACK;


-- ============================================================================
-- 15. PRUEBAS DE LA FUNCIÓN refrescar_reporte              Responsable: Carlos
-- ============================================================================

-- 15.1 Estado inicial de las vistas materializadas (Responsable: Carlos)
-- Descripción: datos-prueba.sql termina con REFRESH de ambas.
-- Resultado esperado top_prestados (7 filas, por num_prestamos DESC, titulo):
--   9785555555555 | Don Quijote de la Mancha | 3
--   9784444444444 | El Hobbit                | 3
--   9787777777777 | Ficciones                | 3
--   9786666666666 | Rayuela                  | 3
--   9782222222222 | 1984                     | 1
--   9783333333333 | Fahrenheit 451           | 1
--   9781111111111 | Cien Anos de Soledad     | 0
SELECT isbn, titulo, num_prestamos FROM top_prestados ORDER BY num_prestamos DESC, titulo;

-- Resultado esperado top_lectores (2 filas, por apellidos, nombres):
--   1000000002 | Maria | Gomez | maria@test.com | 3
--   1000000001 | Juan  | Perez | juan@test.com  | 3
SELECT * FROM top_lectores;

-- 15.2 [DEBE PASAR] Las vistas solo cambian al llamar refrescar_reporte (Responsable: Carlos)
-- Descripción: se insertan 4 préstamos cerrados de Cien Anos para Ana.
-- Resultado esperado:
--   - Antes del refresh: Cien Anos = 0 y top_lectores sigue con 2 filas
--     (Gomez y Perez).
--   - SELECT refrescar_reporte(): NOTICE indicando que los reportes se
--     refrescaron (retorna void).
--   - Después: Cien Anos = 4 y top_lectores = 1 fila:
--     1000000004 | Ana | Rios | ana@test.com | 5
BEGIN;
INSERT INTO prestamo (numero_ejemplar, isbn_libro, documento_usuario, fecha_inicio, fecha_limite, fecha_devolucion) VALUES
(1, '9781111111111', '1000000004', CURRENT_DATE - 60, CURRENT_DATE - 50, CURRENT_DATE - 48),
(1, '9781111111111', '1000000004', CURRENT_DATE - 50, CURRENT_DATE - 40, CURRENT_DATE - 38),
(1, '9781111111111', '1000000004', CURRENT_DATE - 40, CURRENT_DATE - 30, CURRENT_DATE - 28),
(1, '9781111111111', '1000000004', CURRENT_DATE - 30, CURRENT_DATE - 20, CURRENT_DATE - 18);
SELECT titulo, num_prestamos FROM top_prestados WHERE isbn = '9781111111111';  -- Cien Anos | 0
SELECT documento, libros_leidos FROM top_lectores ORDER BY apellidos;          -- Gomez 3 | Perez 3
SELECT refrescar_reporte();                                                    -- NOTICE: refrescados
SELECT titulo, num_prestamos FROM top_prestados WHERE isbn = '9781111111111';  -- Cien Anos | 4
SELECT * FROM top_lectores;                                                    -- 1000000004 | Ana | Rios | ana@test.com | 5
ROLLBACK;

-- 15.3 [DEBE PASAR] Se puede llamar varias veces seguidas (Responsable: Carlos)
-- Resultado esperado: dos NOTICE, sin error.
BEGIN;
SELECT refrescar_reporte();
SELECT refrescar_reporte();
ROLLBACK;


-- ============================================================================
-- 16. VERIFICACIÓN DE LA CONVENCIÓN 9 (SECURITY DEFINER)   Responsables: todos
-- ============================================================================
-- Descripción: lista las rutinas del esquema con prosecdef (SECURITY DEFINER)
-- y si su search_path incluye pg_temp.
-- Resultado esperado (32 filas; pg_temp_en_search_path = t en todas):
--   - prosecdef = t: activar_libro, activar_lector, activar_personal,
--     actualizar_disponibles, crear_lector, crear_personal, desactivar_libro,
--     desactivar_lector, desactivar_personal, editar_lector, editar_personal,
--     refrescar_reporte, registrar_devolucion, registrar_prestamo.
--   - prosecdef = f: actualizar_contacto, cambiar_estado_libro,
--     cambiar_estado_usuario, cerrar_prestamo, cuenta_activa, cuenta_inactiva,
--     en_mora, es_personal, ejemplar_disponible, existe_libro,
--     insertar_cuenta, insertar_prestamo, insertar_usuario, libro_activo,
--     prestamos_abiertos, validacion_cuenta, validacion_documento_correo,
--     validar_prestamo.
SELECT proname,
       prosecdef,
       COALESCE(proconfig::text LIKE '%pg_temp%', false) AS pg_temp_en_search_path
FROM   pg_proc
WHERE  pronamespace = 'biblioteca'::regnamespace
ORDER BY proname;