# API del proyecto Biblioteca

API REST en Node.js (Express 5) sobre el esquema `biblioteca` de
`postgres/init`. La GUI y cualquier cliente hablan solo con esta API; la API
habla con PostgreSQL usando un rol distinto por perfil (`roles.sql`), ninguno
superusuario.

```
Cliente ──HTTP/JSON──▶ API (Node) ──SQL con el rol del perfil──▶ PostgreSQL
```

## API

### 1. Levantar PostgreSQL y Node

Desde la carpeta raíz del repositorio (`BD-Project`), donde está
`docker-compose.yml`:

```bash
docker compose up -d          # levanta postgres, pgadmin y node
docker compose ps             # postgres debe quedar "healthy"
docker compose logs -f node   # Ctrl+C sale de los logs sin detener nada
```

El orden de arranque lo controla `docker-compose.yml`: `node` espera a que
`postgres` pase su *healthcheck*. Al iniciar, el contenedor de Node ejecuta
`npm install` y luego la API, que verifica las cinco conexiones antes de
escuchar. La API está lista cuando los logs muestran:

```
Verificando las conexiones a PostgreSQL...
  autenticador  → rol biblioteca_autenticador
  lector        → rol biblioteca_lector
  bibliotecario → rol biblioteca_bibliotecario
  administrador → rol biblioteca_administrador
  auditor       → rol biblioteca_auditor
API en http://localhost:3000  ·  documentación en http://localhost:3000/docs
```

Sin Docker para Node (con PostgreSQL ya arriba): `cd node/proyecto`,
`npm install` y `npm run dev` (o `npm start`).

### 2. Scripts de base: orden de ejecución

La **primera vez** que se crea la base (carpeta `postgres/data/` vacía),
PostgreSQL ejecuta automáticamente los scripts de `postgres/init/` en orden
alfabético:

| Orden | Script | Qué hace |
|---|---|---|
| 1 | `biblioteca.sql` | Borra y crea el esquema `Biblioteca` con sus tablas y vistas |
| 2 | `datos-prueba.sql` | Inserta los datos semilla (cuentas, libros, ejemplares, préstamos) |
| 3 | `programacion.sql` | Funciones, procedimientos, triggers y vistas de reportes |
| 4 | `roles.sql` | Crea los cinco roles de la aplicación y sus permisos mínimos |

Los datos semilla van antes que `programacion.sql` a propósito: así los
préstamos históricos (incluidos los vencidos) se insertan sin pasar por los
triggers de validación. `roles.sql` siempre va de último porque concede
permisos sobre rutinas que ya deben existir.

Los scripts de `postgres/scripts/` **no** se ejecutan solos; se corren a mano
cuando se necesitan (ver la sección 6 y `postgres/scripts/README.md`).

### 3. Si la base ya tiene datos

Los scripts de `init` **no se vuelven a ejecutar** mientras `postgres/data/`
tenga una base. Según lo que necesites:

- **Conservar los datos y actualizar solo la lógica o los permisos.**
  `programacion.sql` usa `CREATE OR REPLACE` y `roles.sql` borra y vuelve a
  crear los roles, así que se pueden repetir sin perder datos:

  ```bash
  docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /init/programacion.sql
  docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /init/roles.sql
  docker compose restart node   # los pools se vuelven a conectar con los roles nuevos
  ```

- **Volver al estado inicial sin borrar la carpeta de datos.** Ejecuta los
  cuatro scripts en orden. `biblioteca.sql` hace `DROP SCHEMA ... CASCADE`:
  **se pierden todos los datos del esquema**.

  ```bash
  docker compose exec -T postgres sh -c 'for f in /init/*.sql; do psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f "$f" || exit 1; done'
  docker compose restart node
  ```

- **Empezar de cero.** Detén los contenedores, borra `postgres/data/pgdata`
  y vuelve a levantar; Postgres repetirá la inicialización completa. También
  borra todo, así que haz un respaldo antes si necesitas conservar algo
  (`docker compose exec postgres pg_dump -U biblioteca biblioteca > respaldo.sql`).

  ```bash
  docker compose down
  rm -rf postgres/data/pgdata
  docker compose up -d
  ```

