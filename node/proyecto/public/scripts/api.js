// Utilidades compartidas por todas las vistas.

function sesion() {
  return {
    token: localStorage.getItem('token'),
    perfil: localStorage.getItem('perfil')
  };
}

function borrarSesion() {
  localStorage.removeItem('token');
  localStorage.removeItem('perfil');
}

// Deja pasar solo si hay token y el perfil guardado es uno de los permitidos.
// Si no, manda al login y devuelve false.
function requierePerfil(...permitidos) {
  const { token, perfil } = sesion();
  if (!token || !permitidos.includes(perfil)) {
    borrarSesion();
    location.href = '/login';
    return false;
  }
  return true;
}

// fetch que agrega el token en cada petición. Si la API responde 401
// (sesión vencida o servidor reiniciado), vuelve al login.
async function api(ruta, opciones = {}) {
  const headers = { ...(opciones.headers ?? {}), Authorization: 'Bearer ' + sesion().token };
  if (opciones.body) headers['Content-Type'] = 'application/json';
  const res = await fetch(ruta, { ...opciones, headers });
  if (res.status === 401) {
    borrarSesion();
    location.href = '/login';
  }
  return res;
}

async function cerrarSesion() {
  try { await api('/logout', { method: 'POST' }); } catch { /* da igual si falla */ }
  borrarSesion();
  location.href = '/login';
}