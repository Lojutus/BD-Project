# Datos CSV

Este directorio contiene archivos CSV usados por los scripts de carga
masiva. Los archivos se montan dentro del contenedor en `/scripts/datos`.

## Archivos disponibles

| Archivo | Contenido |
|---|---|
| `libros_semilla.csv` | Catálogo base válido |
| `lectores_semilla.csv` | Lectores base válidos |
| `libros_semilla_con_errores.csv` | Libros con errores deliberados |
| `lectores_semilla_con_errores.csv` | Lectores con errores deliberados |
| `libros_propios.csv` | Datos adicionales de libros para pruebas |
| `lectores_propio.csv` | Datos adicionales de lectores para pruebas |

## Formato

Libros:

```text
isbn,titulo,autor,categoria,anio_publicacion,ejemplares_disponibles
```

Lectores:

```text
documento,nombres,apellidos,correo,telefono
```

Los scripts separan cada línea por comas, validan tipos y formatos y mantienen
una bitácora de rechazos. Entre las reglas comprobadas están ISBN y documento
de longitud válida, correo, teléfono, año, cantidad de ejemplares y
duplicados.

## Carga

Primero crea las tablas de staging:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -f /scripts/esquema-cargas.sql
```

Luego ejecuta uno o ambos archivos:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -f /scripts/carga-libros.sql

docker compose exec postgres psql -U biblioteca -d biblioteca \
  -f /scripts/carga-lectores.sql
```

Para probar los casos inválidos:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v archivo_libros=/scripts/datos/libros_semilla_con_errores.csv \
  -f /scripts/carga-libros.sql

docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v archivo_lectores=/scripts/datos/lectores_semilla_con_errores.csv \
  -f /scripts/carga-lectores.sql
```

Los archivos con errores no deben cargarse como datos finales: permiten
comprobar qué filas rechaza el proceso y por qué. Las filas válidas de
`libros_propios.csv` y `lectores_propio.csv` pueden usarse como ejemplos para
crear nuevos datasets.
