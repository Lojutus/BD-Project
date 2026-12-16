# Inicialización de PostgreSQL

Este directorio contiene los archivos que PostgreSQL ejecuta una sola vez,
cuando el directorio de datos está vacío. Docker monta esta carpeta en
`/docker-entrypoint-initdb.d` y ejecuta los archivos en orden alfabético.

Ejecuta los comandos desde la raíz de `BD-Project`. Docker Compose funciona
igual en Windows, macOS y Linux.

## Archivos

| Archivo | Función |
|---|---|
| `biblioteca.sql` | Crea el esquema, tablas, vistas, índices y datos derivados |
| `datos-prueba.sql` | Carga cuentas, libros, ejemplares y préstamos de prueba |
| `programacion.sql` | Define funciones, procedimientos y triggers de negocio |
| `roles.sql` | Crea los cinco roles de aplicación y sus privilegios |

El orden es importante: las rutinas requieren las tablas y `roles.sql`
requiere que las rutinas ya existan.

## Modelo funcional

El esquema administra:

- cuentas y usuarios con perfiles;
- libros y ejemplares físicos;
- préstamos, fechas límite y devoluciones;
- catálogo activo y disponibilidad;
- reportes de libros, lectores y mora;
- bajas lógicas mediante el campo `activo`.

Las reglas principales se implementan en `programacion.sql`: asignación
automática de ejemplares, bloqueo por mora, devolución, activación y
desactivación, actualización de disponibilidad y protección de operaciones
directas mediante triggers.

Los roles tienen permisos mínimos:

| Rol | Acceso principal |
|---|---|
| `biblioteca_lector` | Catálogo e historial propio |
| `biblioteca_bibliotecario` | Gestión operativa, lectores, libros, ejemplares y préstamos |
| `biblioteca_administrador` | Gestión de cuentas de personal |
| `biblioteca_auditor` | Consultas de reportes y actualización de vistas materializadas |
| `biblioteca_autenticador` | Consulta limitada para iniciar sesión |

## Ejecución

La inicialización ocurre automáticamente con:

```bash
docker compose up -d postgres
```

Para volver a ejecutar todos los archivos sobre una base nueva:

```bash
docker compose down
docker compose run --rm --entrypoint sh postgres -c "rm -rf /var/lib/postgresql/data/pgdata"
docker compose up -d postgres
```

El segundo comando elimina irreversiblemente la base persistida y se ejecuta
dentro del contenedor, por lo que no depende del sistema operativo del host.
No ejecutes estos archivos sobre una base existente sin revisar sus efectos:
`biblioteca.sql` comienza con `DROP SCHEMA Biblioteca CASCADE` y elimina el
esquema actual.

Para ejecutar manualmente un archivo individual en una base de desarrollo:

```bash
docker compose exec -T postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /init/programacion.sql
```

Los datos de prueba usan la contraseña `biblioteca2026` para todas las
cuentas. Consulta [`../scripts/pruebas/`](../scripts/pruebas/README.md) para
probar funciones, procedimientos y permisos.
