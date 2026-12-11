# `postgres/scripts/`

Scripts SQL sueltos que **no se ejecutan automáticamente** — quedan
disponibles dentro del contenedor en `/scripts` para correrlos a mano,
cuantas veces se quiera, sin perder los datos existentes. Útil para
consultas de una práctica, un `ALTER TABLE`, o probar algo sin tocar el
esquema inicial.

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/mi_consulta.sql
```

O entrar a una sesión interactiva de `psql` y ejecutar el `\i` desde ahí:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca
biblioteca=# \i /scripts/mi_consulta.sql
```

# Para cargar los datos de prueba masivos (incluye los de `datos-prueba.sql`, sobre una base recién creada):

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/datos-prueba-expandido.sql
```

Antes de hacer una carga, se debe correr esquema_cargas.sql:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/esquema-cargas.sql
```


Si se desea cargar los datos de libros_semilla.csv / lectores_semilla.csv ejecute los comandos: 
```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/carga-libros.sql
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/carga-lectores.sql
```

Si se desea cargar  los datos de un csv en el esquema diferentes de libros_semilla.csv / lectores_semilla.csv ejecute los siguientes comandos :  
```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -v archivo_libros=/scripts/datos/mis_datos.csv -f /scripts/carga-libros.sql    
docker compose exec postgres psql -U biblioteca -d biblioteca -v archivo_lectores=/scripts/datos/mis_datos.csv -f /scripts/carga-lectores.sql    
```

# Para verificar los privilegios de los cuatro roles después de la inicialización:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/pruebas-permisos.sql
```

# Para ejecutar las pruebas de funciones, procedimientos y triggers:

```bash
docker compose exec postgres psql -U biblioteca -d biblioteca -f /scripts/pruebas-programacion.sql
```

El archivo contiene errores intencionales marcados como `[DEBE FALLAR]`;
revisa los comentarios de cada bloque para distinguirlos de fallos inesperados.

