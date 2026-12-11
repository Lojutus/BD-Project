# API del proyecto Biblioteca

API REST en Node.js sobre el esquema `biblioteca` de `BD-Project\postgres\init`.
Las conexiones usan los cinco roles de `roles.sql`; ninguno utiliza el usuario
administrador de PostgreSQL.

## Arranque

Abre PowerShell en la carpeta que contiene `BD-Project` y ejecuta:

```powershell
cd .\BD-Project
docker compose up -d
docker compose ps
docker compose logs -f node
```

Espera a que los logs de Node indiquen que verificó los cinco roles y que la
API está disponible. `docker compose logs -f node` muestra los logs en vivo;
presiona `Ctrl+C` para salir de esa vista sin detener los contenedores.

Luego abre estas direcciones en el navegador:

- **Documentación interactiva (Scalar):** http://localhost:3000/docs
- **Especificación OpenAPI JSON:** http://localhost:3000/openapi.json

El puerto predeterminado es `3000`. Si configuraste `NODE_PORT`, sustituye
`3000` por ese puerto en ambas direcciones.

Si `/docs` no carga, revisa `docker compose ps` y los mensajes de
`docker compose logs -f node`. La API no empieza a escuchar hasta que conecta
los cinco pools de PostgreSQL con roles no-superusuario.

La API lee `PGHOST`, `PGPORT` y `PGDATABASE` del entorno y, para cada perfil,
`DB_USUARIO_<PERFIL>` y `DB_CLAVE_<PERFIL>`. Si no se proporcionan, usa los
nombres y contraseñas de desarrollo declarados en `roles.sql`.

Al iniciar, valida cada pool consultando `pg_roles` y aborta si una conexión
corresponde a un superusuario. El `search_path` de todos los pools es
`biblioteca`.

## Rutas implementadas

| Ruta | Acceso | Operación en PostgreSQL |
|---|---|---|
| `POST /login` | Público | Verifica correo y contraseña de una cuenta |
| `POST /logout` | Público | Descarta el token de sesión |
| `GET /libros`, `GET /libros/{isbn}` | Lector, bibliotecario | Consulta la vista `catalogo` |
| `GET /prestamos/mis` | Lector | Llama `historial_lector` con el documento de la sesión |
| `GET /lectores` | Bibliotecario | Llama `listar_lectores()`; incluye lectores inactivos y no expone contraseñas |
| `GET /lectores/{documento}` | Bibliotecario | Llama `obtener_lector(documento)` |
| `GET /reportes/top-prestados`, `/top-lectores`, `/morosos`, `/notificacion-mora` | Auditor | Consulta las vistas de reportes |
| `POST /reportes/refrescar` | Auditor | Llama `refrescar_reporte()` |
| `GET /personal` | Administrador | Llama `listar_personal()` |
| `GET /personal/{documento}` | Administrador | Llama `obtener_personal(documento)` |
| `POST /personal` | Administrador | Llama `crear_personal(...)`; la contraseña llega hasheada con bcrypt |
| `PUT /personal/{documento}` | Administrador | Llama `editar_personal(documento, ...)` |
| `DELETE /personal/{documento}` | Administrador | Llama `desactivar_personal(documento)` |
| `PATCH /personal/{documento}/activar` | Administrador | Llama `activar_personal(documento)` |
| `GET /ejemplares?isbn={isbn}` | Bibliotecario | Llama `listar_ejemplares(isbn)`; usa `existe_libro(isbn)` para responder 404 cuando corresponde |
| `GET /ejemplares/{isbn}/{numero}` | Bibliotecario | Llama `obtener_ejemplar(isbn, numero)` |
| `POST /ejemplares` | Bibliotecario | Valida existencia con `existe_libro`, consulta duplicados con `obtener_ejemplar` y llama `crear_ejemplar(...)` |
| `PUT /ejemplares/{isbn}/{numero}` | Bibliotecario | Consulta y devuelve el ejemplar con `obtener_ejemplar`; modifica estado con `editar_ejemplar(...)` |
| `DELETE /ejemplares/{isbn}/{numero}` | Bibliotecario | Consulta con `obtener_ejemplar`; llama `desactivar_ejemplar(...)` para la baja lógica |
| `PATCH /ejemplares/{isbn}/{numero}/activar` | Bibliotecario | Consulta con `obtener_ejemplar`; llama `activar_ejemplar(...)` |
| `DELETE /libros/{isbn}` | Bibliotecario | Llama `desactivar_libro` |
| `POST /prestamos` | Bibliotecario | Llama `registrar_prestamo(documento, isbn)` |
| `POST /prestamos/{id}/devolucion` | Bibliotecario | Llama `registrar_devolucion(id)` |

