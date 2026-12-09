#!/bin/bash
set -e

echo "==> [ForgeWorks API] Starting production container..."

# Esperar a que PostgreSQL acepte conexiones (útil en el primer arranque del Blueprint)
if [ -n "$DATABASE_URL" ]; then
  echo "==> [ForgeWorks API] Waiting for PostgreSQL..."
  for i in $(seq 1 30); do
    if pg_isready -d "$DATABASE_URL" >/dev/null 2>&1; then
      echo "==> [ForgeWorks API] PostgreSQL is ready."
      break
    fi
    sleep 1
  done
fi

# Ejecutar migraciones pendientes automáticamente
echo "==> [ForgeWorks API] Running database migrations..."
./bin/tasks db.migrate

# Ejecutar siembra idempotente de los 2 rubros de demostración si está habilitado
if [ "${RUN_SEEDS:-false}" = "true" ]; then
  echo "==> [ForgeWorks API] Running demo industries seed (idempotent)..."
  ./bin/tasks db.seed_demo_industries
fi

# Iniciar servidor web de producción en el puerto configurado por Render ($PORT)
echo "==> [ForgeWorks API] Starting Lucky web server on port ${PORT:-10000}..."
exec ./bin/server
