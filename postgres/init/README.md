# `postgres/init/`

Scripts SQL (o `.sh`) que Postgres ejecuta **una sola vez**, en orden
alfabético, **solo si `postgres/data/` está vacía** (es decir, la primera vez
que se crea la base, o después de borrarla para empezar de cero).

Convención de nombres: prefijo numérico de dos dígitos para controlar el
orden.

```
01_esquema.sql   -- CREATE TABLE, constraints, etc.
02_datos.sql     -- INSERT de datos semilla
```

# Funciones definidas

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
