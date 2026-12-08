# Guía de Demostración Integral — ForgeWorks Core MVC (2 Rubros)

Esta guía resume los pasos exactos y credenciales listas para demostrar los **6 Criterios de Demostración del Core MVC** sobre dos talleres de rubros distintos (**Carpintería** y **Arreglos Florales**).

## 1. Preparación y Seed de 2 Rubros
1. **Backend (`forgeworks_api`, puerto 3000):**
   ```bash
   cd forgeworks_api
   lucky db.migrate
   lucky db.seed_demo_industries
   lucky dev
   ```
2. **Frontend (`forgeworks-web`, puerto 4200):**
   ```bash
   cd forgeworks-web
   ng serve
   ```
3. **Cuentas de demostración (contraseña común: `ForgeWorks2026!`):**
   | Rol | Rubro / Descripción | Correo |
   | :--- | :--- | :--- |
   | **Admin Taller 1** | Carpintería — *Taller Roble & Sierra* | `carpinteria@forgeworks.demo` |
   | **Admin Taller 2** | Arreglos Florales — *Florería Petalia* | `floreria@forgeworks.demo` |
   | **Cliente 1** | Compradora (`Ana Martínez`) | `cliente1@forgeworks.demo` |
   | **Cliente 2** | Comprador (`Carlos Vera`) | `cliente2@forgeworks.demo` |

4. **Verificación de SSE y Caducidad en producción (Render / Nginx):**
   - `GET /api/flows/:id/events?stream=true` responde con `Content-Type: text/event-stream`, `Cache-Control: no-cache`, `Connection: keep-alive` y `X-Accel-Buffering: no`, más latidos `: keep-alive` cada 25 s.
   - `CORSHandler` habilita `Authorization`, `Accept` y `Last-Event-ID` para streaming vía `fetch()` cross-origin.
   - `LotExpirationJob` corre automáticamente cada 60 s al arrancar el servidor (`src/start_server.cr`) y también puede dispararse manualmente con `lucky jobs.expire_lots`.

## 2. Demostración de los 6 Criterios

| # | Criterio | Cómo demostrarlo en vivo |
| :-: | :--- | :--- |
| **1** | **Condición de Nivel 3 en lenguaje natural** | Iniciar sesión como `carpinteria@forgeworks.demo`, abrir *Mesa de comedor a medida* → **Reglas (W13)** y revisar/editar la regla compuesta `Y` (`d.acabado == "manual" Y d.largo_m >= 2.5`) mostrada en español natural. |
| **2** | **Variable de Nivel 4 en el probador** | Abrir **Probador y Publicar (W15)**, simular `d.largo_m = 2.6`, `d.ancho_m = 1.1` y verificar `v.area_m2`, `v.area_con_merma`, `v.horas_taller` y precio objetivo sin alterar el inventario real. |
| **3** | **Dos clientes ven pasos, bloqueos, precio y plazo distintos** | Abrir `/cliente` con `cliente1@forgeworks.demo` (mesa estándar 1.5 m) y `cliente2@forgeworks.demo` (mesa 3.0 m con acabado manual); abrir **«¿Por qué este precio?»** y comparar desglose y plazo. |
| **4** | **Cambio de recurso reencamina en vivo vía SSE solo al cliente afectado** | Con un cliente en *Ramo de Autor Personalizado* (*Florería Petalia*) y otro en *Mesa de comedor* (*Taller Roble & Sierra*), reducir el stock de `Tulipanes Importados` por debajo de 12 (o caducar su lote); la hoja **«Tu encargo cambió» (W5)** aparece únicamente en el cliente dependiente. |
| **5** | **Cambiar una respuesta previa invalida un paso ya completado** | En `FlowRunnerComponent`, retroceder mediante el stepper superior a un paso anterior y cambiar una decisión que invalide una opción ya elegida; el motor reubica al cliente en el paso invalidado y registra `paso_invalidado`. |
| **6** | **Publicación bloqueada con errores y versiones inmutables** | Crear una nueva versión borrador con una referencia inválida y verificar que **Publicar (W16)** bloquea la publicación; mientras tanto, los encargos iniciados en `v1` conservan su `schema_snapshot` SHA-256 original. |

## 3. Cierre del Ciclo de Vida (Cotización, Reserva Firme y Producción)
1. En **Cotización (W6)**, el cliente puede **Aceptar cotización** (reserva firme transaccional `SELECT ... FOR UPDATE` ordenado por `id ASC` + FEFO en perecederos), **Pedir ajuste** o **Rechazar** indicando motivo.
2. En **Instancias y encargos (W17)** (`/instancias`), el taller abre el drawer inspector lateral para auditar la traza **«¿Por qué?»**, ver reservas firmes y avanzar las etapas de producción; el cliente ve el avance en vivo vía SSE en **Seguimiento de Producción (W7)** hasta `completado`.
