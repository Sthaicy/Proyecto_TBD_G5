/* Applied before styles load, independently of session and API availability. */
(() => {
  'use strict';
  let theme = 'light';
  try { if (localStorage.getItem('sira-theme') === 'dark') theme = 'dark'; } catch (_) {}
  const apply = value => {
    document.documentElement.dataset.theme = value;
    document.querySelectorAll('[data-theme-toggle]').forEach(button => {
      button.setAttribute('aria-checked', String(value === 'dark'));
      button.title = value === 'dark' ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro';
    });
  };
  apply(theme);
  document.addEventListener('DOMContentLoaded', () => {
    apply(theme);
    document.querySelectorAll('[data-theme-toggle]').forEach(button => button.addEventListener('click', () => {
      theme = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
      apply(theme);
      try { localStorage.setItem('sira-theme', theme); } catch (_) {}
    }));
  });
  window.addEventListener('storage', event => {
    if (event.key === 'sira-theme') { theme = event.newValue === 'dark' ? 'dark' : 'light'; apply(theme); }
  });
})();
