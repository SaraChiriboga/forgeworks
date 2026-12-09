export const environment = {
  production: true,
  // En despliegue (Render) se inyecta vía /env-config.js (window.__FORGEWORKS_API_URL__)
  apiUrl:
    (typeof window !== 'undefined' && (window as any).__FORGEWORKS_API_URL__) ||
    'http://localhost:3000/api',
};