Si la API no arranca después de recrear la base, revisa
`docker compose logs postgres`: un error en cualquiera de los scripts de
`init` detiene la inicialización.

### 4. Documentación interactiva

- **Scalar (documentación y pruebas en el navegador):** http://localhost:3000/docs
- **Especificación OpenAPI 3 en JSON:** http://localhost:3000/openapi.json

`src/openapi.js` arma la especificación a partir de los comentarios
`@openapi` de `src/auth.js` y de `src/rutas/*.js`; cualquier ruta nueva con
ese comentario aparece sola. Para probar una ruta protegida en `/docs`: ejecuta
`POST /login`, copia el `token` de la respuesta y pégalo en **Authentication →
Bearer**. Si configuraste `NODE_PORT`, cambia `3000` por ese puerto.

### 5. Cuentas de prueba y perfiles

Las cuentas vienen de `postgres/init/datos-prueba.sql`. Todas comparten la
contraseña de desarrollo definida como `@contrasena` al inicio de
[`pruebas.http`](pruebas.http). En la base solo se guarda su hash bcrypt.

| Perfil | Correo | Documento | Qué puede hacer |
|---|---|---|---|
| Lector | `juan@test.com` | 1000000001 | Consultar el catálogo y su propio historial |
| Bibliotecario | `bibliotecario@test.com` | 1000000008 | Libros, ejemplares, lectores, préstamos y devoluciones |
| Administrador | `administrador@test.com` | 1000000009 | Cuentas de personal (bibliotecarios y auditores) |
| Auditor | `auditor@test.com` | 1000000010 | Reportes y actualización de vistas materializadas |

Hay otros lectores semilla (`maria@`, `carlos@`, `ana@`, `luis@`, `elena@` y
`pedro@test.com`). `elena@test.com` (1000000006) tiene préstamos vencidos y
sirve para probar las reglas de mora. Los lectores cargados por CSV tienen
como contraseña inicial su número de documento (con hash).

### 6. Endpoints

Todas las rutas, salvo `/login` y `/logout`, exigen
`Authorization: Bearer <token>`. Sin token la API responde **401**; con un
perfil no autorizado, **403**.

