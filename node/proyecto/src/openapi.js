// Documentación OpenAPI 3: swagger-jsdoc arma el documento a partir de esta
// definición general y de los comentarios @openapi de cada ruta. Scalar
// (en app.js) lo muestra como una página interactiva en /docs.
import swaggerJSDoc from 'swagger-jsdoc';
import { fileURLToPath } from 'node:url';

const archivos = [
  fileURLToPath(new URL('./auth.js', import.meta.url)),
  fileURLToPath(new URL('./rutas/*.js', import.meta.url)),
];

const error = {
  type: 'object',
  properties: {
    error: { type: 'string' },
    detalle: { type: 'string' },
  },
};

function respuesta(descripcion) {
  return {
    description: descripcion,
    content: { 'application/json': { schema: { $ref: '#/components/schemas/Error' } } },
  };
}

export const especificacion = swaggerJSDoc({
  definition: {
    openapi: '3.0.3',
    info: {
      title: 'API del proyecto Biblioteca',
      version: '1.0.0',
      description:
        'API sobre el esquema Biblioteca. Inicia sesión con el correo y la ' +
        'contraseña de una cuenta activa; usa el token como Bearer en las rutas protegidas.',
    },
    servers: [{ url: '/' }],
    security: [{ token: [] }],
    components: {
      securitySchemes: {
        token: { type: 'http', scheme: 'bearer' },
      },
      parameters: {
        Isbn: {
          in: 'path', name: 'isbn', required: true,
          schema: { type: 'string', pattern: '^[0-9]{13}$' }, example: '9786666666666',
        },
        Documento: {
          in: 'path', name: 'documento', required: true,
          schema: { type: 'string', pattern: '^[0-9]{8,10}$' }, example: '2000000102',
        },
      },
      schemas: {
        Error: error,
        LibroCatalogo: {
          type: 'object',
          properties: {
            isbn: { type: 'string' },
            titulo: { type: 'string' },
            autor: { type: 'string' },
            categoria: { type: 'string' },
            anio_publicacion: { type: 'integer' },
            ejemplares_disponibles: { type: 'integer' },
          },
        },
        HistorialPrestamo: {
          type: 'object',
          properties: {
            id_prestamo: { type: 'integer' },
            isbn: { type: 'string' },
            titulo: { type: 'string' },
            numero_ejemplar: { type: 'integer' },
            fecha_inicio: { type: 'string', format: 'date' },
            fecha_limite: { type: 'string', format: 'date' },
            fecha_devolucion: { type: 'string', format: 'date', nullable: true },
            estado: { type: 'string', enum: ['Devuelto', 'En mora', 'Activo'] },
          },
        },
        Personal: {
          type: 'object',
          properties: {
            documento: { type: 'string' },
            nombres: { type: 'string' },
            apellidos: { type: 'string' },
            correo: { type: 'string', format: 'email' },
            telefono: { type: 'string' },
            tipo_usuario: { type: 'string', enum: ['Bibliotecario', 'Auditor'] },
            activo: { type: 'boolean' },
          },
        },
        TopPrestado: {
          type: 'object',
          properties: {
            isbn: { type: 'string' },
            titulo: { type: 'string' },
            num_prestamos: { type: 'string' },
          },
        },
        TopLector: {
          type: 'object',
          properties: {
            documento: { type: 'string' },
            nombres: { type: 'string' },
            apellidos: { type: 'string' },
            correo: { type: 'string', format: 'email' },
            libros_leidos: { type: 'string' },
          },
        },
        Moroso: {
          type: 'object',
          properties: {
            documento: { type: 'string' },
            nombres: { type: 'string' },
            apellidos: { type: 'string' },
            correo: { type: 'string', format: 'email' },
            prestamos_en_mora: { type: 'string' },
            max_dias_mora: { type: 'integer' },
          },
        },
        NotificacionMora: {
          type: 'object',
          properties: {
            id_prestamo: { type: 'integer' },
            documento: { type: 'string' },
            nombres: { type: 'string' },
            apellidos: { type: 'string' },
            correo: { type: 'string', format: 'email' },
            telefono: { type: 'string' },
            isbn: { type: 'string' },
            titulo: { type: 'string' },
            numero_ejemplar: { type: 'integer' },
            fecha_limite: { type: 'string', format: 'date' },
            dias_mora: { type: 'integer' },
          },
        },
      },
      responses: {
        Invalido: respuesta('Datos inválidos (400)'),
        NoAutenticado: respuesta('Falta iniciar sesión o las credenciales no son válidas (401)'),
        Prohibido: respuesta('El perfil no puede hacer esta operación (403)'),
        NoEncontrado: respuesta('No existe (404)'),
        Conflicto: respuesta('Choca con datos existentes: clave repetida o en uso (409)'),
        ReglaNegocio: respuesta('Viola una regla de negocio de la base de datos (422)'),
      },
    },
  },
  apis: archivos,
});
