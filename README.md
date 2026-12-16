# Proyecto Biblioteca - Base de datos, API y pruebas

Proyecto académico para diseñar, implementar y probar una base de datos de
biblioteca con PostgreSQL. El entorno integra PostgreSQL, pgAdmin y una API
REST en Node.js; las reglas de negocio se aplican desde la base de datos.


## Diagrama Entidad-Relación (Notación de Chen)


```mermaid
flowchart TD
    %% ==========================================
    %% ESTILOS NOTACIÓN DE CHEN
    %% ==========================================
    %% Entidad Fuerte: Rectángulo simple
    classDef entidadFuerte fill:#e3f2fd,stroke:#0d47a1,stroke-width:2px,color:#0d47a1,font-weight:bold
    %% Entidad Débil: Borde grueso / doble visual
    classDef entidadDebil fill:#bbdefb,stroke:#0d47a1,stroke-width:5px,stroke-dasharray: 0,color:#0d47a1,font-weight:bold
    %% Relación Regular: Rombo simple
    classDef relacion fill:#fff3e0,stroke:#e65100,stroke-width:2px,color:#e65100,font-weight:bold
    %% Relación Identificadora: Rombo borde grueso
    classDef relacionId fill:#ffe0b2,stroke:#e65100,stroke-width:5px,color:#e65100,font-weight:bold
    %% Atributo Simple: Óvalo
    classDef atributo fill:#f3e5f5,stroke:#4a148c,stroke-width:1.5px,color:#212121
    %% Atributo Clave Primaria: Óvalo negrita
    classDef clavePrimaria fill:#e1bee7,stroke:#4a148c,stroke-width:2.5px,color:#000000,font-weight:bold
    %% Atributo Clave Parcial: Óvalo punteado
    classDef claveParcial fill:#f3e5f5,stroke:#4a148c,stroke-width:2px,stroke-dasharray: 4 3,color:#000000,font-weight:bold
    %% Atributo Derivado: Óvalo discontinuo
    classDef derivado fill:#fafafa,stroke:#6a1b9a,stroke-width:1.5px,stroke-dasharray: 5 5,color:#424242

    %% ==========================================
    %% 1. ENTIDAD FUERTE: CUENTA
    %% ==========================================
    CUENTA["CUENTA"]:::entidadFuerte
    c_doc(["<u>documento</u>"]):::clavePrimaria
    c_nom(["nombres"]):::atributo
    c_ape(["apellidos"]):::atributo
    c_cor(["correo"]):::atributo
    c_tel(["telefono"]):::atributo

    CUENTA --- c_doc
    CUENTA --- c_nom
    CUENTA --- c_ape
    CUENTA --- c_cor
    CUENTA --- c_tel

    %% ==========================================
    %% 2. ENTIDAD FUERTE: USUARIO
    %% ==========================================
    USUARIO["USUARIO"]:::entidadFuerte
    u_doc(["<u>documento_usuario</u>"]):::clavePrimaria
    u_con(["contrasena"]):::atributo
    u_tip(["tipo_usuario"]):::atributo
    u_act(["activo"]):::atributo

    USUARIO --- u_doc
    USUARIO --- u_con
    USUARIO --- u_tip
    USUARIO --- u_act

    %% Relación 1:1 CUENTA - USUARIO (Participación total en USUARIO)
    REL_ES_UN{"ES_UN"}:::relacion
    CUENTA ---|"1 (Parcial)"| REL_ES_UN
    REL_ES_UN ===|"1 (Total)"| USUARIO

    %% ==========================================
    %% 3. ENTIDAD FUERTE: PRESTAMO
    %% ==========================================
    PRESTAMO["PRESTAMO"]:::entidadFuerte
    p_id(["<u>id_prestamo</u>"]):::clavePrimaria
    p_ini(["fecha_inicio"]):::atributo
    p_lim(["fecha_limite"]):::atributo
    p_dev(["fecha_devolucion"]):::atributo

    PRESTAMO --- p_id
    PRESTAMO --- p_ini
    PRESTAMO --- p_lim
    PRESTAMO --- p_dev

    %% Relación 1:N CUENTA - PRESTAMO (Participación total en PRESTAMO)
    REL_REALIZA{"REALIZA"}:::relacion
    CUENTA ---|"1 (Parcial)"| REL_REALIZA
    REL_REALIZA ===|"N (Total)"| PRESTAMO

    %% ==========================================
    %% 4. ENTIDAD DÉBIL: EJEMPLAR
    %% ==========================================
    EJEMPLAR[["EJEMPLAR (Débil)"]]:::entidadDebil
    e_num(["<u>numero_ejemplar</u> (Parcial)"]):::claveParcial
    e_est(["estado_ejemplar"]):::atributo
    e_act(["activo"]):::atributo

    EJEMPLAR --- e_num
    EJEMPLAR --- e_est
    EJEMPLAR --- e_act

    %% Relación 1:N EJEMPLAR - PRESTAMO (Participación total en PRESTAMO)
    REL_INVOLUCRA{"INVOLUCRA"}:::relacion
    PRESTAMO ===|"N (Total)"| REL_INVOLUCRA
    REL_INVOLUCRA ---|"1 (Parcial)"| EJEMPLAR

    %% ==========================================
    %% 5. ENTIDAD FUERTE: LIBRO
    %% ==========================================
    LIBRO["LIBRO"]:::entidadFuerte
    l_isbn(["<u>isbn</u>"]):::clavePrimaria
    l_tit(["titulo"]):::atributo
    l_aut(["autor"]):::atributo
    l_cat(["categoria"]):::atributo
    l_ani(["anio_publicacion"]):::atributo
    l_disp(["ejemplares_disponibles (Derivado)"]):::derivado
    l_act(["activo"]):::atributo

    LIBRO --- l_isbn
    LIBRO --- l_tit
    LIBRO --- l_aut
    LIBRO --- l_cat
    LIBRO --- l_ani
    LIBRO --- l_disp
    LIBRO --- l_act

    %% Relación Identificadora 1:N LIBRO - EJEMPLAR
    REL_POSEE{{"POSEE (Identificadora)"}}:::relacionId
    EJEMPLAR ===|"N (Total)"| REL_POSEE
    REL_POSEE ---|"1 (Parcial)"| LIBRO
```

