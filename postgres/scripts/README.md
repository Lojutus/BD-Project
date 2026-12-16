# Scripts manuales de PostgreSQL

Esta carpeta contiene los scripts de carga y verificación que no se ejecutan
automáticamente. Docker los monta dentro del contenedor PostgreSQL en
`/scripts`.

Ejecuta los comandos desde la raíz de `BD-Project`. Las instrucciones usan
Docker Compose y `psql`, compatibles con Windows, macOS y Linux.

## Contenido

| Archivo o carpeta | Función |
|---|---|
| `esquema-cargas.sql` | Crea las tablas de staging y el registro de rechazos |
| `carga-libros.sql` | Valida y carga libros desde un CSV |
| `carga-lectores.sql` | Valida y carga lectores desde un CSV |
| `pruebas-permisos.sql` | Comprueba los privilegios de los roles |
| `pruebas-programacion.sql` | Prueba funciones, procedimientos y triggers |
| `datos/` | CSV semilla, inválidos y de datos adicionales |

Las cargas necesitan que el esquema `Biblioteca` ya esté inicializado. Inicia
el entorno con `docker compose up -d` desde la raíz del proyecto.

## Crear las tablas de staging

Este script se puede ejecutar más de una vez:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/esquema-cargas.sql
```

## Cargar libros y lectores

Sin argumentos, los scripts usan `libros_semilla.csv` y
`lectores_semilla.csv`:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/carga-libros.sql
docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -f /scripts/carga-lectores.sql
```

Para comprobar rechazos deliberados:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -v archivo_libros=/scripts/datos/libros_semilla_con_errores.csv -f /scripts/carga-libros.sql
docker compose exec postgres psql -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 -v archivo_lectores=/scripts/datos/lectores_semilla_con_errores.csv -f /scripts/carga-lectores.sql
```

Cada carga es transaccional: vacía las tablas de staging, valida todas las
filas y carga solo las válidas. Las filas rechazadas quedan en
`Biblioteca.rechazo_carga`; el registro se conserva entre ejecuciones. Los
lectores nuevos crean una fila en `cuenta` y otra en `usuario`, con
`tipo_usuario = 'Lector'` y `activo = true`. Su contraseña inicial es el
documento, almacenado con hash bcrypt; para iniciar sesión se escribe el
documento como contraseña. Los teléfonos deben tener exactamente 10 dígitos,
de acuerdo con la restricción de la tabla `cuenta`.

En el CSV de libros, `ejemplares_disponibles` indica cuántas copias físicas
crear. La carga crea un `ejemplar` activo por unidad (numerados desde 1 y con
estado físico inicial 10) y sincroniza `libro.ejemplares_disponibles` con las
copias realmente disponibles. Si el CSV indica 0, se crea el libro sin
ejemplares. Los préstamos y bajas posteriores actualizan esa disponibilidad
mediante los triggers del esquema.

Los archivos CSV usan comas como separadores y no admiten comas dentro de un
campo entrecomillado.

## Verificar funciones y permisos

```bash
docker compose exec -T postgres psql -U biblioteca -d biblioteca -f /scripts/pruebas-permisos.sql
docker compose exec -T postgres psql -U biblioteca -d biblioteca -f /scripts/pruebas-programacion.sql
```

Estas baterías ejecutan casos negativos deliberados, indicados con `falla` o
`[DEBE FALLAR]`. No uses `-v ON_ERROR_STOP=1` con ellas: `psql` se detendría en
el primer error esperado y no ejecutaría el resto de las pruebas.
