# pgAdmin

Este directorio contiene `servers.json`, que registra automáticamente la
conexión al PostgreSQL del entorno Docker. pgAdmin conserva sus sesiones y
conexiones en un volumen nombrado administrado por Docker.

Ejecuta los comandos desde la raíz de `BD-Project`. Las instrucciones de
Docker Compose funcionan igual en Windows, macOS y Linux.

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

Si la contraseña de acceso web cambió y no la recuerdas, o el registro del
servidor quedó desactualizado, elimina el volumen de pgAdmin y recréalo:

```bash
docker compose down -v --remove-orphans
docker compose up -d --force-recreate postgres pgadmin
```

`docker compose down -v` elimina los datos guardados por pgAdmin y las
dependencias de Node. No elimina la base de datos, que está en la carpeta
`postgres/data/`. Para reinicializar PostgreSQL, sigue el procedimiento del
README raíz.
