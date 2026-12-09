# `postgres/init/`

Scripts SQL (o `.sh`) que Postgres ejecuta **una sola vez**, en orden
alfabético, **solo si `postgres/data/` está vacía** (es decir, la primera vez
que se crea la base, o después de borrarla para empezar de cero).

En esta copia, el orden alfabético es `biblioteca.sql`, `datos-prueba.sql`,
`programacion.sql` y `roles.sql`. El último crea los roles de perfil y concede
los permisos mínimos; requiere que el esquema y sus rutinas ya existan.
Los perfiles son roles `NOLOGIN`; la API debe conectarse con cuentas dedicadas
y asumir el rol de perfil correspondiente.


# Funciones definidas

*La información se encuentra en el archivo `programacion.sql`.**

# Lógica en la base de datos

La implementación declarativa y procedimental se concentra en
`postgres/init/programacion.sql`. Los procedimientos son los puntos de entrada
previstos para las operaciones de negocio de la API del M7; las funciones de
consulta pueden usarse para evaluar reglas y diagnóstico, y los triggers
protegen las operaciones realizadas directamente sobre las tablas.

| Objeto | Tipo | Tabla | Evento (triggers) | Regla que implementa |
|---|---|---|---|---|
| `en_mora(p_documento)` | Función | `prestamo` | — | Devuelve verdadero si la cuenta tiene al menos un préstamo abierto cuyo `fecha_limite` es anterior a `CURRENT_DATE`; una fecha límite igual al día actual no implica mora. |
| `prestamos_abiertos(p_documento)` | Función | `prestamo` | — | Cuenta los préstamos de la cuenta cuyo `fecha_devolucion` es `NULL`. |
| `ejemplar_disponible(p_isbn)` | Función | `ejemplar`, `prestamo` | — | Selecciona el menor número de ejemplar libre para el ISBN, excluyendo ejemplares con préstamos abiertos; devuelve `NULL` si no existe el libro o no quedan ejemplares disponibles. |
| `registrar_prestamo(p_documento, p_isbn)` | Procedimiento | `cuenta`, `libro`, `ejemplar`, `prestamo` | — | Punto de entrada de la API para registrar un préstamo: valida existencia de cuenta y libro, ausencia de mora y disponibilidad de ejemplar; crea el préstamo con fecha actual y límite de 14 días. |
| `registrar_devolucion(p_id_prestamo)` | Procedimiento | `prestamo` | — | Punto de entrada de la API para devolver un préstamo abierto: exige que el préstamo exista y tenga `fecha_devolucion IS NULL`, y establece la fecha de devolución a `CURRENT_DATE`. |
| `validar_prestamo()` | Función | `prestamo` | — | Función ejecutada por el trigger `prestamo_validar`; completa fechas predeterminadas y rechaza préstamos abiertos de cuentas en mora. |
| `prestamo_validar` | Trigger | `prestamo` | `BEFORE INSERT` | Invoca `validar_prestamo()` en cada inserción: rellena `fecha_inicio` y `fecha_limite` si son `NULL` y permite registros históricos cerrados. |
| `actualizar_disponibles()` | Función | `libro`, `ejemplar`, `prestamo` | — | Función compartida ejecutada por los triggers de disponibilidad; recalcula `libro.ejemplares_disponibles` como total de ejemplares menos préstamos abiertos. |
| `prestamo_disponibles` | Trigger | `prestamo` | `AFTER INSERT OR DELETE OR UPDATE OF isbn_libro, fecha_devolucion` | Recalcula los libros afectados después de cambios en préstamos. En `UPDATE` recalcula tanto el ISBN anterior como el nuevo. |
| `ejemplar_disponibles` | Trigger | `ejemplar` | `AFTER INSERT OR DELETE OR UPDATE OF isbn_libro` | Recalcula los libros afectados después de cambios en los ejemplares. En `UPDATE` recalcula tanto el ISBN anterior como el nuevo. |

Para consultar y agregar datos a la base de datos de forma controlada, de
acuerdo con las reglas del negocio, se implementaron las siguientes funciones:

```sql
en_mora(p_documento varchar)

prestamos_abiertos(p_documento varchar)

ejemplar_disponible(p_isbn varchar)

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

**Regla de negocio:** Selecciona un ejemplar libre de un libro (ISBN) para
prestarlo. Retorna el menor numero_ejemplar que no tenga un préstamo abierto
en prestamo, o NULL si el libro no existe o todos sus ejemplares están
prestados.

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
(INSERT, DELETE o UPDATE de columnas relevantes), usando la fórmula exacta:
total de ejemplares del libro menos préstamos abiertos del libro.
