// Validaciones de entrada en la frontera de la API (sin acceso a la base).
//
// Cada función devuelve null si el valor es válido o un mensaje legible si no
// cumple el formato esperado. Validar aquí permite responder 400 de inmediato
// (antes de hashear contraseñas con bcrypt o consultar PostgreSQL) y sin
// exponer detalles internos del motor de base de datos.

const RE_DOCUMENTO = /^[0-9]{8,10}$/;
const RE_ISBN = /^[0-9]{13}$/;
const RE_CORREO = /^[^@ ]+@[^@ ]+\.[^@ ]+$/;
const RE_TELEFONO = /^[0-9]{10}$/;
const RE_ENTERO = /^[0-9]+$/;
const TIPOS_PERSONAL = new Set(['Bibliotecario', 'Auditor']);

export function validarDocumento(valor) {
  if (typeof valor !== 'string' || !RE_DOCUMENTO.test(valor.trim())) {
    return 'Debe ser una cadena de 8 a 10 dígitos numéricos';
  }
  return null;
}

export function validarIsbn(valor) {
  if (typeof valor !== 'string' || !RE_ISBN.test(valor.trim())) {
    return 'Debe tener exactamente 13 dígitos numéricos';
  }
  return null;
}

export function validarCorreo(valor) {
  if (typeof valor !== 'string') {
    return 'Debe ser un correo electrónico válido';
  }
  const limpio = valor.trim();
  if (limpio.length === 0 || limpio.length > 120 || !RE_CORREO.test(limpio)) {
    return 'Debe ser un correo electrónico válido (máximo 120 caracteres)';
  }
  return null;
}

export function validarTelefono(valor) {
  if (typeof valor !== 'string' || !RE_TELEFONO.test(valor.trim())) {
    return 'Debe tener exactamente 10 dígitos numéricos';
  }
  return null;
}

export function validarTexto(valor, maxLen) {
  if (typeof valor !== 'string') {
    return `Debe ser un texto no vacío (máximo ${maxLen} caracteres)`;
  }
  const limpio = valor.trim();
  if (limpio.length === 0 || limpio.length > maxLen) {
    return `Debe ser un texto no vacío (máximo ${maxLen} caracteres)`;
  }
  return null;
}

export function validarBusqueda(valor, maxLen = 200) {
  if (valor === undefined) {
    return null;
  }
  if (typeof valor !== 'string' || valor.length > maxLen) {
    return `El filtro de búsqueda debe ser un texto de máximo ${maxLen} caracteres`;
  }
  return null;
}

export function validarContrasena(valor) {
  if (typeof valor !== 'string' || valor.length === 0 || valor.length > 128) {
    return 'Debe ser una contraseña no vacía (máximo 128 caracteres)';
  }
  return null;
}

export function validarEnteroEnRango(valor, min, max, etiqueta = 'valor') {
  if (valor === undefined || valor === null || typeof valor === 'boolean') {
    return `Debe ser un entero entre ${min} y ${max}`;
  }
  const texto = String(valor).trim();
  if (!RE_ENTERO.test(texto)) {
    return `El ${etiqueta} debe ser un entero entre ${min} y ${max}`;
  }
  const num = Number(texto);
  if (!Number.isSafeInteger(num) || num < min || num > max) {
    return `El ${etiqueta} debe ser un entero entre ${min} y ${max}`;
  }
  return null;
}

export function validarAnio(valor) {
  return validarEnteroEnRango(valor, 1000, 2100, 'año de publicación');
}

export function validarTipoPersonal(valor) {
  if (typeof valor !== 'string' || !TIPOS_PERSONAL.has(valor.trim())) {
    return 'Debe ser Bibliotecario o Auditor';
  }
  return null;
}

export function limpiarCadena(valor) {
  return typeof valor === 'string' ? valor.trim() : valor;
}


export function responderSiInvalido(res, campos) {
  const errores = {};
  for (const [campo, mensaje] of Object.entries(campos)) {
    if (mensaje) {
      errores[campo] = mensaje;
    }
  }
  const entradas = Object.entries(errores);
  if (entradas.length > 0) {
    const detalle = entradas
      .map(([campo, mensaje]) => `${campo}: ${mensaje}`)
      .join(' · ');
    res.status(400).json({
      error: detalle,
      campos: errores,
    });
    return true;
  }
  return false;
}
