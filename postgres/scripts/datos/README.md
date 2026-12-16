# Datos CSV

Este directorio contiene archivos CSV usados por los scripts de carga
masiva. Los archivos se montan dentro del contenedor en `/scripts/datos`.

Ejecuta los comandos desde la raíz de `BD-Project`. Docker Compose permite
usar estas mismas instrucciones en Windows, macOS y Linux.

## Archivos disponibles

| Archivo | Contenido |
|---|---|
| `libros_semilla.csv` | Catálogo base válido |
| `lectores_semilla.csv` | Lectores base válidos |
| `libros_semilla_con_errores.csv` | Libros con errores deliberados |
| `lectores_semilla_con_errores.csv` | Lectores con errores deliberados |

## Formato

Libros:

```text
isbn,titulo,autor,categoria,anio_publicacion,ejemplares_disponibles
```

Lectores:

```text
documento,nombres,apellidos,correo,telefono
```

Los scripts separan cada línea por comas y mantienen una bitácora de rechazos.
Validan columnas requeridas y longitudes, ISBN y documento, correo, teléfono
de exactamente 10 dígitos, año, cantidad de ejemplares y duplicados. Estos
CSV no admiten comas dentro de campos entrecomillados.

Los documentos de `lectores_semilla.csv` van de `1000000101` a `1000000120`
para no coincidir con las cuentas de prueba `1000000001` a `1000000010` que
crea `postgres/init/datos-prueba.sql`.

Al cargar lectores, cada fila válida crea una cuenta y su usuario activo con
`tipo_usuario = 'Lector'`. La contraseña inicial es el documento; la base la
guarda con hash bcrypt. En los libros, `ejemplares_disponibles` es la cantidad
de copias físicas que se van a crear: la carga crea un ejemplar activo por
copia y sincroniza con ellos la disponibilidad del libro.

## Carga

Primero crea las tablas de staging:

```bash
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/esquema-cargas.sql
```

Luego ejecuta uno o ambos archivos:

```bash
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/carga-libros.sql
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/carga-lectores.sql
```

Para probar los casos inválidos:

```bash
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -v archivo_libros=/scripts/datos/libros_semilla_con_errores.csv -f /scripts/carga-libros.sql
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -v archivo_lectores=/scripts/datos/lectores_semilla_con_errores.csv -f /scripts/carga-lectores.sql
```
