# ForgeWorks — Plataforma Multi-Taller de Cotización, Flujos Dinámicos y Producción

![Lucky Framework](https://img.shields.io/badge/Backend-Lucky%20Framework%201.5-blue?style=for-the-badge&logo=crystal&logoColor=white)
![Crystal Language](https://img.shields.io/badge/Language-Crystal%201.20-black?style=for-the-badge&logo=crystal&logoColor=white)
![Angular](https://img.shields.io/badge/Frontend-Angular%2020%2B%20Signals-DD0031?style=for-the-badge&logo=angular&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/Database-PostgreSQL%2014%2B%20JSONB-336791?style=for-the-badge&logo=postgresql&logoColor=white)
![SSE Real-Time](https://img.shields.io/badge/Real--Time-Server--Sent%20Events-0F766E?style=for-the-badge)
![Tests](https://img.shields.io/badge/Tests-77%20Backend%20%7C%2050%20Frontend-success?style=for-the-badge)

**ForgeWorks** es una plataforma multi-taller para configurar, cotizar, reservar insumos y producir productos hechos a medida bajo un principio central: **«El proceso es un dato, no código»**.

El motor no tiene reglas de carpintería ni de floristería cableadas en el código fuente: cada taller define sus **recursos y lotes físicos** (consumibles, perecederos con caducidad y capacidad), sus **decisiones, variables derivadas, consumos, reglas AST, modelo de costos, etapas de producción y grafo de flujo**, publica una **versión inmutable (snapshot SHA-256)** y el motor ejecuta cada encargo de cliente en tiempo real con **reservas atómicas (`FOR UPDATE` + FEFO)** y **re-encaminamiento en vivo vía Server-Sent Events (SSE)**.

---

## Tabla de Contenidos

1. [Puesta en Marcha y Entorno Local](#1-puesta-en-marcha-y-entorno-local)
2. [Arquitectura MVC y Garantías Técnicas](#2-arquitectura-mvc-y-garantías-técnicas)
3. [Flujo Completo Punta a Punta — Caso 1: Carpintería (*Mesa de comedor a medida*)](#3-flujo-completo-punta-a-punta--caso-1-carpintería-mesa-de-comedor-a-medida)
   - [Fase 0: Datos semilla del taller y definición del producto](#fase-0-datos-semilla-del-taller-y-definición-del-producto)
   - [Fase 1: Validación y publicación del Snapshot Inmutable (SHA-256)](#fase-1-validación-y-publicación-del-snapshot-inmutable-sha-256)
   - [Fase 2: Inicio del encargo y apertura del canal SSE](#fase-2-inicio-del-encargo-y-apertura-del-canal-sse)
   - [Fase 3: Respuesta de decisiones, motor de cálculo y valores exactos esperados](#fase-3-respuesta-de-decisiones-motor-de-cálculo-y-valores-exactos-esperados)
   - [Fase 4: Cotización formal y Reserva Firme Transaccional (`FOR UPDATE`)](#fase-4-cotización-formal-y-reserva-firme-transaccional-for-update)
   - [Fase 5: Avance de etapas de producción en vivo y cierre del encargo](#fase-5-avance-de-etapas-de-producción-en-vivo-y-cierre-del-encargo)
4. [Flujo Reactivo Avanzado — Caso 2: Florería (*Perecederos FEFO y Re-encaminamiento SSE*)](#4-flujo-reactivo-avanzado--caso-2-florería-perecederos-fefo-y-re-encaminamiento-sse)
   - [Asignación FEFO en perecederos y valores esperados del Ramo](#41-asignación-fefo-en-perecederos-y-valores-esperados-del-ramo)
   - [Re-encaminamiento selectivo en tiempo real vía SSE (Criterio #4)](#42-re-encaminamiento-selectivo-en-tiempo-real-vía-sse-criterio-4)
   - [Caducidad automática de lotes (`LotExpirationJob`)](#43-caducidad-automática-de-lotes-lotexpirationjob)
5. [Retroceso de Pasos, Reconciliación de Grafo e Invalidación (Criterio #5)](#5-retroceso-de-pasos-reconciliación-de-grafo-e-invalidación-criterio-5)
6. [Catálogo Completo de Endpoints REST y SSE](#6-catálogo-completo-de-endpoints-rest-y-sse)
7. [Suite de Pruebas y Despliegue en Producción (Render)](#7-suite-de-pruebas-y-despliegue-en-producción-render)

---

## 1. Puesta en Marcha y Entorno Local

### Prerrequisitos
- **Crystal:** `1.20+` y `shards`
- **PostgreSQL:** `14+` corriendo en `127.0.0.1:5432`
- **Node.js:** `20+` y `npm` / Angular CLI

### 1.1 Backend (`forgeworks_api`, puerto `3000`)

```bash
cd forgeworks_api

# 1. Instalar dependencias Crystal
shards install

# 2. Crear base de datos (si es primera vez) y aplicar las 16 migraciones
lucky db.create
lucky db.migrate

# 3. Cargar los 2 talleres de demostración y las 4 cuentas listas (idempotente)
lucky db.seed_demo_industries

# 4. Iniciar servidor HTTP + Worker de caducidad de lotes (puerto 3000)
lucky dev
```

### 1.2 Frontend (`forgeworks-web`, puerto `4200`)

```bash
cd forgeworks-web

# 1. Instalar paquetes
npm install

# 2. Levantar la SPA Angular en http://localhost:4200
npx ng serve
```

### 1.3 Cuentas de demostración precargadas

La tarea [`tasks/db/seed_demo_industries.cr`](forgeworks_api/tasks/db/seed_demo_industries.cr) crea de forma idempotente dos talleres de rubros distintos y cuatro usuarios (contraseña común: **`ForgeWorks2026!`**):

| Rol | Portal inicial | Taller / Descripción | Correo | Contraseña |
| :--- | :--- | :--- | :--- | :--- |
| **Admin Taller 1** | `/recursos` | **Carpintería** — *Taller Roble & Sierra* (Quito, RUC/Cédula `1710034065`) | `carpinteria@forgeworks.demo` | `ForgeWorks2026!` |
| **Admin Taller 2** | `/recursos` | **Arreglos Florales** — *Florería Petalia* (Cuenca, RUC `1710034065001`) | `floreria@forgeworks.demo` | `ForgeWorks2026!` |
| **Cliente 1** | `/cliente` | Compradora: **Ana Martínez** | `cliente1@forgeworks.demo` | `ForgeWorks2026!` |
| **Cliente 2** | `/cliente` | Comprador: **Carlos Vera** | `cliente2@forgeworks.demo` | `ForgeWorks2026!` |

---

## 2. Arquitectura MVC y Garantías Técnicas

ForgeWorks implementa el patrón **MVC** en tres capas desacopladas (Backend API REST/SSE en Crystal/Lucky + Frontend SPA en Angular 20+):

```mermaid
flowchart LR
    subgraph FE["Frontend Angular 20+ (forgeworks-web)"]
        V_FE["View: .html + .scss + MainLayout"]
        VM_FE["Controller/ViewModel: .ts Signals + Guards + Routes"]
        S_FE["Model Cliente: Services HTTP/SSE + AuthInterceptor"]
    end

    subgraph BE["Backend Lucky 1.5 + Avram (forgeworks_api)"]
        ACT["Controller: src/actions/api/* (ApiAction + JWT)"]
        SVC["Model Dominio: src/services/* + core/language/* + jobs/*"]
        ORM["Model Persistencia: models/ + queries/ + operations/"]
        SER["View API: src/serializers/* (JSON)"]
    end

    DB[("PostgreSQL (16 migraciones)")]

    V_FE <--> VM_FE <--> S_FE
    S_FE -->|"HTTP REST + JWT / SSE"| ACT
    ACT --> SVC --> ORM <--> DB
    ACT --> ORM
    ACT --> SER -->|"JSON / text/event-stream"| S_FE
```

### Garantías críticas implementadas en el servidor (nunca delegadas al navegador)

1. **Aislamiento multi-taller estricto:** Toda petición protegida hereda de [`ApiAction`](forgeworks_api/src/actions/api_action.cr), valida el JWT con `Api::Auth::RequireAuthToken` y obtiene `current_workshop` exclusivamente desde `current_user.workshop_id` en base de datos.
2. **Dinero entero en centavos (`Int64`):** Precios, costos de recursos, ajustes de reglas y cotizaciones (`cost_cents`, `total_cost_cents`, `final_price_cents`) se almacenan y operan en enteros de centavos para eliminar errores de punto flotante (`CostService`).
3. **Validación fiscal y de perecederos en operaciones Avram:**
   - Cédula y RUC ecuatoriano (Módulo 10 y Módulo 11) en [`identification_validator.cr`](forgeworks_api/src/utils/identification_validator.cr) y [`identification_validations.cr`](forgeworks_api/src/operations/mixins/identification_validations.cr).
   - Caducidad obligatoria (`expires_at > received_at` y `expires_at >= Time.utc` al crear) en [`save_resource_lot.cr`](forgeworks_api/src/operations/save_resource_lot.cr).
4. **Cero código arbitrario (`eval` prohibido):** Las fórmulas matemáticas se resuelven mediante [`ExpressionEvaluator`](forgeworks_api/src/utils/expression_evaluator.cr) y las condiciones lógicas mediante un intérprete AST propio en [`src/core/language/`](forgeworks_api/src/core/language/evaluator.cr).
5. **Auditoría inmutable (*append-only*):** Cada transición de un encargo escribe un registro en `instance_events` (`iniciado`, `avanzado`, `paso_invalidado`, `reencaminado`, `cotizacion_aceptada`, `cotizacion_rechazada`, `ajuste_solicitado`, `reserva_firme`, `avance_produccion`) con el `trace_json` completo («¿Por qué?»).

---

## 3. Flujo Completo Punta a Punta — Caso 1: Carpintería (*Mesa de comedor a medida*)

A continuación se recorre el ciclo de vida completo de un encargo real en **Taller Roble & Sierra** (`MESA-COM-01`), desde la configuración del producto hasta su entrega final, indicando **qué hacer en la interfaz**, **qué ejecuta el código por detrás** y **los valores exactos esperados**.

---

### Fase 0: Datos semilla del taller y definición del producto

Definido en [`tasks/db/seed_demo_industries.cr`](forgeworks_api/tasks/db/seed_demo_industries.cr) (líneas 10–113). Puedes inspeccionarlo iniciando sesión como **`carpinteria@forgeworks.demo`** en `/recursos` y `/productos` → **Configurar**.

#### A. Recursos e Inventario inicial (`/recursos`)

| Recurso (`internal_name`) | Tipo | Unidad | Costo unitario | Stock / Capacidad inicial |
| :--- | :--- | :--- | ---: | :--- |
| Madera de Roble (`roble`) | `consumible` | `m2` | `4500` centavos (`$45.00/m²`) | Lote `L-ROBLE-01`: **`50.0 m²`** |
| Barniz Mate (`barniz_mate`) | `consumible` | `L` | `2000` centavos (`$20.00/L`) | Lote `L-BARNIZ-01`: **`20.0 L`** |
| Horas de Carpintería (`horas_carpinteria`) | `capacidad` | `h` | `1800` centavos (`$18.00/h`) | **`40.0 h/semana`** (`8.0 h/día`) |

#### B. Estructura del producto `MESA-COM-01` (*Mesa de comedor a medida*)

1. **Decisiones (`product_decisions`):**
   - `d.largo_m`: número (`m`), requerido, rango `[1.2, 4.0]`.
   - `d.ancho_m`: número (`m`), requerido, rango `[0.8, 1.5]`.
   - `d.acabado`: opciones, requerido:
     - `"barniz"` → *Barniz estándar* (etiqueta `clasico`)
     - `"manual"` → *Acabado manual artesanal* (etiqueta `artesanal`)

2. **Variables derivadas (`product_variables`, ordenadas por `eval_order`):**
   - `v.area_m2` (`eval_order: 0`) = `d.largo_m * d.ancho_m`
   - `v.area_con_merma` (`eval_order: 1`) = `v.area_m2 * 1.15` *(15% de merma de corte)*
   - `v.horas_taller` (`eval_order: 2`) = `ceil(v.area_m2 * 3) + 2`

3. **Consumos de recursos (`product_resource_consumptions`):**
   - `roble` = `v.area_con_merma`
   - `barniz_mate` = `round(v.area_m2 * 0.35, 2)`
   - `horas_carpinteria` = `v.horas_taller`

4. **Regla Nivel 3 compuesta (`rules` + `rule_actions`):**
   - **Nombre:** *Acabado artesanal en mesa grande* (prioridad `1`).
   - **AST JSON (`condition_json`):**
     ```json
     {
       "type": "group",
       "operator": "y",
       "children": [
         { "type": "comparison", "left": { "type": "ref", "namespace": "d", "key": "acabado" }, "operator": "=", "right": { "type": "literal", "value": "manual" } },
         { "type": "comparison", "left": { "type": "ref", "namespace": "d", "key": "largo_m" }, "operator": ">=", "right": { "type": "literal", "value": 2.5 } }
       ]
     }
     ```
   - **Acciones si resulta `true`:**
     1. `ajustar_precio`: `+$45.00` (`4500` centavos, etiqueta *"Trabajo artesanal en tablero extendido"*).
     2. `agregar_tiempo`: `+2` días (*"Curado extra de acabado manual"*).
     3. `aviso` (`warning`): *"El acabado manual en mesas de 2.5m o más requiere 2 días adicionales de curado."*

5. **Modelo de costos (`cost_models`):**
   - `fixed_cost_cents`: `2500` (`$25.00`)
   - `labor_rate_cents_per_hour`: `1800` (`$18.00/h`)
   - `indirect_cost_bp`: `500` (`5.00%` sobre costo directo)
   - `margin_min_bp`: `1500` (`15.00%` para precio piso)
   - `margin_target_bp`: `3000` (`30.00%` para precio objetivo)
   - `craft_premium_cents`: `3000` (`$30.00` de prima artesanal fija sobre el objetivo)
   - `range_band_bp`: `1000` (`±10.00%` por defecto en `CostService`)
   - `rounding_step_cents`: `100` (redondeo al dólar entero más cercano)
   - `breakdown_visibility`: `"detailed"`

6. **Etapas de producción (`production_stages`, todas asignadas a `horas_carpinteria`):**
   - Etapa 1 — **Corte y dimensionado:** `hours_expr = v.horas_taller * 0.4`, `wait_hours_expr = 0`
   - Etapa 2 — **Ensamble y lijado:** `hours_expr = v.horas_taller * 0.4`, `wait_hours_expr = 12` *(12 h = 0.5 días de secado de cola)*
   - Etapa 3 — **Acabado y secado:** `hours_expr = v.horas_taller * 0.2`, `wait_hours_expr = 24` *(24 h = 1.0 día de curado)*

7. **Grafo de flujo (`graph_nodes` + `graph_edges`):**
   ```mermaid
   flowchart LR
       N1["Inicio (inicio)"] --> N2["Medidas y Acabado (paso)"]
       N2 --> N3["Cotización (cotizacion)"]
       N3 --> N4["Producción (produccion)"]
       N4 --> N5["Entrega (fin)"]
   ```

---

### Fase 1: Validación y publicación del Snapshot Inmutable (SHA-256)

#### Qué hace el usuario
En `/productos/:id/configurar` → pestaña **Probador y Publicar (W15/W16)**:
1. Puede simular en vivo (por ejemplo `largo_m = 2.6`, `ancho_m = 1.1`, `acabado = "manual"`) llamando a `POST /api/product_versions/:id/simulate` (`SimulatorService.run`) **sin tocar el inventario real** y verificando `area_m2 = 2.86`, `area_con_merma = 3.289`, `horas_taller = 11`, **Precio Objetivo = `$609.00`** y **Plazo = `5 días`**.
2. Al presionar **Publicar versión**, el frontend llama a `POST /api/product_versions/:id/publish`.

#### Qué ocurre por detrás (justificación de código)
Archivo: [`forgeworks_api/src/services/version_publisher.cr`](forgeworks_api/src/services/version_publisher.cr) (`VersionPublisher.publish`, líneas 26–69).

1. **Bloqueo ante errores (Criterio #6):** Ejecuta `PublicationValidator.validate(version_id)` ([`publication_validator.cr`](forgeworks_api/src/services/publication_validator.cr)), el cual verifica:
   - Que el grafo sea conexo, tenga nodo `inicio` y `fin`, sin nodos huérfanos ni ciclos destructivos (`GraphDiagnosticsService`).
   - Que no existan ciclos en las fórmulas de variables (`DependencyGraphResolver`).
   - Que todas las referencias `d.`, `v.`, `r.` en variables, consumos y reglas AST existan (`Core::Language::AstValidator`).
   - Si hay errores, devuelve `published: false` con la lista exacta de errores y **bloquea la publicación**.
2. **Construcción del Snapshot Canónico:** `VersionPublisher.build_canonical_snapshot(version)` (líneas 213–359) serializa decisiones, variables, consumos, costos, etapas, reglas, nodos y aristas con llaves ordenadas determinísticamente.
3. **Huella criptográfica SHA-256:**
   ```crystal
   snapshot_json_str = build_canonical_snapshot(version)
   sha_hash = Digest::SHA256.hexdigest(snapshot_json_str)
   ```
4. **Persistencia transaccional:** Dentro de `AppDatabase.transaction`, marca `product_versions.status = "published"`, guarda `schema_snapshot` y `sha_hash`, y apunta `products.published_version_id = version.id`.
5. **Inmutabilidad garantizada:** Para editar un producto ya publicado, el taller usa `POST /api/products/:id/versions/clone` (`VersionPublisher.clone_to_draft`, líneas 71–211), que clona toda la definición a una nueva versión `v2 (draft)` remapeando IDs de decisiones, etapas y nodos. Las instancias ya iniciadas en `v1` siguen leyendo **su propio `schema_snapshot`** y nunca se rompen.

---

### Fase 2: Inicio del encargo y apertura del canal SSE

#### Qué hace el usuario
1. Inicia sesión como **`cliente1@forgeworks.demo`** (Ana) o **`cliente2@forgeworks.demo`** (Carlos) en `/login`.
2. El sistema redirige a `/cliente` ([`client-home.component.ts`](forgeworks-web/src/app/pages/client-home/client-home.component.ts)), que consulta `GET /api/catalog` (`CatalogService`).
3. Haz clic en **Configurar encargo** sobre **Mesa de comedor a medida**. El frontend ejecuta `POST /api/flows` con `{ "product_id": <id> }` y navega a `/encargos/:id` ([`flow-runner.component.ts`](forgeworks-web/src/app/pages/flow-runner/flow-runner.component.ts)).

#### Qué ocurre por detrás (justificación de código)
Archivo: [`forgeworks_api/src/services/flow_engine_service.cr`](forgeworks_api/src/services/flow_engine_service.cr) (`FlowEngineService.start`, líneas 19–101).

1. **Anclaje de versión:** Busca `product.published_version_id` y deserializa el `schema_snapshot` mediante [`SnapshotLoader.load(version)`](forgeworks_api/src/services/snapshot_loader.cr).
2. **Carga sin N+1:** Carga todos los recursos del taller y sus lotes en una única consulta con preload (`ResourceQuery.new.workshop_id(...).preload_resource_lots`, línea 404).
3. **Evaluación inicial y salto del nodo `inicio`:**
   - Ejecuta `SnapshotEvaluator.evaluate(snapshot, empty_answers, workshop_resources)`.
   - `ReachabilityService.find_first_interactive_node` avanza automáticamente por la arista por defecto `Inicio -> Medidas y Acabado`.
4. **Transacción inicial (`AppDatabase.transaction`, líneas 50–84):**
   - Crea la fila en `instances` (`status: "en_curso"`, `current_node_id: n2.id`, `context_json: {}`).
   - Sincroniza **`instance_resource_deps`** (`sync_resource_deps`, líneas 407–419) registrando los IDs de `roble`, `barniz_mate` y `horas_carpinteria` — esta tabla pivote es la que permite después el re-encaminamiento selectivo sin escanear toda la base de datos.
   - Inserta el primer evento append-only en `instance_events` con `event_type: "iniciado"`.
5. **Suscripción SSE en el Frontend:** Al montar `/encargos/:id`, [`FlowEventsService.connect(instanceId)`](forgeworks-web/src/app/core/services/flow-events.service.ts) abre una conexión persistente `fetch()` a `GET /api/flows/:id/events?stream=true` enviando `Authorization: Bearer <JWT>`. En el backend, [`Api::Flows::Events`](forgeworks_api/src/actions/api/flows/events.cr) suscribe un `Channel(SseMessage)` en [`SseBroker`](forgeworks_api/src/services/sse_broker.cr) y mantiene viva la conexión con latidos `: keep-alive` cada 25 segundos.

---

### Fase 3: Respuesta de decisiones, motor de cálculo y valores exactos esperados

Para estudiar y demostrar el **Criterio #3** (*dos clientes sobre el mismo producto obtienen pasos/avisos, precio y plazo distintos*), probaremos dos configuraciones sobre `MESA-COM-01`:

- **Escenario A (`cliente1`, Ana Martínez — Mesa estándar):** `largo_m = 1.5`, `ancho_m = 0.9`, `acabado = "barniz"`
- **Escenario B (`cliente2`, Carlos Vera — Mesa grande artesanal):** `largo_m = 3.0`, `ancho_m = 1.0`, `acabado = "manual"`

#### Qué hace el usuario
Completa el formulario de **Medidas y Acabado** en `/encargos/:id` y hace clic en **Continuar** (`POST /api/flows/:id/advance`).

#### Qué ocurre por detrás paso a paso (justificación de código)
Archivo principal: [`flow_engine_service.cr`](forgeworks_api/src/services/flow_engine_service.cr) (`FlowEngineService.advance`, líneas 168–400).

1. **Bloqueo pesimista contra envíos concurrentes (línea 178):**
   ```crystal
   locked_id = AppDatabase.query_one?("SELECT id FROM instances WHERE id = $1 FOR UPDATE", instance_id, as: Int64)
   ```
   Si el cliente hace doble clic rápido en «Continuar», la segunda petición espera hasta que la primera termine la transacción.
2. **Validación estricta de paso ([`answer_validator.cr`](forgeworks_api/src/services/answer_validator.cr)):**
   `AnswerValidator.validate_step` (invocado en línea 255) verifica campos requeridos, rangos (`1.2 <= largo_m <= 4.0`, `0.8 <= ancho_m <= 1.5`) y opciones bloqueadas por reglas activas. Si algo falla, responde `HTTP 422` con errores por campo.
3. **Evaluación de stock vivo descontando reservas firmes ([`snapshot_evaluator.cr`](forgeworks_api/src/services/snapshot_evaluator.cr), líneas 51–65):**
   - Consulta en **1 sola query SQL** cuánto stock ya está comprometido en estado `'firme'` por otros encargos:
     ```sql
     SELECT resource_id, COALESCE(SUM(quantity), 0)::float8
     FROM reservations
     WHERE resource_id IN (...) AND status = 'firme'
     GROUP BY resource_id
     ```
   - Para `consumible`/`perecedero`, suma solo lotes activos y no vencidos (`lot.active? && !lot.expired?`) y resta `reserved`.
   - Para `capacidad`, toma `capacity_per_week` (`40.0 h`) y resta `reserved`.
4. **Evaluación en cascada de variables y consumos (`snapshot_evaluator.cr`, líneas 90–115):**
   Evalúa cada expresión en `eval_order` con `ExpressionEvaluator.evaluate` inyectando `d.*` y `v.*`:

   | Variable / Consumo | Fórmula | Escenario A (`1.5 × 0.9`, `barniz`) | Escenario B (`3.0 × 1.0`, `manual`) |
   | :--- | :--- | ---: | ---: |
   | `v.area_m2` | `d.largo_m * d.ancho_m` | **`1.35 m²`** | **`3.00 m²`** |
   | `v.area_con_merma` | `v.area_m2 * 1.15` | **`1.5525 m²`** | **`3.45 m²`** |
   | `v.horas_taller` | `ceil(v.area_m2 * 3) + 2` | `ceil(4.05) + 2` = **`7 h`** | `ceil(9.00) + 2` = **`11 h`** |
   | Consumo `roble` | `v.area_con_merma` | **`1.5525 m²`** | **`3.45 m²`** |
   | Consumo `barniz_mate` | `round(v.area_m2 * 0.35, 2)` | `round(0.4725, 2)` = **`0.47 L`** | `round(1.05, 2)` = **`1.05 L`** |
   | Consumo `horas_carpinteria` | `v.horas_taller` | **`7.0 h`** | **`11.0 h`** |

5. **Evaluación del motor de reglas AST ([`core/language/evaluator.cr`](forgeworks_api/src/core/language/evaluator.cr)):**
   `Core::Language::Evaluator.evaluate(condition, eval_ctx)` evalúa recursivamente el grupo `Y` y construye un árbol `EvaluationTrace`:
   - **Escenario A:** `("barniz" = "manual")` es `false` ∧ `(1.5 >= 2.5)` es `false` ⇒ **Regla NO disparada** (`adjustments_cents = 0`, `rule_extra_days = 0`, sin aviso).
   - **Escenario B:** `("manual" = "manual")` es `true` ∧ `(3.0 >= 2.5)` es `true` ⇒ **Regla DISPARADA**:
     - `ajustar_precio`: **`+4500` centavos (`+$45.00`)**
     - `agregar_tiempo`: **`+2.0` días**
     - `aviso`: *"El acabado manual en mesas de 2.5m o más requiere 2 días adicionales de curado."*

6. **Cálculo de Plazo Estimado ([`lead_time_service.cr`](forgeworks_api/src/services/lead_time_service.cr), líneas 44–121):**
   Capacidad diaria: `daily_cap = capacity_per_week / 5.0 = 40.0 / 5.0 = 8.0 h/día` (línea 72). Fórmula por etapa: `work_days = work_h / daily_cap`, `wait_days = wait_h / 24.0`, y total: `max(1, ceil(total_days_float + rule_extra_days))` (línea 112).

   | Etapa de producción | Escenario A (`7 h` trabajo) | Escenario B (`11 h` trabajo) |
   | :--- | :--- | :--- |
   | **1. Corte y dimensionado** (`0.4 × h`, espera `0 h`) | `2.80 h / 8 = 0.35 d` | `4.40 h / 8 = 0.55 d` |
   | **2. Ensamble y lijado** (`0.4 × h`, espera `12 h`) | `2.80 h / 8 + 0.50 = 0.85 d` | `4.40 h / 8 + 0.50 = 1.05 d` |
   | **3. Acabado y secado** (`0.2 × h`, espera `24 h`) | `1.40 h / 8 + 1.00 = 1.175 d` | `2.20 h / 8 + 1.00 = 1.275 d` |
   | **Subtotal etapas (`total_days_float`)** | `2.375 días` | `2.875 días` |
   | **Extra por regla (`rule_extra_days`)** | `+0.0 días` | **`+2.0 días`** |
   | **Plazo final (`ceil(...)`)** | **`3 días`** | **`5 días`** |

7. **Cálculo de Costos y Precio Final en centavos ([`cost_service.cr`](forgeworks_api/src/services/cost_service.cr), líneas 40–157):**
   - Los recursos de tipo `capacidad` se omiten del rubro `materiales` (`next if res.capacidad?`, línea 63) porque la mano de obra se calcula desde `total_stage_hours * labor_rate_cents_per_hour` (línea 75), evitando doble cobro.
   - Los porcentajes en *basis points* (`bp`) usan división entera exacta: `apply_bp(base, bp) = (base * bp) // 10_000` (línea 47).
   - El redondeo al escalón de `$1.00` (`step = 100`) usa `((amount + 50) // 100) * 100` (línea 43).

   | Concepto en `CostService` | Fórmula exacta | Escenario A (`1.5 × 0.9`, `barniz`) | Escenario B (`3.0 × 1.0`, `manual`) |
   | :--- | :--- | ---: | ---: |
   | Material: Madera de Roble | `round(roble_qty × 4500)` | `6986 c` (`$69.86`) | `15525 c` (`$155.25`) |
   | Material: Barniz Mate | `round(barniz_qty × 2000)` | `940 c` (`$9.40`) | `2100 c` (`$21.00`) |
   | **Subtotal Materiales** | suma materiales | `7926 c` (`$79.26`) | `17625 c` (`$176.25`) |
   | Mano de obra (`$18.00/h`) | `round(horas × 1800)` | `12600 c` (`$126.00`) | `19800 c` (`$198.00`) |
   | Costos fijos | `fixed_cost_cents` | `2500 c` (`$25.00`) | `2500 c` (`$25.00`) |
   | **Costo Directo (`direct_cost`)** | mat + mano_obra + fijos | `23026 c` (`$230.26`) | `39925 c` (`$399.25`) |
   | Costos indirectos (`500 bp` = 5%) | `(direct_cost × 500) // 10000` | `1151 c` (`$11.51`) | `1996 c` (`$19.96`) |
   | **Costo Total (`costo_total`)** | `direct_cost + indirect` | **`24177 c` (`$241.77`)** | **`41921 c` (`$419.21`)** |
   | Piso sin redondeo (`+15%`) | `costo_total + apply_bp(1500)` | `27803 c` | `48209 c` |
   | Objetivo sin redondeo (`+30% + $30`) | `costo_total + apply_bp(3000) + 3000` | `34430 c` | `57497 c` |
   | Ajuste por regla (`ajustar_precio`) | `adjustments_cents` | `0 c` (`$0.00`) | **`+4500 c` (`+$45.00`)** |
   | **Precio Piso (`piso_cents`)** | `round_to_step(piso_raw + adj, 100)` | **`$278.00`** (`27800 c`) | **`$527.00`** (`52700 c`) |
   | **Precio Objetivo (`objetivo_cents`)** | `round_to_step(obj_raw + adj, 100)` | **`$344.00`** (`34400 c`) | **`$620.00`** (`62000 c`) |
   | **Rango de Cotización (`±10%`)** | `[obj - 10%, obj + 10%]` redondeado | **`$310.00 – $378.00`** | **`$558.00 – $682.00`** |
   | **Plazo Estimado** | `LeadTimeService` | **`3 días`** | **`5 días`** |

8. **Transición a Cotización (`flow_engine_service.cr`, líneas 304–380):**
   - `ReachabilityService.reconcile` determina que el siguiente nodo es `Cotización` (`node_type == "cotizacion"`).
   - Actualiza `instances.status = "cotizado"`, guarda el `context_json` y los pasos completados, escribe el evento append-only `avanzado` (con todo el `trace_json`) y llama a `upsert_quote_for_instance` (líneas 422–477) creando la fila en `quotes` con `response_status = "pendiente"` y el desglose detallado.

---

### Fase 4: Cotización formal y Reserva Firme Transaccional (`FOR UPDATE`)

#### Qué hace el usuario
En la pantalla **Cotización (W6)** de `/encargos/:id`, el cliente puede:
- Desplegar **«¿Por qué este precio?»** para auditar el desglose exacto de materiales, mano de obra, costos fijos, indirectos y recargos por reglas.
- Elegir una de tres acciones (`POST /api/flows/:id/quote/respond`, [`respond_quote.cr`](forgeworks_api/src/actions/api/flows/respond_quote.cr)):
  1. **Aceptar cotización (`"accept"`):** Compromete stock real y pasa a producción.
  2. **Pedir ajuste (`"adjust"`):** Marca la cotización como `ajuste_solicitado`, devuelve la instancia a `en_curso` en el último nodo de decisión y registra evento `ajuste_solicitado`.
  3. **Rechazar (`"reject"` + `reason` obligatorio):** Si falta motivo responde `HTTP 422`. Si hay una arista de recuperación etiquetada desde el nodo cotización regresa a ella; de lo contrario pasa la instancia a `cancelado` y registra `cotizacion_rechazada`.

#### Qué ocurre por detrás al presionar «Aceptar cotización» (justificación de código)
Archivos: [`flow_engine_service.cr`](forgeworks_api/src/services/flow_engine_service.cr) (líneas 520–590) y [`resource_reservation_service.cr`](forgeworks_api/src/services/resource_reservation_service.cr) (`reserve!`, líneas 61–161).

1. **Bloqueo determinista contra *deadlocks* y sobreventa:**
   Recolecta todos los recursos requeridos y también sus posibles sustitutos configurados, los ordena estrictamente por `id ASC` y ejecuta en PostgreSQL:
   ```sql
   SELECT id FROM resources WHERE id IN (...) ORDER BY id ASC FOR UPDATE
   ```
   **¿Por qué `ORDER BY id ASC`?** Si el Cliente 1 y el Cliente 2 aceptan simultáneamente dos cotizaciones que compiten por los mismos recursos (ej. recurso #1 y recurso #2), ambos adquieren los locks **en el mismo orden exacto** (#1 luego #2). Esto hace matemáticamente imposible un interbloqueo (*deadlock*) y serializa el chequeo de stock: si solo queda stock para uno, el primero reserva y el segundo recibe `InsufficientStockError`.
2. **Asignación y respaldo por sustitutos (`try_allocate_resource`, líneas 219–285):**
   - Bajo el lock, consulta `firm_reserved_by_resource` y verifica si `disponible >= requerido`.
   - Si no alcanza para un recurso, busca en `resource_substitutes` un sustituto activo y convierte la cantidad multiplicando por `sub.factor` (`converted_qty = (needed * sub.factor).round(4)`).
   - Para nuestro **Escenario B (`3.0 × 1.0`, `manual`)**, se insertan filas en `reservations` con `status = "firme"`:
     - `roble`: **`3.45 m²`** (stock libre restante de `L-ROBLE-01`: `50.0 - 3.45 = 46.55 m²`).
     - `barniz_mate`: **`1.05 L`** (stock libre restante de `L-BARNIZ-01`: `20.0 - 1.05 = 18.95 L`).
     - `horas_carpinteria`: horas reservadas contra la capacidad semanal de `40.0 h` (consumo `11.0 h` + etapas `11.0 h` = `22.0 h`, quedando `18.0 h` libres).
   - Inserta el evento append-only `reserva_firme` con los IDs bloqueados en `trace_json`.
3. **Resiliencia ante stock agotado en el último segundo (líneas 558–584):**
   Si otro cliente agotó el último stock milisegundos antes, `reserve!` lanza `InsufficientStockError` (haciendo *rollback* limpio de la transacción). `FlowEngineService` captura la excepción, devuelve la instancia a `en_curso`, registra un evento `reencaminado` (`cause: "stock_insuficiente_al_aceptar"`) y muestra alternativas al cliente en lugar de un error 500.
4. **Cierre comercial y propagación post-commit:**
   - Actualiza `Quote` → `response_status = "aceptada"` y `responded_at = Time.utc`.
   - Actualiza `Instance` → `status = "en_produccion"` y `current_node_id = <nodo Producción>`.
   - Registra el evento append-only `cotizacion_aceptada`.
   - **Tras confirmar el commit** (líneas 587–589), invoca `ReroutingService.recalculate_for_resource(rid, "reserva_firme", exclude_instance_id: instance.id)` para recalcular en vivo cualquier *otra* instancia activa que pudiera haberse quedado sin stock por esta reserva.

---

### Fase 5: Avance de etapas de producción en vivo y cierre del encargo

#### Qué hace el usuario
1. **Vista del Cliente (`/encargos/:id`):** Al aceptar la cotización, la vista cambia automáticamente a **Seguimiento de Producción (W7)** mostrando las 3 etapas (*Corte y dimensionado*, *Ensamble y lijado*, *Acabado y secado*) en estado pendiente, además del botón **«Ver el camino de mi encargo»** que consulta `GET /api/flows/:id/events`.
2. **Vista del Taller (`/instancias`, sesión `carpinteria@forgeworks.demo`):**
   - El taller ve el nuevo encargo en estado **`En producción`** dentro de [`InstanciasComponent`](forgeworks-web/src/app/pages/instancias/instancias.ts).
   - Al hacer clic en la fila, se abre el **drawer inspector lateral** con 3 pestañas:
     - **Producción:** Permite registrar notas y marcar cada etapa como **Iniciar (`en_progreso`)** o **Completar (`completada`)**.
     - **Traza «¿Por qué?»:** Muestra la línea temporal completa de eventos append-only (`iniciado`, `avanzado`, `reserva_firme`, `cotizacion_aceptada`, `avance_produccion`) con las reglas evaluadas.
     - **Reservas:** Muestra cada recurso y lote comprometido (`firme` → `consumida`).

#### Qué ocurre por detrás (justificación de código)
Archivo: [`forgeworks_api/src/actions/api/instances/record_production_event.cr`](forgeworks_api/src/actions/api/instances/record_production_event.cr) (`POST /api/instances/:id/production_events`, líneas 1–126).

1. **Aislamiento de taller:** Verifica `instance.workshop_id == current_user.workshop_id` (HTTP 403 si otro taller intenta modificarlo).
2. **Registro append-only y verificación de cierre (líneas 42–104):**
   - Inserta un evento `avance_produccion` con `stage_name`, `stage_status` (`"en_progreso"` o `"completada"`), `notes` y `recorded_by`.
   - Reconstruye el estado de todas las etapas desde los eventos `avance_produccion` en orden cronológico y comprueba:
     ```crystal
     all_done = snapshot.stages.all? { |st| completed_stages.includes?(st.name) }
     ```
   - **Al marcar como `"completada"` la 3.ª etapa (*Acabado y secado*):**
     - Mueve `instance.current_node_id` al nodo `Entrega` (`fin`).
     - Cambia `instance.status` a **`"completado"`**.
     - Convierte todas las reservas de la instancia de **`status = "firme"`** a **`status = "consumida"`** (líneas 97–99).
3. **Actualización en tiempo real en el navegador del cliente (líneas 107–114):**
   Publica el evento por `SseBroker.publish(instance.id, "avance_produccion", ...)`. El navegador del cliente recibe el frame SSE en `FlowEventsService`, recarga el estado de la instancia y marca el paso en verde **sin recargar la página**, hasta mostrar el cierre final **Completado**.

---

## 4. Flujo Reactivo Avanzado — Caso 2: Florería (*Perecederos FEFO y Re-encaminamiento SSE*)

El segundo rubro seeded (**Florería Petalia**, cuenta `floreria@forgeworks.demo`, producto **`RAMO-AUT-01` — *Ramo de Autor Personalizado***) demuestra el manejo de **lotes perecederos con algoritmo FEFO**, **caducidad automática** y **re-encaminamiento selectivo vía SSE**.

### 4.1 Asignación FEFO en perecederos y valores esperados del Ramo

#### Datos iniciales seeded (`tasks/db/seed_demo_industries.cr`, líneas 135–233)
- **Rosas Rojas Frescas (`rosas_rojas`):** `perecedero`, `$1.50/tallo` (`150 c`), lote `L-ROSA-01` (`60` tallos, caduca en `+4 días`).
- **Tulipanes Importados (`tulipanes`):** `perecedero`, `$2.80/tallo` (`280 c`), lote `L-TULIP-01` (`24` tallos, caduca en `+2 días`).
- **Cinta Satinada (`cinta_satinada`):** `consumible`, `$1.20/m` (`120 c`), lote `L-CINTA-01` (`100 m`).
- **Horas de Floristería (`horas_floristeria`):** `capacidad`, `$14.00/h` (`1400 c`), `35.0 h/semana` (`7.0 h/día`).
- **Variable:** `v.horas_armado = round(d.tallos / 12 + 0.5, 2)`.
- **Regla viva ligada al inventario:** `r.tulipanes.disponible < 12` ⇒ `bloquear_opcion("flor_principal", "tulipanes", reason: "Lote de tulipanes frescos insuficiente o caducado")`.
- **Modelo de costos:** `fixed_cost_cents = 800`, `labor_rate = 1400`, `indirect = 5%`, `margin_min = 15%`, `margin_target = 35%`, `craft_premium = 1000` (`$10.00`).

#### Valores esperados para un encargo de **18 tallos** (`flor_principal = "rosas"`, `tallos = 18`, `envoltura = "kraft"`)
- `v.horas_armado` = `round(18 / 12 + 0.5, 2)` = **`2.0 h`**
- Materiales: `18 × $1.50` (`$27.00`) + `2 m cinta × $1.20` (`$2.40`) = **`$29.40`** (`2940 c`)
- Mano de obra (`2.0 h × $14.00/h`): **`$28.00`** (`2800 c`)
- Costo fijo: **`$8.00`** (`800 c`) → Directo: **`$65.40`** (`6540 c`) → Indirecto 5%: **`$3.27`** (`327 c`)
- **Costo Total:** **`$68.67`** (`6867 c`)
- **Precio Piso (+15%):** **`$79.00`** | **Precio Objetivo (+35% + `$10.00`):** **`$103.00`** | **Rango (±10%):** **`$93.00 – $113.00`**
- **Plazo estimado:** `(1.0h/7 + 2h/24) + (1.0h/7) = 0.369 días` → `ceil` = **`1 día`**.

#### Cómo funciona el algoritmo FEFO en código
En [`resource_reservation_service.cr`](forgeworks_api/src/services/resource_reservation_service.cr) (`try_allocate_resource`, líneas 225–270):
1. Filtra únicamente lotes `active` y no expirados (`!lot.expired?`).
2. Bloquea los lotes en orden estricto de vencimiento más próximo (**First-Expired, First-Out**):
   ```sql
   SELECT id FROM resource_lots
   WHERE id IN (...)
   ORDER BY COALESCE(expires_at, '9999-12-31'::timestamptz) ASC, id ASC
   FOR UPDATE
   ```
3. Si un cliente pide `24` tallos y el lote que vence mañana solo tiene `10` disponibles mientras que un lote que vence en 5 días tiene `30`, el servicio crea automáticamente **dos filas en `reservations`**: una por `10` tallos apuntando al lote más próximo a vencer y otra por `14` tallos apuntando al siguiente lote.

---

### 4.2 Re-encaminamiento selectivo en tiempo real vía SSE (Criterio #4)

#### Cómo probarlo en vivo
1. Abre dos sesiones en paralelo (por ejemplo, ventana normal + ventana incógnito):
   - **Cliente 1 (`cliente1@forgeworks.demo`):** Inicia un encargo de **Ramo de Autor Personalizado**, elige **`Tulipanes Importados`** (`18` tallos) y avanza al paso **Presentación** (deja la pestaña abierta).
   - **Cliente 2 (`cliente2@forgeworks.demo`):** Tiene abierto un encargo de **Mesa de comedor a medida** (*Taller Roble & Sierra*).
2. En una tercera sesión como **`floreria@forgeworks.demo`**, entra a `/recursos`, selecciona **Tulipanes Importados** y reduce la cantidad del lote `L-TULIP-01` de `24` a **`8`** (por debajo de `12`).

#### Resultado esperado y justificación de código

```mermaid
sequenceDiagram
    actor Floreria as "Florería Petalia (/recursos)"
    participant API as "Api::ResourceLots::Update"
    participant RR as "ReroutingService"
    participant SSE as "SseBroker"
    participant C1 as "Cliente 1 (Ramo — afectado)"
    participant C2 as "Cliente 2 (Mesa — independiente)"

    Floreria->>API: PUT /api/resource_lots/:id (quantity: 8)
    API->>RR: recalculate_for_resource(tulipanes.id, "lote_actualizado")
    RR->>RR: Query instance_resource_deps WHERE resource_id = tulipanes.id
    Note over RR,C2: Cliente 2 NO aparece en deps → NO se toca ni recibe notificación
    RR->>RR: Lock instance FOR UPDATE + SnapshotEvaluator (r.tulipanes.disponible = 8 < 12)
    RR->>RR: Regla bloquea "tulipanes" → ReachabilityService invalida paso "Flores y Cantidad"
    RR->>RR: Persiste evento append-only "reencaminado" (diff before/after)
    RR->>SSE: SseBroker.publish(inst_c1.id, "reencaminado", payload)
    SSE-->>C1: SSE frame (event: reencaminado)
    C1->>C1: FlowRunnerComponent abre modal "Tu encargo cambió" (W5) y regresa a "Flores y Cantidad" con "Tulipanes" bloqueado
```

- **¿Por qué el Cliente 2 nunca se ve afectado?** [`ReroutingService.recalculate_for_resource`](forgeworks_api/src/services/rerouting_service.cr) (líneas 31–55) consulta exclusivamente `InstanceResourceDepQuery.new.resource_id(resource_id)` y solo procesa instancias en estado `en_curso` o `cotizado`.
- **¿Por qué funciona incluso detrás de proxies como Render/Nginx?** [`Api::Flows::Events`](forgeworks_api/src/actions/api/flows/events.cr) envía `Content-Type: text/event-stream`, `Cache-Control: no-cache`, `Connection: keep-alive` y `X-Accel-Buffering: no`, haciendo `response.flush` en cada mensaje y enviando `: keep-alive` cada 25 s. En el cliente, [`FlowEventsService`](forgeworks-web/src/app/core/services/flow-events.service.ts) usa `fetch()` (para enviar el header `Authorization` que `EventSource` nativo no soporta) con reconexión automática por *backoff* exponencial (`1s, 2s, 4s, ..., 30s`).

---

### 4.3 Caducidad automática de lotes (`LotExpirationJob`)

- Al arrancar el servidor en [`src/start_server.cr`](forgeworks_api/src/start_server.cr), se lanza una **fiber en segundo plano** que ejecuta [`LotExpirationJob.run`](forgeworks_api/src/jobs/lot_expiration_job.cr) cada **60 segundos** (y se detiene limpiamente con `SIGINT`).
- El job busca lotes con `status = "active"`, `expires_at <= Time.utc` y `expired_notified_at IS NULL`, los marca como `status = "expired"` + `expired_notified_at = Time.utc` y dispara `ReroutingService.recalculate_for_resource(res_id, "lote_caducado")`.
- También puede ejecutarse manualmente por CLI en cualquier momento:
  ```bash
  cd forgeworks_api
  lucky jobs.expire_lots
  ```

---

## 5. Retroceso de Pasos, Reconciliación de Grafo e Invalidación (Criterio #5)

Cuando un cliente usa la barra superior de progreso (*stepper*) en `/encargos/:id` para editar un paso anterior (`GET /api/flows/:id?step_node_id=<id>` seguido de `POST /api/flows/:id/advance` con `step_node_id`), el motor ejecuta [`ReachabilityService.reconcile`](forgeworks_api/src/services/reachability_service.cr) y maneja dos casos exactos:

1. **Caso A — Pasos inalcanzables (descartados):** Si el cambio en un paso temprano hace que una rama posterior del grafo deje de ser alcanzable, `reconcile` elimina esas respuestas de `context_json` (`cleaned_answers`), re-evalúa el snapshot limpio para que ningún dato huérfano contamine el precio ni el consumo, y guarda un evento append-only `paso_invalidado` (`kind: "discarded"`).
2. **Caso B — Pasos alcanzables pero contradichos (invalidados):** Si un paso posterior sigue estando en el camino, pero una opción previamente elegida por el cliente ahora queda **bloqueada** por una regla recién disparada (o falta una decisión que pasó a ser obligatoria), `reconcile` marca ese paso con `status = "invalidated"`, registra el evento `paso_invalidado` (`kind: "invalidated"`) y **reubica automáticamente al cliente** en el primer paso invalidado para que corrija su selección antes de poder cotizar.

---

## 6. Catálogo Completo de Endpoints REST y SSE

Todos los endpoints bajo `/api/*` (excepto `/api/sign_in`, `/api/sign_up` y `/api/workshops/catalog`) requieren `Authorization: Bearer <JWT>`.

| Dominio | Método y Ruta | Controlador Lucky (`forgeworks_api/src/actions/api/`) | Descripción |
| :--- | :--- | :--- | :--- |
| **Auth** | `POST /api/sign_up`, `POST /api/sign_in`, `GET /api/me` | `sign_ups/create.cr`, `sign_ins/create.cr`, `me/show.cr` | Registro, emisión de JWT y perfil autenticado. |
| **Usuarios** | `GET/POST /api/users`, `GET/PUT/DELETE /api/users/:id` | `users/*.cr` | Gestión de cuentas (solo `Admin`). |
| **Talleres** | `GET /api/my_workshop`, `POST/GET/PUT /api/workshops`, `GET /api/workshops/catalog` | `workshops/*.cr` | Alta de taller con validación Cédula/RUC, perfil y catálogo público. |
| **Inventario** | `GET/POST/PUT/DELETE /api/resources`, `/api/resource_lots`, `/api/resource_substitutes` | `resources/*.cr`, `resource_lots/*.cr`, `resource_substitutes/*.cr` | Recursos, lotes perecederos FEFO y sustitutos; dispara `ReroutingService` al mutar stock. |
| **Productos** | `GET/POST/PUT/DELETE /api/products` | `products/*.cr` | Gestión del catálogo de productos configurables del taller. |
| **Versiones** | `POST /api/product_versions/:id/validate`, `/publish`, `POST /api/products/:id/versions/clone` | `product_versions/*.cr` | Validación previa, publicación de snapshot SHA-256 y clonado a borrador. |
| **Estudio** | `/product_decisions`, `/product_variables`, `/product_resource_consumptions`, `/rules`, `/cost_models`, `/production_stages`, `/graph` | Subcarpetas respectivas en `actions/api/` | Definición completa del proceso como dato (las 7 pestañas del configurador). |
| **Simulador** | `POST /api/product_versions/:id/simulate`, `/sweep`, `CRUD /test_cases` | `simulator/*.cr`, `test_cases/*.cr` | Simulación puntual sin afectar stock, barrido combinatorio y casos de regresión. |
| **Catálogo** | `GET /api/catalog` | `catalog/index.cr` | Lista productos con versión publicada para el portal cliente. |
| **Flujos (Cliente)** | `GET/POST /api/flows`, `GET /api/flows/:id`, `POST /api/flows/:id/advance`, `POST /api/flows/:id/quote/respond` | `flows/*.cr` | Ciclo de vida del encargo cliente: inicio, avance transaccional, cotización y reserva firme. |
| **Eventos / SSE** | `GET /api/flows/:id/events` (`?stream=true` o `Accept: text/event-stream`) | `flows/events.cr` | Historial JSON de eventos append-only o stream SSE en vivo. |
| **Instancias (Taller)** | `GET /api/instances`, `GET /api/instances/:id`, `POST /api/instances/:id/production_events` | `instances/*.cr` | Bandeja operativa del taller, traza «¿Por qué?», reservas y registro de etapas de producción. |

---

## 7. Suite de Pruebas y Despliegue en Producción (Render)

### 7.1 Ejecución de pruebas automatizadas

```bash
# Backend: 77 specs (servicios, concurrencia FOR UPDATE, FEFO, SSE, reencaminamiento y 6 criterios)
cd forgeworks_api
LUCKY_ENV=test lucky db.migrate
crystal spec

# Frontend: 50 pruebas unitarias Vitest + build de producción
cd ../forgeworks-web
npx ng test --watch=false
npx ng build
```

Principales suites de verificación en el backend:
- [`spec/services/resource_reservation_service_spec.cr`](forgeworks_api/spec/services/resource_reservation_service_spec.cr): Verifica asignación FEFO entre múltiples lotes y prueba de carrera real con 2 fibers concurrentes disputando el último stock.
- [`spec/services/rerouting_service_spec.cr`](forgeworks_api/spec/services/rerouting_service_spec.cr): Verifica re-encaminamiento selectivo (Criterio #4), `LotExpirationJob` y entrega de mensajes por `SseBroker`.
- [`spec/requests/api/quote_and_production_spec.cr`](forgeworks_api/spec/requests/api/quote_and_production_spec.cr): Verifica `adjust`, `accept`, `reject` (422 sin motivo / 200 con motivo) y cierre de etapas de producción hasta `completado` + reservas `consumida`.
- [`spec/integration/core_mvc_acceptance_spec.cr`](forgeworks_api/spec/integration/core_mvc_acceptance_spec.cr): Suite maestra de aceptación de los 6 Criterios del Core MVC sobre Carpintería y Arreglos Florales.

### 7.2 Despliegue en Render (`render.yaml`)

El archivo [`render.yaml`](render.yaml) aprovisiona un Blueprint completo sobre la rama `final-develop`:
- **Base de datos PostgreSQL (`forgeworks-db`, plan `free`)**: enlazada automáticamente mediante `DATABASE_URL`.
- **API REST Crystal/Lucky (`forgeworks-api`, Docker, plan `free`)**: ejecuta migraciones automáticas (`db.migrate`), corre el seed idempotente de los 2 rubros de demostración (`db.seed_demo_industries` con `RUN_SEEDS=true`) y resuelve su dominio público desde `RENDER_EXTERNAL_URL`.
- **Frontend Angular 22 (`forgeworks-web`, Static Site)**: usa `NODE_VERSION=24.21.0`, genera `/env-config.js` en tiempo de build a partir de `API_HOST` (inyectado con `fromService`, o sobrescribible con `API_URL` en el dashboard de Render) y aplica reescritura SPA `/* -> /index.html`.

Para verificar SSE en producción, `CORSHandler` y `Api::Flows::Events` incluyen `X-Accel-Buffering: no`, `Vary: Origin`, `Last-Event-ID` y latidos `: keep-alive` cada 25 s.