## Arquitectura

| Servicio | Función | Dirección predeterminada |
|---|---|---|
| `postgres` | PostgreSQL 16 y esquema `Biblioteca` | `localhost:5432` |
| `pgadmin` | Administración gráfica de PostgreSQL | `http://localhost:5050` |
| `node` | API REST, OpenAPI e interfaz web | `http://localhost:3000` |

La API usa cinco roles separados (autenticador, lector, bibliotecario,
administrador y auditor); no se conecta como superusuario.

## Estructura del repositorio

```text
.
├── postgres/
│   ├── init/             # Inicialización automática del esquema y datos
│   └── scripts/          # Cargas, reportes, migración y pruebas manuales
├── pgadmin/              # Registro precargado del servidor PostgreSQL
├── node/proyecto/        # API REST, interfaz web y pruebas HTTP
├── postman/              # Colección consolidada de pruebas de la API
├── curso/                # Materiales y ejercicios de las sesiones
├── docker-compose.yml    # Orquestación de los tres servicios
└── .env.example          # Variables configurables del entorno
```

Cada directorio técnico incluye información específica en su propio README.

## Requisitos

- Docker Desktop en Windows o macOS, o Docker Engine en Linux.
- Docker Compose v2 (`docker compose`) y Docker iniciado.
- Opcional: Postman y la extensión REST Client de VS Code.

Comprueba Docker Compose con:

```bash
docker compose version
```

Ejecuta los comandos desde la raíz de `BD-Project`. Las instrucciones de
Docker Compose son iguales en PowerShell/CMD, Terminal de macOS y una terminal
Linux.

## Inicio desde cero

En el primer arranque, Docker descarga las imágenes y PostgreSQL inicializa el
esquema, los datos de prueba, las rutinas y los roles. El contenedor Node
instala las dependencias e inicia la API.

```bash
docker compose up -d
docker compose ps
docker compose logs --tail 50 node
```

Espera a que `postgres` aparezca como `healthy` y a que los logs de `node`
indiquen que la API está disponible. Luego abre:

- API: `http://localhost:3000`
- Login: `http://localhost:3000/login`
- Documentación Scalar: `http://localhost:3000/docs`
- Especificación OpenAPI: `http://localhost:3000/openapi.json`
- pgAdmin: `http://localhost:5050`

Credenciales predeterminadas:

| Componente | Usuario | Contraseña |
|---|---|---|
| PostgreSQL | `biblioteca` | `biblioteca` |
| pgAdmin | `estudiante@curso.edu.co` | `biblioteca` |

En pgAdmin, el servidor `biblioteca - PostgreSQL` ya está registrado con el
host interno `postgres`, el puerto `5432` y la base `biblioteca`.

## Configuración

No hace falta crear `.env` para usar los valores predeterminados. Para cambiar
puertos o credenciales, copia `.env.example` a `.env` desde la raíz del
proyecto, usando el comando de tu terminal:

```powershell
Copy-Item .env.example .env
```

```cmd
copy .env.example .env
```

```bash
cp .env.example .env
```

Los valores configurables están documentados en `.env.example`. Si cambias
`NODE_PORT`, actualiza también la variable `baseUrl` en Postman.

## Comandos habituales

```bash
docker compose up -d
docker compose ps
docker compose logs -f node
docker compose logs -f postgres
docker compose exec postgres psql -U biblioteca -d biblioteca
docker compose restart node
docker compose down
```

`docker compose down` detiene los servicios sin borrar la base de datos.

## Reiniciar PostgreSQL

Los scripts de `postgres/init/` se ejecutan solo cuando PostgreSQL inicializa
un directorio de datos vacío. El siguiente procedimiento elimina
irreversiblemente la base persistida en `postgres/data/pgdata` y la vuelve a
crear:

```bash
docker compose down
docker compose run --rm --entrypoint sh postgres -c "rm -rf /var/lib/postgresql/data/pgdata"
docker compose up -d
```

La limpieza se ejecuta dentro del contenedor, por lo que funciona igual en
Windows, macOS y Linux. No la ejecutes si necesitas conservar los datos.
`docker compose down -v` elimina también los volúmenes de pgAdmin y las
dependencias de Node, pero no borra la carpeta de datos de PostgreSQL.

## Flujo de trabajo

1. Inicia los servicios con `docker compose up -d`.
2. Usa pgAdmin o `psql` para consultar la base.
3. Ejecuta scripts manuales desde `postgres/scripts/` para cargas, reportes o
   pruebas.
4. Inicia sesión en la API con una cuenta de `postgres/init/datos-prueba.sql`.
5. Valida las rutas con OpenAPI, Postman o `node/proyecto/pruebas.http`.

También es posible cargar lectores y sus cuentas, además de libros y sus
ejemplares, desde archivos CSV. Consulta las instrucciones en
[`postgres/scripts/README.md`](postgres/scripts/README.md) y los archivos y
formatos disponibles en [`postgres/scripts/datos/README.md`](postgres/scripts/datos/README.md).

Las cuentas de prueba usan la contraseña `biblioteca2026`. Consulta
[`node/proyecto/README.md`](node/proyecto/README.md) para ver los correos por
perfil.
