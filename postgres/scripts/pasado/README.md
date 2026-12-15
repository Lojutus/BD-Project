# Esquema anterior y migración

Esta carpeta conserva una versión anterior del esquema para demostrar el paso
desde una estructura con disponibilidad almacenada hacia el esquema normalizado
actual.

## Archivos

- `biblioteca-antes.sql`: crea el esquema anterior con
  `libro.ejemplares_disponibles`.
- `datos-prueba-antes.sql`: carga datos para probar la migración.
- `../normalizacion.sql`: muestra la evidencia de la redundancia y elimina la
  columna calculada.

El esquema anterior comienza con `DROP SCHEMA Biblioteca CASCADE`. **No lo
ejecutes sobre la base principal**, porque borraría el esquema y sus datos.

## Probar la migración

Usa una base separada:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -c "CREATE DATABASE prueba_migracion;"

docker compose exec postgres psql -U biblioteca -d prueba_migracion \
  -v ON_ERROR_STOP=1 -f /scripts/pasado/biblioteca-antes.sql

docker compose exec postgres psql -U biblioteca -d prueba_migracion \
  -v ON_ERROR_STOP=1 -f /scripts/pasado/datos-prueba-antes.sql

docker compose exec postgres psql -U biblioteca -d prueba_migracion \
  -v ON_ERROR_STOP=1 -f /scripts/normalizacion.sql
```

El script de normalización compara el valor almacenado con el cálculo real,
crea una vista temporal como evidencia y elimina la columna redundante. Para
terminar:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -c "DROP DATABASE prueba_migracion WITH (FORCE);"
```
