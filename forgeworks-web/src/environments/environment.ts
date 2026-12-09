export const environment = {
  production: false,
  // En despliegue (Render) se inyecta vía /env-config.js (window.__FORGEWORKS_API_URL__); en local usa localhost:3000
  apiUrl:
    (typeof window !== 'undefined' && (window as any).__FORGEWORKS_API_URL__) ||
    'http://localhost:3000/api',
};
