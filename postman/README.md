# Pruebas de API con Postman

Este directorio contiene las pruebas funcionales y de validación de la API
Biblioteca. La colección organiza los casos por perfil (`Lector`,
`Bibliotecario`, `Administrador` y `Auditor`) y verifica operaciones válidas,
autenticación, permisos RBAC y respuestas de error.

## Archivos

- `BD_Postman_Collection.json`: colección importable en Postman.
- `collections/`: representación de la colección usada por el workspace de
  Postman, con solicitudes individuales en YAML.
- `globals/workspace.globals.yaml`: variables globales del workspace.
- `.postman/resources.yaml`: configuración de recursos del workspace.

La colección JSON incluye 439 solicitudes. La representación YAML contiene
una versión más extensa con 727 solicitudes organizadas por carpetas.

## Preparación

1. Inicia PostgreSQL y la API:

   ```bash
   docker compose up -d postgres node
   ```

2. Confirma que la API responde:

   ```bash
   curl http://localhost:3000/openapi.json
   ```

3. En Postman importa `BD_Postman_Collection.json` o abre el workspace que
   contiene `collections/`.

La colección usa estas variables:

| Variable | Valor predeterminado | Uso |
|---|---|---|
| `baseUrl` | `http://localhost:3000` | URL de la API |
| `token` | vacío | Token Bearer obtenido al iniciar sesión |

## Ejecución

1. Ejecuta una solicitud de login del perfil que quieras probar.
2. Copia el valor `token` de la respuesta a la variable `token`.
3. Ejecuta una solicitud individual o usa Collection Runner.

Los casos con/sin token comprueban respuestas `401` y `403`. Las validaciones
también cubren errores `400`, `404`, `409` y `422`, además de la ausencia de
detalles SQL en las respuestas.

Para ejecutar toda la colección:

- selecciona **Run collection**;
- conserva el orden de las carpetas de autenticación;
- usa una base recién inicializada si vas a ejecutar altas, bajas o cambios;
- revisa los resultados de los tests incluidos en cada solicitud.

Las pruebas modifican datos en varios casos. Ejecutarlas sobre una base
existente puede alterar libros, lectores, personal y préstamos; usa una base
de desarrollo o restaura el entorno cuando sea necesario.