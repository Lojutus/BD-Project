# `postgres/init/`

Scripts SQL (o `.sh`) que Postgres ejecuta **una sola vez**, en orden
alfabético, **solo si `postgres/data/` está vacía** (es decir, la primera vez
que se crea la base, o después de borrarla para empezar de cero).

En esta copia, el orden alfabético es `biblioteca.sql`, `datos-prueba.sql`,
`programacion.sql` y `roles.sql`. El último crea los cinco roles de aplicación
con `LOGIN` y permisos mínimos; requiere que el esquema y sus rutinas ya
existan. La API se conecta directamente con esos roles, todos no-superusuario.


# Rutinas definidas

Las rutinas se encuentran en `programacion.sql`.

## Códigos de error

Todas las instrucciones `RAISE EXCEPTION` de rutinas y triggers definen un
SQLSTATE explícito para que la API pueda traducirlas de forma consistente:

| SQLSTATE | Uso | Respuesta de la API |
|---|---|---|
| `P0001` | Regla de negocio no satisfecha | `422` |
| `23505` | Documento, correo, ISBN o ejemplar duplicado | `409` |
| `P0002` | Lector no encontrado al consultar | `404` |


# Lógica en la base de datos

La implementación declarativa y procedimental se concentra en los scripts de
`postgres/init/`. Los procedimientos son los puntos de entrada previstos para
las operaciones de negocio de la API del M7; las funciones de consulta pueden
usarse para evaluar reglas y diagnóstico, y los triggers protegen las
operaciones realizadas directamente sobre las tablas.

| Objeto | Tipo | Tabla | Evento (triggers) | Regla que implementa |
|---|---|---|---|---|
| `en_mora(p_documento)` | Función | `prestamo` | — | Devuelve verdadero si la cuenta tiene al menos un préstamo abierto cuyo `fecha_limite` es anterior a `CURRENT_DATE`; una fecha límite igual al día actual no implica mora. |
| `prestamos_abiertos(p_documento)` | Función | `prestamo` | — | Cuenta los préstamos de la cuenta cuyo `fecha_devolucion` es `NULL`. |
| `ejemplar_disponible(p_isbn)` | Función | `ejemplar`, `prestamo` | — | Selecciona el menor ejemplar activo que no tenga un préstamo abierto; devuelve `NULL` si no existe o no queda uno disponible. |
| `existe_libro(p_isbn)` | Función | `libro` | — | Indica si existe el ISBN; la API la usa para validar altas y distinguir libros inexistentes sin leer directamente la tabla. |
| `listar_libros()` | Función | `libro` | — | Lista libros activos e inactivos para gestión del bibliotecario. |
| `listar_ejemplares(p_isbn)` | Función | `ejemplar` | — | Lista ejemplares activos e inactivos de un libro. |
| `obtener_ejemplar(p_isbn, p_numero)` | Función | `ejemplar` | — | Consulta un ejemplar por su clave, incluso si está inactivo; solo se concede al rol bibliotecario para la API. |
| `crear_libro(...)`, `editar_libro(...)` | Procedimientos | `libro` | — | Crean o actualizan los datos descriptivos del libro; un libro nuevo inicia activo y sin ejemplares. |
| `desactivar_libro(p_isbn)`, `activar_libro(p_isbn)` | Procedimientos | `libro` | — | Desactivan/reactivan un libro sin borrar los datos ni el historial de préstamos. |
| `crear_ejemplar(...)`, `editar_ejemplar(...)` | Procedimientos | `ejemplar` | — | Crean o actualizan ejemplares; los nuevos inician activos y no se editan si tienen un préstamo abierto. |
| `desactivar_ejemplar(...)`, `activar_ejemplar(...)` | Procedimientos | `ejemplar` | — | Desactivan/reactivan ejemplares sin borrarlos; no se puede desactivar uno prestado. |
| `registrar_prestamo(p_documento, p_isbn)` | Procedimiento | `cuenta`, `libro`, `ejemplar`, `prestamo` | — | Punto de entrada de la API para registrar un préstamo: valida existencia de cuenta y libro, ausencia de mora y disponibilidad de ejemplar; crea el préstamo con fecha actual y límite de 14 días. |
| `registrar_devolucion(p_id_prestamo)` | Procedimiento | `prestamo` | — | Punto de entrada de la API para devolver un préstamo abierto: exige que el préstamo exista y tenga `fecha_devolucion IS NULL`, y establece la fecha de devolución a `CURRENT_DATE`. |
| `listar_personal()`, `obtener_personal(p_documento)` | Funciones | `cuenta`, `usuario` | — | Consultas protegidas para el administrador; solo muestran bibliotecarios y auditores, omiten contraseñas y permiten ver cuentas inactivas. |
| `listar_lectores()` | Función | `cuenta`, `usuario` | — | Consulta protegida para el bibliotecario; lista lectores activos e inactivos sin exponer contraseñas. |
| `obtener_lector(p_documento)` | Procedimiento | `cuenta`, `usuario` | — | Devuelve los datos de un lector sin exponer su contraseña; lanza `P0002` si el documento no corresponde a una cuenta lectora. Los lectores inactivos también se pueden consultar. |
| `validar_prestamo()` | Función | `prestamo` | — | Función ejecutada por el trigger `prestamo_validar`; completa fechas predeterminadas y rechaza préstamos abiertos de cuentas en mora, libros inactivos o ejemplares inactivos. |
| `prestamo_validar` | Trigger | `prestamo` | `BEFORE INSERT` | Invoca `validar_prestamo()` en cada inserción: rellena `fecha_inicio` y `fecha_limite` si son `NULL` y permite registros históricos cerrados. |
| `actualizar_disponibles()` | Función | `libro`, `ejemplar`, `prestamo` | — | Función compartida ejecutada por los triggers; cuenta ejemplares activos sin préstamo abierto. |
| `prestamo_disponibles` | Trigger | `prestamo` | `AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, fecha_devolucion` | Recalcula los libros afectados después de cambios en préstamos. En `UPDATE` recalcula tanto el ISBN anterior como el nuevo. |
| `ejemplar_disponibles` | Trigger | `ejemplar` | `AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, activo` | Recalcula los libros afectados después de cambios en ejemplares o su estado activo. |

