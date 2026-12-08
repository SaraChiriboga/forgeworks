import { Component, EventEmitter, Input, OnChanges, Output, SimpleChanges, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import {
  ProductStudioService,
  SimulationResult,
  SweepReport,
  ValidationReport,
  PublishResult,
} from '../../../../core/services/product-studio.service';
import { ProductDecision } from '../../../../core/services/product.service';
import { Resource } from '../../../../core/services/inventory.service';

@Component({
  selector: 'app-tester-publish-panel',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="tp-grid">
      <!-- COLUMNA IZQUIERDA: PROBADOR (W15) -->
      <section class="tp-card">
        <div class="tp-head">
          <div>
            <h3 class="tp-title">Probador Interactivo (W15)</h3>
            <p class="tp-sub">Simula decisiones y altera recursos en caliente sin afectar el inventario real.</p>
          </div>
          <div class="tp-actions">
            <button type="button" class="tp-btn tp-btn--primary" (click)="runSimulation()" [disabled]="running()">
              {{ running() ? 'Simulando...' : 'Simular' }}
            </button>
            <button type="button" class="tp-btn" (click)="runSweep()" [disabled]="sweeping()">
              {{ sweeping() ? 'Barriendo...' : 'Barrido automático' }}
            </button>
          </div>
        </div>

        <div class="tp-inputs">
          <h4>Respuestas simuladas</h4>
          @for (dec of decisions; track dec.id) {
            <label class="tp-field">
              <span>{{ dec.label }} (<code>d.{{ dec.key }}</code>)</span>
              @if (dec.decision_type === 'opciones' && dec.options_json) {
                <select [(ngModel)]="simInputs[dec.key]">
                  @for (opt of dec.options_json; track opt.clave) {
                    <option [value]="opt.clave">{{ opt.etiqueta }}</option>
                  }
                </select>
              } @else if (dec.decision_type === 'numero') {
                <input type="number" step="any" [(ngModel)]="simInputs[dec.key]" />
              } @else {
                <input type="text" [(ngModel)]="simInputs[dec.key]" />
              }
            </label>
          }

          @if (resources.length > 0) {
            <h4>Overrides de recursos en caliente (opcional)</h4>
            <div class="tp-res-grid">
              @for (res of resources; track res.id) {
                <label class="tp-field">
                  <span>{{ res.name }} (<code>r.{{ res.internal_name }}</code>)</span>
                  <input
                    type="number"
                    step="any"
                    placeholder="Real"
                    [(ngModel)]="resourceOverrides[res.internal_name]"
                  />
                </label>
              }
            </div>
          }
        </div>

        @if (simResult(); as sim) {
          <div class="tp-result">
            <div class="tp-kpis">
              <div class="tp-kpi">
                <span>Piso</span>
                <strong>{{ formatCents(sim.cost.piso_cents) }}</strong>
              </div>
              <div class="tp-kpi tp-kpi--accent">
                <span>Objetivo</span>
                <strong>{{ formatCents(sim.cost.objetivo_cents) }}</strong>
              </div>
              <div class="tp-kpi">
                <span>Rango</span>
                <strong>{{ formatCents(sim.cost.rango_bajo_cents) }} – {{ formatCents(sim.cost.rango_alto_cents) }}</strong>
              </div>
              <div class="tp-kpi">
                <span>Plazo estimado</span>
                <strong>{{ sim.lead_time.estimated_days }} días</strong>
              </div>
            </div>

            <div class="tp-path">
              <strong>Ruta recorrida:</strong>
              @for (step of sim.visited_path; track step.node_id; let last = $last) {
                <span class="tp-step">{{ step.title }}</span>
                @if (!last) { <span>→</span> }
              }
            </div>

            @if (sim.warnings.length > 0) {
              <div class="tp-warn-box">
                @for (w of sim.warnings; track $index) { <div>⚠ {{ w }}</div> }
              </div>
            }
          </div>
        }

        @if (sweepReport(); as sw) {
          <div class="tp-sweep">
            <strong>Barrido:</strong> {{ sw.total_combinations }} combinaciones ·
            {{ sw.reached_end_count }} llegaron a Fin ·
            {{ sw.covered_node_ids.length }}/{{ sw.total_nodes }} nodos cubiertos ·
            {{ sw.error_cases_count }} con errores
          </div>
        }
      </section>

      <!-- COLUMNA DERECHA: VALIDACIÓN Y PUBLICACIÓN INMUTABLE (W16) -->
      <section class="tp-card">
        <div class="tp-head">
          <div>
            <h3 class="tp-title">Validación y Publicación (W16)</h3>
            <p class="tp-sub">Congela un snapshot JSONB inmutable con huella SHA-256.</p>
          </div>
          <button type="button" class="tp-btn" (click)="runValidation()">Revalidar</button>
        </div>

        @if (validation(); as val) {
          <div class="tp-status" [class.tp-status--ok]="val.valid" [class.tp-status--err]="!val.valid">
            {{ val.valid ? '✓ Listo para publicar (0 errores bloqueantes)' : '✕ ' + val.errors.length + ' errores bloqueantes impiden publicar' }}
          </div>

          @for (err of val.errors; track $index) {
            <div class="tp-item tp-item--err">
              <span>{{ err.message }}</span>
              <button type="button" class="tp-link" (click)="goToTab.emit(err.section)">Ir a corregir</button>
            </div>
          }

          @for (warn of val.warnings; track $index) {
            <div class="tp-item tp-item--warn">
              <span>⚠ {{ warn.message }}</span>
              <button type="button" class="tp-link" (click)="goToTab.emit(warn.section)">Revisar</button>
            </div>
          }
        }

        <div class="tp-pub-footer">
          @if (isDraft) {
            <button
              type="button"
              class="tp-btn tp-btn--rust"
              (click)="publish()"
              [disabled]="publishing() || !validation()?.valid"
            >
              {{ publishing() ? 'Publicando...' : 'Publicar versión inmutable (SHA-256)' }}
            </button>
          } @else {
            <button type="button" class="tp-btn tp-btn--primary" (click)="cloneToNewDraft()">
              + Crear nuevo borrador v(N+1)
            </button>
          }
        </div>

        @if (publishResult(); as pub) {
          @if (pub.published) {
            <div class="tp-pub-ok">
              <strong>¡Versión v{{ pub.version_number }} publicada!</strong>
              <div>SHA-256: <code>{{ pub.sha_hash }}</code></div>
            </div>
          }
        }
      </section>
    </div>
  `,
  styles: [`
    .tp-grid { display: grid; grid-template-columns: 1.3fr 1fr; gap: 1.25rem; }
    @media (max-width: 1024px) { .tp-grid { grid-template-columns: 1fr; } }
    .tp-card { background: #fff; border: 1px solid #DCE3DF; border-radius: 12px; padding: 1.25rem; display: flex; flex-direction: column; gap: 1rem; }
    .tp-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.75rem; }
    .tp-title { margin: 0; font-size: 1.05rem; color: #1F4032; }
    .tp-sub { margin: 0.2rem 0 0; font-size: 0.82rem; color: #5B6E65; }
    .tp-actions { display: flex; gap: 0.5rem; }
    .tp-btn { border: 1px solid #DCE3DF; background: #fff; color: #1F4032; border-radius: 8px; padding: 0.5rem 0.85rem; font-weight: 600; font-size: 0.82rem; cursor: pointer; }
    .tp-btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .tp-btn--primary { background: #1F4032; color: #fff; border-color: #1F4032; }
    .tp-btn--rust { background: #A14827; color: #fff; border-color: #A14827; width: 100%; padding: 0.7rem; }
    .tp-inputs { display: flex; flex-direction: column; gap: 0.6rem; }
    .tp-inputs h4 { margin: 0.3rem 0 0; font-size: 0.85rem; color: #1F4032; }
    .tp-field { display: flex; flex-direction: column; gap: 0.2rem; font-size: 0.8rem; }
    .tp-field input, .tp-field select { padding: 0.45rem 0.6rem; border: 1px solid #DCE3DF; border-radius: 8px; font-size: 0.84rem; }
    .tp-res-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 0.6rem; }
    .tp-kpis { display: grid; grid-template-columns: repeat(4, 1fr); gap: 0.5rem; }
    .tp-kpi { background: #FAFBF9; border: 1px solid #DCE3DF; border-radius: 8px; padding: 0.6rem; display: flex; flex-direction: column; gap: 0.2rem; font-size: 0.75rem; }
    .tp-kpi--accent { background: #EAF4EE; border-color: #1F4032; }
    .tp-kpi strong { font-size: 0.95rem; color: #1F4032; }
    .tp-path { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; font-size: 0.8rem; margin-top: 0.75rem; }
    .tp-step { background: #EAF4EE; color: #1F4032; padding: 0.2rem 0.55rem; border-radius: 6px; font-weight: 600; }
    .tp-warn-box { margin-top: 0.5rem; padding: 0.6rem; background: #FFF5E6; border-radius: 8px; font-size: 0.8rem; color: #8A5300; }
    .tp-sweep { padding: 0.65rem; background: #F4F7F5; border-radius: 8px; font-size: 0.82rem; color: #1F4032; }
    .tp-status { padding: 0.65rem 0.85rem; border-radius: 8px; font-weight: 600; font-size: 0.85rem; }
    .tp-status--ok { background: #EAF4EE; color: #1F4032; }
    .tp-status--err { background: #FDECE8; color: #A14827; }
    .tp-item { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; padding: 0.55rem 0.7rem; border-radius: 8px; font-size: 0.8rem; }
    .tp-item--err { background: #FFF6F4; border: 1px solid #E8B5A5; color: #A14827; }
    .tp-item--warn { background: #FFF9EE; border: 1px solid #F3D19E; color: #8A5300; }
    .tp-link { border: none; background: transparent; color: #1F4032; font-weight: 600; text-decoration: underline; cursor: pointer; font-size: 0.78rem; white-space: nowrap; }
    .tp-pub-ok { padding: 0.75rem; background: #EAF4EE; border: 1px solid #1F4032; border-radius: 8px; font-size: 0.8rem; word-break: break-all; }
  `],
})
export class TesterPublishPanelComponent implements OnChanges {
  @Input({ required: true }) versionId!: number;
  @Input({ required: true }) productId!: number;
  @Input() isDraft = true;
  @Input() decisions: ProductDecision[] = [];
  @Input() resources: Resource[] = [];

  @Output() goToTab = new EventEmitter<string>();
  @Output() versionChanged = new EventEmitter<void>();

  private studio = inject(ProductStudioService);

  simInputs: Record<string, unknown> = {};
  resourceOverrides: Record<string, number | null> = {};

  running = signal(false);
  sweeping = signal(false);
  publishing = signal(false);
  simResult = signal<SimulationResult | null>(null);
  sweepReport = signal<SweepReport | null>(null);
  validation = signal<ValidationReport | null>(null);
  publishResult = signal<PublishResult | null>(null);

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['decisions']) {
      for (const d of this.decisions) {
        if (this.simInputs[d.key] === undefined) {
          if (d.decision_type === 'opciones' && d.options_json?.length) {
            this.simInputs[d.key] = d.options_json[0].clave;
          } else if (d.decision_type === 'numero') {
            this.simInputs[d.key] = d.validation_rules?.min ?? 1;
          } else {
            this.simInputs[d.key] = '';
          }
        }
      }
    }
    if (changes['versionId'] && this.versionId) {
      this.runValidation();
    }
  }

  private cleanOverrides(): Record<string, number> {
    const out: Record<string, number> = {};
    for (const [k, v] of Object.entries(this.resourceOverrides)) {
      if (v !== null && v !== undefined && !Number.isNaN(Number(v)) && String(v) !== '') {
        out[k] = Number(v);
      }
    }
    return out;
  }

  runSimulation(): void {
    this.running.set(true);
    this.studio.simulate(this.versionId, this.simInputs, this.cleanOverrides()).subscribe({
      next: (res) => {
        this.simResult.set(res);
        this.running.set(false);
      },
      error: () => this.running.set(false),
    });
  }

  runSweep(): void {
    this.sweeping.set(true);
    this.studio.sweep(this.versionId, this.simInputs, this.cleanOverrides()).subscribe({
      next: (rep) => {
        this.sweepReport.set(rep);
        this.sweeping.set(false);
      },
      error: () => this.sweeping.set(false),
    });
  }

  runValidation(): void {
    this.studio.validateVersion(this.versionId).subscribe((rep) => this.validation.set(rep));
  }

  publish(): void {
    this.publishing.set(true);
    this.studio.publishVersion(this.versionId).subscribe({
      next: (res) => {
        this.publishResult.set(res);
        this.publishing.set(false);
        if (res.published) {
          this.versionChanged.emit();
        }
      },
      error: (err) => {
        if (err?.error?.validation) {
          this.validation.set(err.error.validation);
        }
        this.publishing.set(false);
      },
    });
  }

  cloneToNewDraft(): void {
    this.studio.cloneVersion(this.productId, this.versionId).subscribe(() => {
      this.versionChanged.emit();
    });
  }

  formatCents(cents: number): string {
    return `$${(cents / 100).toFixed(2)}`;
  }
}
