# Pruebas auxiliares de PostgreSQL

Este directorio reúne pruebas pequeñas que ayudan a verificar casos específicos
del esquema sin depender de la API.

## Archivos

| Archivo | Función |
|---|---|
| `datos-funciones.sql` | Inserta datos mínimos y muestra la estructura de las tablas |
| `pruebas-individuales.sql` | Inserta el mismo conjunto mínimo como ejemplo independiente |

Los archivos usan los mismos identificadores y no deben ejecutarse uno después
del otro sobre la misma base. Se recomienda elegir uno y ejecutarlo sobre una
base de desarrollo recién inicializada.

## Ejecución

Carga un conjunto mínimo:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/pruebas/datos-funciones.sql
```

También puedes usar el archivo alternativo:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/pruebas/pruebas-individuales.sql
```

Los archivos muestran los datos insertados y la estructura de las tablas en la
consola de `psql`. Sirven como punto de partida para crear pruebas específicas
de funciones, procedimientos y restricciones.

Para una batería completa de funciones, procedimientos, triggers y permisos,
consulta [`../pruebas-programacion.sql`](../pruebas-programacion.sql) y
[`../pruebas-permisos.sql`](../pruebas-permisos.sql).