| Método | URL | Perfil | Operación SQL | Descripción |
|---|---|---|---|---|
| POST | `/login` | Público | `usuario_login(correo)` | Verifica correo y contraseña (bcrypt) y entrega un token |
| POST | `/logout` | Con sesión | — | Invalida el token |
| GET | `/libros?q=` | Lector, bibliotecario | `SELECT` vista `catalogo` | Catálogo de libros activos, con búsqueda por título o autor |
| GET | `/libros/{isbn}` | Lector, bibliotecario | `SELECT` vista `catalogo` | Un libro activo |
| GET | `/libros/gestion` | Bibliotecario | `listar_libros()` | Todos los libros, incluidos los inactivos |
| POST | `/libros` | Bibliotecario | `CALL crear_libro(...)` | Alta de un libro (activo y sin ejemplares) |
| PUT | `/libros/{isbn}` | Bibliotecario | `CALL editar_libro(...)` | Edita título, autor, categoría y año |
| DELETE | `/libros/{isbn}` | Bibliotecario | `CALL desactivar_libro(isbn)` | Baja lógica del libro |
| PATCH | `/libros/{isbn}/activar` | Bibliotecario | `CALL activar_libro(isbn)` | Reactiva un libro |
| GET | `/ejemplares?isbn=` | Bibliotecario | `listar_ejemplares(isbn)` | Ejemplares de un libro, incluidos los desactivados |
| GET | `/ejemplares/{isbn}/{numero}` | Bibliotecario | `listar_ejemplares(isbn)` | Un ejemplar |
| POST | `/ejemplares` | Bibliotecario | `CALL crear_ejemplar(isbn, numero, estado)` | Alta de un ejemplar en un libro activo |
| PUT | `/ejemplares/{isbn}/{numero}` | Bibliotecario | `CALL editar_ejemplar(isbn, numero, estado)` | Cambia el estado físico (1–10); no si tiene préstamo abierto |
| DELETE | `/ejemplares/{isbn}/{numero}` | Bibliotecario | `CALL desactivar_ejemplar(isbn, numero)` | Baja lógica; no si tiene préstamo abierto |
| PATCH | `/ejemplares/{isbn}/{numero}/activar` | Bibliotecario | `CALL activar_ejemplar(isbn, numero)` | Reactiva un ejemplar |
| GET | `/lectores/{documento}` | Bibliotecario | `CALL obtener_lector(documento, ...)` | Datos de un lector, sin contraseña |
| POST | `/lectores` | Bibliotecario | `CALL crear_lector(...)` | Alta de un lector; la contraseña llega con hash bcrypt |
| PUT | `/lectores/{documento}` | Bibliotecario | `CALL editar_lector(...)` | Edita datos de contacto; los campos omitidos no cambian |
| DELETE | `/lectores/{documento}` | Bibliotecario | `CALL desactivar_lector(documento)` | Inactiva un lector; no si tiene préstamos abiertos |
| PATCH | `/lectores/{documento}/activar` | Bibliotecario | `CALL activar_lector(documento)` | Reactiva un lector |
| GET | `/prestamos/mis` | Lector | `historial_lector(documento de la sesión)` | Historial propio; el documento sale de la sesión, no del cliente |
| POST | `/prestamos` | Bibliotecario | `CALL registrar_prestamo(documento, isbn)` | Presta un libro; la base elige el ejemplar y valida mora y disponibilidad |
| POST | `/prestamos/{id}/devolucion` | Bibliotecario | `CALL registrar_devolucion(id)` | Cierra un préstamo abierto |
| GET | `/reportes/top-prestados` | Auditor | `SELECT` vista materializada `top_prestados` | Libros más prestados |
| GET | `/reportes/top-lectores` | Auditor | `SELECT` vista materializada `top_lectores` | Lectores con más libros leídos |
| GET | `/reportes/morosos` | Auditor | `SELECT` vista `morosos` | Cuentas con préstamos vencidos |
| GET | `/reportes/notificacion-mora` | Auditor | `SELECT` vista `notificacion_mora` | Préstamos vencidos con días de atraso |
| POST | `/reportes/refrescar` | Auditor | `refrescar_reporte()` | Actualiza las vistas materializadas |
| GET | `/personal` | Administrador | `listar_personal()` | Cuentas de bibliotecarios y auditores, sin contraseñas |
| GET | `/personal/{documento}` | Administrador | `obtener_personal(documento)` | Una cuenta de personal |
| POST | `/personal` | Administrador | `CALL crear_personal(...)` | Alta de bibliotecario o auditor; contraseña con hash bcrypt |
| PUT | `/personal/{documento}` | Administrador | `CALL editar_personal(...)` | Edita datos de contacto |
| DELETE | `/personal/{documento}` | Administrador | `CALL desactivar_personal(documento)` | Inactiva una cuenta |
| PATCH | `/personal/{documento}/activar` | Administrador | `CALL activar_personal(documento)` | Reactiva una cuenta |

Las rutas no leen ni escriben directamente las tablas: solo usan vistas,
funciones y procedimientos concedidos al rol de cada perfil. Si una ruta
intentara algo más, PostgreSQL respondería `permission denied` y la API
devolvería 403.

**Códigos de error** (`src/errores.js`):

| Código | Cuándo |
|---|---|
| 400 | Datos faltantes o con formato inválido; JSON mal formado; violación de `CHECK` o `NOT NULL` |
| 401 | Sin token, token inválido o vencido por `logout`; login con credenciales incorrectas |
| 403 | El perfil de la sesión no tiene permiso para la ruta |
| 404 | El recurso no existe (libro, ejemplar, lector, cuenta de personal o ruta) |
| 409 | Clave repetida (documento, correo, ISBN o número de ejemplar) o el ejemplar ya está en el estado pedido |
| 422 | Regla de negocio de la base (`RAISE EXCEPTION`, SQLSTATE `P0001`): mora, préstamo abierto, libro inactivo, etc. |

### 7. Pruebas con `pruebas.http`

[`pruebas.http`](pruebas.http) tiene 89 solicitudes que cubren los cuatro
perfiles y todos los recursos, con casos de éxito y respuestas 400, 401, 403,
404, 409 y 422. El código esperado de cada una está en su título.

