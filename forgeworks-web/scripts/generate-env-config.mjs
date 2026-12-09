import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const outFile = resolve(__dirname, '../public/env-config.js');

function normalizeApiUrl(raw) {
  if (!raw || !raw.trim()) return null;
  let value = raw.trim().replace(/\/+$/, '');
  if (!/^https?:\/\//i.test(value)) {
    // Render fromService (property: host) puede entregar "<slug>.onrender.com" o "<slug>"
    if (!value.includes('.') && !value.includes(':') && value !== 'localhost') {
      value = `${value}.onrender.com`;
    }
    value = `https://${value}`;
  }
  if (!value.endsWith('/api')) {
    value = `${value}/api`;
  }
  return value;
}

const rawApi = process.env.API_URL || process.env.API_HOST || '';
const apiUrl = normalizeApiUrl(rawApi);

mkdirSync(dirname(outFile), { recursive: true });

if (apiUrl) {
  writeFileSync(
    outFile,
    `// Generated automatically during Render build\nwindow.__FORGEWORKS_API_URL__ = ${JSON.stringify(apiUrl)};\n`,
    'utf8'
  );
  console.log(`[ForgeWorks Web] Configured runtime API URL: ${apiUrl}`);
} else {
  writeFileSync(
    outFile,
    `// Default local runtime config (falls back to http://localhost:3000/api)\n`,
    'utf8'
  );
  console.log('[ForgeWorks Web] No API_URL/API_HOST set; using local fallback.');
}
