# pgAdmin

Este directorio contiene `servers.json`, que registra automáticamente la
conexión al PostgreSQL del entorno Docker. pgAdmin conserva sus sesiones y
conexiones en un volumen nombrado administrado por Docker.

## Acceso

1. Inicia los servicios:

   ```bash
   docker compose up -d postgres pgadmin
   ```

2. Abre `http://localhost:5050`.
3. Inicia sesión con:
   - Usuario: `estudiante@curso.edu.co`
   - Contraseña: `biblioteca`
4. Abre el servidor **biblioteca - PostgreSQL**.
5. Cuando pgAdmin solicite la contraseña del servidor, usa `biblioteca`.

La conexión usa el nombre interno `postgres`, no `localhost`, porque ambos
contenedores forman parte de la misma red de Docker.

## Datos de conexión

| Campo | Valor |
|---|---|
| Host | `postgres` |
| Puerto | `5432` |
| Base mantenedora | `biblioteca` |
| Usuario | `biblioteca` |
| Contraseña | `biblioteca` |

Los valores pueden modificarse en `.env` antes de iniciar Docker Compose.

## Restablecer pgAdmin

Si la contraseña o el registro del servidor quedó desactualizado:

```bash
docker compose down -v --remove-orphans
docker compose up -d --force-recreate postgres pgadmin
```

`docker compose down -v` elimina también los datos guardados por pgAdmin. Si
solo quieres reconstruir PostgreSQL, consulta el README raíz para preservar
los datos que necesites.
