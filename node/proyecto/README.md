# API y interfaz web de Biblioteca

Este directorio contiene la API REST en Node.js, la interfaz web y las pruebas
HTTP del proyecto. La aplicación expone el esquema `Biblioteca` mediante
Express y utiliza un pool independiente por perfil; ningún pool se conecta como
superusuario.

## Contenido

- `src/app.js`: arranque, archivos estáticos, OpenAPI y registro de rutas.
- `src/auth.js`: login, sesiones en memoria y autorización por perfil.
- `src/db.js`: pools de PostgreSQL y comprobación de roles al iniciar.
- `src/rutas/`: operaciones de libros, ejemplares, lectores, préstamos,
  personal, reportes y vistas HTML.
- `src/validaciones.js`: validación de entrada HTTP.
- `src/errores.js`: traducción de errores SQL a respuestas HTTP sanitizadas.
- `public/`: recursos de la interfaz web.
- `resources/views/`: páginas de login y paneles por perfil.
- `pruebas.http`: solicitudes de ejemplo para REST Client.

## Ejecución

### Con Docker (recomendado)

Desde la raíz de `BD-Project`, ejecuta:

```bash
docker compose up -d
docker compose logs --tail 50 node
```

Compose espera a que PostgreSQL esté saludable. El contenedor Node instala
las dependencias e inicia con `npm run dev`. Cuando los logs indiquen que
está disponible:

- Aplicación: `http://localhost:3000`
- Login: `http://localhost:3000/login`
- Documentación Scalar: `http://localhost:3000/docs`
- Especificación OpenAPI: `http://localhost:3000/openapi.json`

Los comandos de Docker Compose funcionan igual en PowerShell/CMD, Terminal de
macOS y una terminal Linux.

### Fuera de Docker (opcional)

Se requiere Node.js 22 o superior. PostgreSQL debe estar iniciado y el esquema
del proyecto debe haberse inicializado con los scripts de `postgres/init/`.
Desde la raíz del proyecto:

```bash
cd node/proyecto
npm install
npm run dev
```

Con los puertos predeterminados, Node se conecta a `localhost:5432` y escucha
en `localhost:3000`. Si cambiaste `POSTGRES_PORT` o `NODE_PORT` en `.env`,
configura `PGPORT` o `PORT` en la terminal donde ejecutes Node.

## Roles y conexión

La API usa las variables `PGHOST`, `PGPORT` y `PGDATABASE`; los pools reciben
las credenciales por perfil:

| Perfil | Usuario | Contraseña predeterminada |
|---|---|---|
| Autenticador | `biblioteca_autenticador` | `login2026` |
| Lector | `biblioteca_lector` | `lector2026` |
| Bibliotecario | `biblioteca_bibliotecario` | `bibliotecario2026` |
| Administrador | `biblioteca_administrador` | `admin2026` |
| Auditor | `biblioteca_auditor` | `auditor2026` |

Al ejecutar Node fuera de Docker, los valores de los perfiles pueden
cambiarse con `DB_USUARIO_<PERFIL>` y `DB_CLAVE_<PERFIL>`. Dentro de Docker,
Compose usa los valores predeterminados definidos en
`postgres/init/roles.sql`. `PGUSER` y `PGPASSWORD` no se usan para los pools.

## Funcionalidad por perfil

| Perfil | Operaciones principales |
|---|---|
| Lector | Consultar catálogo, buscar libros y ver su historial de préstamos |
| Bibliotecario | Gestionar libros, ejemplares y lectores; registrar préstamos y devoluciones |
| Administrador | Gestionar cuentas de bibliotecario y auditor |
| Auditor | Consultar reportes y refrescar vistas materializadas |

Rutas principales:

- `POST /login` y `POST /logout`.
- `GET /libros`, `GET /libros/{isbn}`, `GET /libros/gestion`.
- `POST`, `PUT` y `DELETE /libros/{isbn}`.
- `GET /ejemplares`, `GET /ejemplares/{isbn}/{numero}`,
  `POST /ejemplares`, `PUT /ejemplares/{isbn}/{numero}`,
  `DELETE /ejemplares/{isbn}/{numero}` y
  `PATCH /ejemplares/{isbn}/{numero}/activar`.
- `GET /lectores`, CRUD de `/lectores/{documento}` y activación/desactivación.
- `GET /prestamos/mis`, `GET /prestamos`, `POST /prestamos` y
  `POST /prestamos/{id}/devolucion`.
- `GET /personal`, CRUD de `/personal/{documento}` y activación/desactivación.
- `GET /reportes/top-prestados`, `/top-lectores`, `/morosos`,
  `/notificacion-mora` y `POST /reportes/refrescar`.

Las operaciones pasan por funciones y procedimientos de PostgreSQL. La API
valida el formato HTTP, pero las reglas de negocio, permisos y integridad
permanecen en la base de datos.

## Cuentas de prueba

Todas las cuentas de `postgres/init/datos-prueba.sql` usan
`biblioteca2026`:

| Perfil | Correo |
|---|---|
| Lector | `juan@test.com` |
| Bibliotecario | `bibliotecario@test.com` |
| Administrador | `administrador@test.com` |
| Auditor | `auditor@test.com` |

El token se devuelve por `/login` y debe enviarse como
`Authorization: Bearer <token>`. Las sesiones viven en memoria; al reiniciar
Node deben volver a iniciar sesión.

## Pruebas manuales

Abre `pruebas.http` con la extensión REST Client de VS Code. Las solicitudes
incluyen operaciones válidas y casos de autorización; algunas modifican datos,
por lo que conviene ejecutarlas sobre una base recién inicializada.

También puedes usar la colección consolidada de
[`postman/`](../../postman/README.md). La colección modifica datos; ejecútala
en una base de desarrollo que puedas reinicializar.
