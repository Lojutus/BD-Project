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

Desde la raíz del repositorio:

```bash
docker compose up -d postgres
docker compose up -d node
docker compose logs -f node
```

La API espera a que PostgreSQL esté saludable, instala las dependencias y
arranca con `npm run dev`. Cuando los logs indiquen que está disponible:

- Aplicación: `http://localhost:3000`
- Login: `http://localhost:3000/login`
- Documentación Scalar: `http://localhost:3000/docs`
- Especificación OpenAPI: `http://localhost:3000/openapi.json`

Para ejecutar fuera de Docker:

```bash
cd node/proyecto
npm install
npm run dev
```

En ese caso PostgreSQL debe estar disponible en `localhost:5432` y el esquema
debe haber sido inicializado.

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

Los valores pueden cambiarse con `DB_USUARIO_<PERFIL>` y
`DB_CLAVE_<PERFIL>`. `PGUSER` y `PGPASSWORD` no se usan para los pools.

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

También puedes usar las colecciones de [`postman/`](../../postman/README.md).