1. Instala en VS Code la extensión **REST Client** (`humao.rest-client`).
2. Con la API arriba, abre `node/proyecto/pruebas.http`.
3. Ejecuta primero los cuatro **Login** (enlace *Send Request* sobre cada
   uno); guardan los tokens que usan las demás solicitudes.
4. Ejecuta el resto de arriba abajo y compara el código de cada respuesta con
   el del título.

Los códigos esperados suponen una base recién inicializada y una sola pasada
por el archivo, porque varias pruebas cambian datos: crean un libro, un
ejemplar, un lector y una cuenta de personal, y registran un préstamo y una
devolución. Para repetirlas con los mismos resultados, reinicia la base
(sección 3). `@api` apunta a `http://localhost:3000`; cámbiala si usas otro
puerto.

### 8. Cargas masivas desde CSV

Los CSV están en `postgres/scripts/datos/` (descripción de cada archivo y de
sus errores intencionales en `postgres/scripts/datos/README.md`). Las cargas
se corren a mano:

```bash
# Una sola vez: tablas de paso y bitácora de rechazos
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/esquema-cargas.sql

# Carga de los CSV semilla
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/carga-libros.sql
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/carga-lectores.sql

# Otro archivo (por ejemplo, los que traen errores a propósito)
docker compose exec postgres psql -U biblioteca -d biblioteca -v archivo_libros=/scripts/datos/libros_semilla_con_errores.csv -f /scripts/carga-libros.sql
docker compose exec postgres psql -U biblioteca -d biblioteca -v archivo_lectores=/scripts/datos/lectores_semilla_con_errores.csv -f /scripts/carga-lectores.sql
```

Cada carga corre en una transacción e imprime cuántas filas se cargaron y
cuántas se rechazaron. Las filas rechazadas quedan con su línea, su contenido
y el motivo en la tabla `biblioteca.rechazo_carga`:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -c \
  "SELECT archivo, linea, motivo, contenido FROM biblioteca.rechazo_carga ORDER BY id"
```

Los resultados también se pueden revisar en pgAdmin (http://localhost:5050),
en `Biblioteca → Tablas → rechazo_carga`, y los libros cargados en
`GET /libros/gestion` o en `GET /ejemplares?isbn=...` de la API.
`lectores_semilla.csv` usa documentos del 1000000001 en adelante. Sobre la
base con datos de prueba, sus primeras 10 filas se rechazan con el motivo
"documento ya existe", porque esas cuentas ya están en `datos-prueba.sql`.

## Configuración

| Variable | Valor predeterminado | Uso |
|---|---|---|
| `PGHOST` | `localhost` | Host de PostgreSQL (`postgres` dentro de Docker) |
| `PGPORT` | `5432` | Puerto de PostgreSQL |
| `PGDATABASE` | `biblioteca` | Base de datos |
| `DB_USUARIO_<PERFIL>` / `DB_CLAVE_<PERFIL>` | Los de `postgres/init/roles.sql` | Credenciales de cada pool: `AUTENTICADOR`, `LECTOR`, `BIBLIOTECARIO`, `ADMINISTRADOR`, `AUDITOR` |
| `PORT` | `3000` | Puerto HTTP de la API |

`PGUSER` y `PGPASSWORD` no se usan para los pools de la aplicación. Al
arrancar, la API comprueba en `pg_roles` que ningún pool se conecte como
superusuario, y aborta si alguno lo hace. El `search_path` de todos los pools
es `biblioteca`.

## Estructura

```
node/proyecto/
├── pruebas.http          solicitudes de prueba (REST Client)
└── src/
    ├── app.js            registra los routers, /docs y /openapi.json
    ├── auth.js           /login, /logout y el middleware requiere(...perfiles)
    ├── db.js             un pool de PostgreSQL por perfil
    ├── errores.js        traduce SQLSTATE de PostgreSQL a códigos HTTP
    ├── openapi.js        definición general de OpenAPI
    └── rutas/
        ├── libros.js       rutasLibros
        ├── lectores.js     rutasLectores
        ├── ejemplares.js   rutasEjemplares
        ├── prestamos.js    rutasPrestamos
        ├── reportes.js     rutasReportes
        └── personal.js     rutasPersonal
```
