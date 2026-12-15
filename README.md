# Proyecto Biblioteca - Base de datos, API y pruebas

Proyecto académico para diseñar, implementar y probar una base de datos de
biblioteca con PostgreSQL. El entorno integra PostgreSQL, pgAdmin y una API
REST en Node.js; cada componente usa el mismo esquema y aplica las reglas del
negocio desde la base de datos.

## Arquitectura

| Servicio | Función | Dirección |
|---|---|---|
| `postgres` | Motor PostgreSQL 16 y esquema `Biblioteca` | `localhost:5432` |
| `pgadmin` | Administración gráfica de PostgreSQL | `http://localhost:5050` |
| `node` | API REST, documentación OpenAPI y interfaz web | `http://localhost:3000` |

La API no conecta con PostgreSQL como administrador. Usa cinco roles
separados: autenticador, lector, bibliotecario, administrador y auditor.
Cada rol solo puede ejecutar las operaciones autorizadas para su perfil.

## Estructura del repositorio

```text
.
├── postgres/
│   ├── init/             # Inicialización automática del esquema y datos
│   └── scripts/          # Cargas, reportes, migración y pruebas manuales
├── pgadmin/              # Registro precargado del servidor PostgreSQL
├── node/proyecto/        # API REST, interfaz web y pruebas HTTP
├── postman/              # Colecciones de pruebas de la API
├── curso/                # Materiales y ejercicios de las sesiones
├── docker-compose.yml    # Orquestación de los tres servicios
└── .env.example          # Variables configurables del entorno
```

Cada directorio técnico incluye información específica en su propio README.

## Requisitos

- Docker Engine o Docker Desktop.
- Docker Compose v2 (`docker compose`).
- Opcional: Postman para ejecutar la colección y REST Client para
  `node/proyecto/pruebas.http`.

Comprueba la instalación con:

```bash
docker compose version
```

## Inicio rápido

Desde la raíz del repositorio:

```bash
docker compose up -d
docker compose ps
```

La primera vez, PostgreSQL ejecuta en orden alfabético los archivos de
`postgres/init/` y crea el esquema, los datos iniciales, las rutinas y los
roles. Después abre:

- API: `http://localhost:3000`
- Documentación Scalar: `http://localhost:3000/docs`
- OpenAPI JSON: `http://localhost:3000/openapi.json`
- pgAdmin: `http://localhost:5050`

Credenciales predeterminadas:

| Componente | Usuario | Contraseña |
|---|---|---|
| PostgreSQL | `biblioteca` | `biblioteca` |
| pgAdmin | `estudiante@curso.edu.co` | `biblioteca` |

En pgAdmin, el servidor `biblioteca - PostgreSQL` ya está registrado con el
host `postgres`, el puerto `5432` y la base `biblioteca`.

## Configuración

Para cambiar puertos o credenciales, copia el archivo de ejemplo:

```bash
cp .env.example .env
```

Los valores disponibles están documentados en `.env.example`. No es necesario
crear `.env` para usar los valores predeterminados.

## Comandos habituales

```bash
docker compose up -d                         # iniciar todos los servicios
docker compose ps                             # consultar su estado
docker compose logs -f node                   # seguir los logs de la API
docker compose logs -f postgres               # seguir los logs de PostgreSQL
docker compose exec postgres psql -U biblioteca -d biblioteca
docker compose restart node                   # reiniciar la API
docker compose down                           # detener servicios; conserva datos
```

## Reiniciar la base de datos

Los scripts de `postgres/init/` solo se ejecutan cuando el directorio de datos
está vacío. Para reconstruir el entorno desde cero:

```bash
docker compose down
rm -rf postgres/data/*
docker compose up -d
```

> `rm -rf` elimina los datos persistidos. No lo ejecutes si necesitas conservar
> la información actual.

Si el sistema operativo impide borrar `postgres/data` por permisos:

```bash
docker compose run --rm postgres sh -c 'rm -rf /var/lib/postgresql/data/*'
docker compose up -d
```

Para borrar también los volúmenes de pgAdmin y Node:

```bash
docker compose down -v
```

## Flujo de trabajo

1. Inicia los servicios con `docker compose up -d`.
2. Usa pgAdmin o `psql` para revisar el esquema y ejecutar consultas.
3. Ejecuta scripts manuales desde `postgres/scripts/` cuando necesites cargas,
   reportes o pruebas.
4. Inicia sesión en la API con una cuenta de `postgres/init/datos-prueba.sql`.
5. Usa la documentación OpenAPI, Postman o `pruebas.http` para validar rutas.

Las cuentas de prueba usan la contraseña `biblioteca2026`. Consulta
`node/proyecto/README.md` para ver los correos por perfil.
