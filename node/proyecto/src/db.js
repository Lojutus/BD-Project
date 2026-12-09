// Conexión a PostgreSQL: un pool por perfil, cada uno con su propio rol.
//
// Cada pool recibe credenciales explícitas; PGUSER y PGPASSWORD del contenedor
// no se usan para evitar conexiones de aplicación con una cuenta privilegiada.
//
// Los valores por defecto corresponden a postgres/init/roles.sql del proyecto.
// En otros entornos se pueden proporcionar mediante variables de entorno.
import pg from 'pg';

// Las columnas DATE llegan por defecto como objetos Date de JavaScript, a la
// medianoche de la zona horaria del servidor, y al pasarlas a JSON se corren
// de día ("2026-11-30T05:00:00.000Z"). Se dejan como el texto 'AAAA-MM-DD'
// que manda PostgreSQL (1082 es el código interno del tipo date).
pg.types.setTypeParser(1082, (valor) => valor);

const comun = {
  host: process.env.PGHOST ?? 'localhost',
  port: Number(process.env.PGPORT ?? 5432),
  database: process.env.PGDATABASE ?? 'biblioteca',
  max: 5,
  options: '-c search_path=biblioteca',
};

function pool(perfil, usuario, clave) {
  const p = new pg.Pool({
    ...comun,
    user: process.env[`DB_USUARIO_${perfil}`] ?? usuario,
    password: process.env[`DB_CLAVE_${perfil}`] ?? clave,
  });
  // Un error en una conexión ociosa no debe tumbar el servidor
  p.on('error', (err) => console.error(`[pool ${perfil}]`, err.message));
  return p;
}

export const pools = {
  autenticador:  pool('AUTENTICADOR',  'biblioteca_autenticador',  'login2026'),
  lector:        pool('LECTOR',        'biblioteca_lector',        'lector2026'),
  bibliotecario: pool('BIBLIOTECARIO', 'biblioteca_bibliotecario', 'bibliotecario2026'),
  administrador: pool('ADMINISTRADOR', 'biblioteca_administrador', 'admin2026'),
  auditor:       pool('AUDITOR',       'biblioteca_auditor',       'auditor2026'),
};

// Al arrancar: comprobar que cada rol entra y que ninguno es superusuario
export async function verificarConexiones() {
  for (const [perfil, p] of Object.entries(pools)) {
    const { rows } = await p.query(
      'SELECT current_user AS rol, rolsuper FROM pg_roles WHERE rolname = current_user');
    const { rol, rolsuper } = rows[0] ?? {};
    if (!rol) {
      throw new Error(`No se pudo verificar el rol conectado para el perfil ${perfil}`);
    }
    if (rolsuper) {
      throw new Error(`El perfil ${perfil} se conecta como ${rol}, que es superusuario`);
    }
    console.log(`  ${perfil.padEnd(13)} → rol ${rol}`);
  }
}