`libro.activo` y `ejemplar.activo` son `BOOLEAN NOT NULL DEFAULT true`.
Las bajas del catálogo son lógicas: se usan `desactivar_*` y `activar_*`;
los procedimientos y las consultas de ejemplares expuestas por la API se
conceden al rol `biblioteca_bibliotecario`.
Los préstamos abiertos impiden desactivar o editar un ejemplar, y el trigger de
préstamos rechaza ejemplares inactivos.

Para consultar y agregar datos a la base de datos de forma controlada, de
acuerdo con las reglas del negocio, se implementaron las siguientes funciones:

```sql
en_mora(p_documento varchar)

prestamos_abiertos(p_documento varchar)

ejemplar_disponible(p_isbn varchar)

existe_libro(p_isbn varchar)

listar_ejemplares(p_isbn varchar)

obtener_ejemplar(p_isbn varchar, p_numero smallint)

listar_lectores()

registrar_prestamo(p_documento varchar, p_isbn varchar)

registrar_devolucion( p_id_prestamo integer)

validar_prestamo()

actualizar_disponibles()

```

El documento de programación especifica las reglas del negocio que debe
cumplir cada función. Aquí también se describen para facilitar la consulta.
**La información se encuentra en el archivo `scripts/programacion`.**

## Descripción de las funciones

### `en_mora`

**Regla de negocio:** Determina si una cuenta tiene mora activa. Una cuenta está
en mora cuando tiene al menos un préstamo abierto (fecha_devolucion IS NULL)
cuya fecha_limite ya pasó estrictamente (fecha_limite < CURRENT_DATE).
Si la fecha_limite es HOY, todavía NO está en mora.

### `prestamos_abiertos`

**Regla de negocio:** Cuenta cuántos préstamos abiertos (sin devolver) tiene
actualmente una cuenta. Sirve como apoyo de consulta y diagnóstico.

### `ejemplar_disponible`

**Regla de negocio:** Selecciona un ejemplar activo libre de un libro (ISBN)
para prestarlo. Retorna el menor numero_ejemplar que no tenga un préstamo
abierto, o NULL si el libro no existe o no quedan ejemplares activos disponibles.

### `registrar_prestamo`

**Regla de negocio:** Registra un préstamo nuevo asignando automáticamente un
ejemplar disponible del libro solicitado, con un plazo de 14 días a partir de
hoy.

### `registrar_devolucion`

**Regla de negocio:** Registra la devolución de un préstamo abierto.

### `validar_prestamo`

**Regla de negocio:** Protege la tabla prestamo ante cualquier INSERT, ya sea
que provenga del procedimiento o de un INSERT directo.

### `actualizar_disponibles`

**Regla de negocio:** Mantiene sincronizada la columna desnormalizada
libro.ejemplares_disponibles ante cualquier cambio en prestamo o ejemplar
(INSERT, DELETE o UPDATE de columnas relevantes), contando ejemplares activos
que no tengan préstamo abierto.

# Nota
Si desea correr todos los archivos .sql de init ejecuta

docker compose exec -T postgres sh -c 'for f in /init/*.sql; do [ -f "$f" ] && psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f "$f"; done'