# Scripts manuales de PostgreSQL

Esta carpeta contiene scripts que **no se ejecutan automáticamente**. Se
montan dentro del contenedor como `/scripts` y pueden repetirse sobre una base
existente.

## Contenido

| Archivo o carpeta | Función |
|---|---|
| `esquema-cargas.sql` | Crea tablas de staging y la bitácora de rechazos |
| `carga-libros.sql` | Valida y carga libros desde CSV |
| `carga-lectores.sql` | Valida y carga lectores desde CSV |
| `datos-prueba-expandido.sql` | Añade un volumen grande de datos de prueba |
| `normalizacion.sql` | Demuestra el análisis y la corrección de una redundancia |
| `reportes.sql` | Contiene consultas de reportes |
| `pruebas-permisos.sql` | Verifica los privilegios de los cinco roles |
| `pruebas-programacion.sql` | Verifica funciones, procedimientos y triggers |
| `datos/` | CSV válidos, CSV con errores y datos propios de prueba |
| `pasado/` | Esquema anterior para probar una migración |
| `pruebas/` | Pruebas auxiliares y datos mínimos para casos específicos |

## Ejecutar un script

```bash
docker compose exec postgres psql \
  -U biblioteca -d biblioteca -v ON_ERROR_STOP=1 \
  -f /scripts/reportes.sql
```

También puede abrirse una sesión interactiva:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca
```

Dentro de `psql`:

```sql
\i /scripts/reportes.sql
```

## Carga masiva desde CSV

Primero crea las tablas de staging:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/esquema-cargas.sql
```

Después carga los archivos semilla:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/carga-libros.sql

docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/carga-lectores.sql
```

Para usar otros archivos:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v archivo_libros=/scripts/datos/libros_propios.csv \
  -f /scripts/carga-libros.sql

docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v archivo_lectores=/scripts/datos/lectores_propio.csv \
  -f /scripts/carga-lectores.sql
```

Las cargas son transaccionales. Las filas válidas se insertan, las rechazadas
se registran en `rechazo_carga` y se muestran al final. Los lectores cargados
reciben como contraseña inicial su documento, almacenado con hash bcrypt.

## Datos de prueba ampliados

`datos-prueba-expandido.sql` incluye los datos base y agrega aproximadamente
2.000 cuentas, 5.000 libros, 15.000 ejemplares y 300.000 préstamos. Ejecútalo
solo sobre una base nueva:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -v ON_ERROR_STOP=1 -f /scripts/datos-prueba-expandido.sql
```

## Verificaciones

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca \
  -f /scripts/pruebas-permisos.sql

docker compose exec postgres psql -U biblioteca -d biblioteca \
  -f /scripts/pruebas-programacion.sql
```

Los scripts contienen casos marcados como `[DEBE FALLAR]`. Esos errores forman
parte de la prueba y deben revisarse junto con los comentarios; no indican
necesariamente que el script haya fallado.

Consulta los README de [`datos/`](datos/README.md),
[`pasado/`](pasado/README.md) y [`pruebas/`](pruebas/README.md) para los
detalles de cada grupo.