Las rutas no leen, insertan ni actualizan directamente las tablas protegidas.
Las validaciones y operaciones de datos de ejemplares se resuelven mediante
funciones y procedimientos de `postgres/init/programacion.sql`; Node conserva
solo la validación del formato HTTP y la conversión de resultados a respuestas.
Las consultas de personal usan funciones `SECURITY DEFINER` que excluyen la
contraseña y solo conceden `EXECUTE` al administrador. La base asigna el
ejemplar al registrar un préstamo y aplica sus reglas de negocio. La gestión
de ejemplares es exclusiva del bibliotecario: permite consultar, crear,
editar el estado físico y activar/desactivar copias. Las bajas son lógicas;
la base impide editar o desactivar ejemplares con préstamos abiertos. La API
valida los formatos de ISBN, número (1–32767) y estado físico (1–10).

## Configuración de desarrollo

| Variable | Valor predeterminado | Uso |
|---|---|---|
| `PGHOST` | `localhost` | Host de PostgreSQL |
| `PGPORT` | `5432` | Puerto de PostgreSQL |
| `PGDATABASE` | `biblioteca` | Base de datos |
| `DB_USUARIO_AUTENTICADOR` / `DB_CLAVE_AUTENTICADOR` | `biblioteca_autenticador` / `login2026` | Pool de login |
| `DB_USUARIO_LECTOR` / `DB_CLAVE_LECTOR` | `biblioteca_lector` / `lector2026` | Pool de lector |
| `DB_USUARIO_BIBLIOTECARIO` / `DB_CLAVE_BIBLIOTECARIO` | `biblioteca_bibliotecario` / `bibliotecario2026` | Pool de bibliotecario |
| `DB_USUARIO_ADMINISTRADOR` / `DB_CLAVE_ADMINISTRADOR` | `biblioteca_administrador` / `admin2026` | Pool de administrador |
| `DB_USUARIO_AUDITOR` / `DB_CLAVE_AUDITOR` | `biblioteca_auditor` / `auditor2026` | Pool de auditor |
| `PORT` | `3000` | Puerto HTTP |

`PGUSER` y `PGPASSWORD` no se usan para los pools de aplicación.

## Cuentas de prueba

Las cuentas se cargan desde `postgres\init\datos-prueba.sql`; todas usan la
contraseña `biblioteca2026`.

| Perfil | Correo | Contraseña |
|---|---|---|
| Lector | `juan@test.com` | `biblioteca2026` |
| Bibliotecario | `bibliotecario@test.com` | `biblioteca2026` |
| Administrador | `administrador@test.com` | `biblioteca2026` |
| Auditor | `auditor@test.com` | `biblioteca2026` |

Las contraseñas no se almacenan en texto plano: el seed contiene hashes bcrypt.
La función `Biblioteca.usuario_login(correo)` relaciona `usuario` con `cuenta`
y solo entrega los campos necesarios al rol autenticador.
`Biblioteca.historial_lector(documento)` está concedida al rol lector; la API
usa el documento guardado en la sesión, no uno enviado por el cliente.

Los scripts de `postgres\init` se ejecutan únicamente al crear una base vacía.
Para probar estas cuentas, usa una base de desarrollo nueva; no borres una
base existente si necesitas conservar sus datos.

Las solicitudes de ejemplo están en [`pruebas.http`](pruebas.http) y se
pueden ejecutar con la extensión REST Client de VS Code. Incluyen pruebas de
las operaciones de ejemplares y de los permisos por perfil; se recomienda
ejecutarlas una vez sobre una base recién inicializada, ya que las solicitudes
de alta y baja modifican datos.
