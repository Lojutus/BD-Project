# Pruebas de API con Postman

Este directorio contiene la colección JSON con las pruebas funcionales y de
validación de la API Biblioteca. Puedes importarla y ejecutarla desde Windows,
macOS o Linux; Postman funciona igual en los tres sistemas.

## Archivos

- `BD_Postman_Collection.json`: colección importable en Postman; contiene
  todas las solicitudes y sus pruebas.

La colección cubre login, operaciones por perfil, permisos RBAC y validaciones
de respuestas. Cada solicitud conserva sus pruebas de respuesta.

## Preparación

### Usar una base de datos limpia

Ejecuta la colección únicamente contra una base de desarrollo recién
inicializada. Las pruebas crean y modifican libros, lectores y préstamos, así
que no las ejecutes sobre datos que quieras conservar. Para limpiar y volver a
inicializar PostgreSQL, ejecuta desde la raíz de `BD-Project`:

```bash
docker compose down
docker compose run --rm --entrypoint sh postgres -c "rm -rf /var/lib/postgresql/data/pgdata"
docker compose up -d
```

Este procedimiento elimina irreversiblemente los datos persistidos de
PostgreSQL y los vuelve a crear con los scripts de inicialización. No lo
ejecutes si necesitas conservar la base. Consulta también
[`README.md`](../README.md#reiniciar-postgresql).

 En Postman selecciona **Import** e importa
   `BD_Postman_Collection.json`.

La colección usa estas variables:

| Variable | Valor predeterminado | Uso |
|---|---|---|
| `baseUrl` | `http://localhost:3000` | URL de la API |
| `token` | vacío | Token Bearer guardado por el script de login |

Si cambiaste `NODE_PORT` en `.env`, actualiza `baseUrl` con el puerto elegido.

## Ejecución

Las solicitudes de login guardan automáticamente el token en la variable de
colección `token`. Para probar un perfil, ejecuta primero su solicitud de login
y luego sus solicitudes. También puedes usar **Run collection** para ejecutar
la colección completa en el orden de las carpetas.

Los casos con/sin token comprueban respuestas `401` y `403`. Las validaciones
cubren errores `400`, `404`, `409` y `422`, además de que las respuestas no
expongan detalles SQL.

Las pruebas crean y modifican libros, lectores y préstamos. Reinicializa la
base con los pasos anteriores antes de volver a ejecutar la colección completa.