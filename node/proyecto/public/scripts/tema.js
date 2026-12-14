// Botón para alternar claro/oscuro. Sin elección guardada, manda el sistema.
(() => {
  const CLAVE = 'tema';
  const leer = () => { try { return localStorage.getItem(CLAVE); } catch { return null; } };
  const guardar = (valor) => { try { localStorage.setItem(CLAVE, valor); } catch {} };

  const guardado = leer();
  if (guardado === 'light' || guardado === 'dark') {
    document.documentElement.dataset.theme = guardado;
  }

  const sistemaOscuro = () => matchMedia('(prefers-color-scheme: dark)').matches;
  const temaActual = () =>
    document.documentElement.dataset.theme || (sistemaOscuro() ? 'dark' : 'light');

  const boton = document.createElement('button');
  boton.id = 'tema';
  boton.type = 'button';

  const pintar = () => {
    boton.textContent = temaActual() === 'dark' ? 'Modo claro' : 'Modo oscuro';
  };

  boton.addEventListener('click', () => {
    document.documentElement.dataset.theme = temaActual() === 'dark' ? 'light' : 'dark';
    guardar(document.documentElement.dataset.theme);
    pintar();
  });

  pintar();

  document.addEventListener('DOMContentLoaded', () => {
    const salir = document.getElementById('salir');
    if (salir) salir.after(boton);
    else document.body.append(boton);
  });
})();
