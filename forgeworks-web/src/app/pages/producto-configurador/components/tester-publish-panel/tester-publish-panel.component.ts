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
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';

@Component({
  selector: 'app-tester-publish-panel',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent],
  template: `
    <div class="tp-grid">
      <!-- COLUMNA IZQUIERDA: PROBADOR (W15) -->
      <section class="tp-card">
        <div class="tp-head">
          <div class="tp-head-text">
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
            <div class="tp-field">
              <label>{{ dec.label }} (<code>d.{{ dec.key }}</code>)</label>
              @if (dec.decision_type === 'opciones' && dec.options_json) {
                <app-dropdown
                  [options]="optionDropdownItems(dec)"
                  [value]="stringVal(simInputs[dec.key])"
                  placeholder="Seleccionar opción..."
                  (selectionChange)="simInputs[dec.key] = $event"
                ></app-dropdown>
              } @else if (dec.decision_type === 'numero') {
                <input type="number" step="any" [(ngModel)]="simInputs[dec.key]" />
              } @else {
                <input type="text" [(ngModel)]="simInputs[dec.key]" />
              }
            </div>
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
            @if (sim.errors.length > 0) {
              <div class="tp-err-box">
                <strong>Errores detectados durante la simulación:</strong>
                @for (err of sim.errors; track $index) {
                  <div>✕ {{ err }}</div>
                }
              </div>
            }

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

            <!-- Desglose técnico: variables, consumos, costos y reglas -->
            <div class="tp-details-grid">
              @if (objectEntries(sim.evaluated_variables).length > 0) {
                <div class="tp-detail-box">
                  <h5>Variables evaluadas</h5>
                  @for (kv of objectEntries(sim.evaluated_variables); track kv[0]) {
                    <div class="tp-kv"><code>v.{{ kv[0] }}</code><span>{{ kv[1] }}</span></div>
                  }
                </div>
              }

              @if (objectEntries(sim.evaluated_consumptions).length > 0) {
                <div class="tp-detail-box">
                  <h5>Consumos de recursos</h5>
                  @for (kv of objectEntries(sim.evaluated_consumptions); track kv[0]) {
                    <div class="tp-kv"><code>r.{{ kv[0] }}</code><span>{{ kv[1] }}</span></div>
                  }
                </div>
              }

              @if (sim.cost.desglose.length > 0) {
                <div class="tp-detail-box">
                  <h5>Desglose de costos</h5>
                  @for (item of sim.cost.desglose; track $index) {
                    <div class="tp-kv"><span>{{ item.label }}</span><strong>{{ formatCents(item.amount_cents) }}</strong></div>
                  }
                  <div class="tp-kv tp-kv--total"><span>Costo total base</span><strong>{{ formatCents(sim.cost.costo_total_cents) }}</strong></div>
                </div>
              }

              @if (sim.rule_report.triggered_actions.length > 0) {
                <div class="tp-detail-box">
                  <h5>Reglas disparadas ({{ sim.rule_report.triggered_actions.length }})</h5>
                  @for (act of sim.rule_report.triggered_actions; track $index) {
                    <div class="tp-kv"><span>{{ act.rule_name }}</span><code>{{ act.action_type }}</code></div>
                  }
                </div>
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
            <div>
              <strong>Barrido:</strong> {{ sw.total_combinations }} combinaciones ·
              {{ sw.reached_end_count }} llegaron a Fin ·
              {{ sw.covered_node_ids.length }}/{{ sw.total_nodes }} nodos cubiertos ·
              {{ sw.error_cases_count }} con errores
            </div>
            @if (sw.error_cases_count > 0) {
              <div class="tp-sweep-errs">
                @for (c of sw.cases; track $index) {
                  @if (c.errors.length > 0) {
                    <div>✕ Caso #{{ $index + 1 }}: {{ c.errors.join(' | ') }}</div>
                  }
                }
              </div>
            }
          </div>
        }
      </section>

      <!-- COLUMNA DERECHA: VALIDACIÓN Y PUBLICACIÓN INMUTABLE (W16) -->
      <section class="tp-card">
        <div class="tp-head">
          <div class="tp-head-text">
            <h3 class="tp-title">Validación y Publicación (W16)</h3>
            <p class="tp-sub">Congela un snapshot JSONB inmutable con huella SHA-256.</p>
          </div>
          <button type="button" class="tp-btn" (click)="runValidation()">Revalidar</button>
        </div>

        @if (validation(); as val) {
          <div class="tp-status" [class.tp-status--ok]="val.valid" [class.tp-status--err]="!val.valid">
            {{ val.valid ? '✓ Listo para publicar (0 errores bloqueantes)' : '✕ ' + val.errors.length + ' error(es) bloqueante(s) impiden publicar' }}
          </div>

          @for (err of val.errors; track $index) {
            <div class="tp-item tp-item--err">
              <span class="tp-item__msg">{{ err.message }}</span>
              <button type="button" class="tp-link" (click)="goToTab.emit(err.section)">Ir a corregir</button>
            </div>
          }

          @for (warn of val.warnings; track $index) {
            <div class="tp-item tp-item--warn">
              <span class="tp-item__msg">⚠ {{ warn.message }}</span>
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
            <button type="button" class="tp-btn tp-btn--primary tp-btn--full" (click)="cloneToNewDraft()">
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
    :host { display: block; width: 100%; box-sizing: border-box; }
    * { box-sizing: border-box; }
    .tp-grid { display: grid; grid-template-columns: minmax(0, 1.35fr) minmax(0, 1fr); gap: 1.25rem; width: 100%; align-items: start; }
    @media (max-width: 1120px) { .tp-grid { grid-template-columns: minmax(0, 1fr); } }
    .tp-card { background: #fff; border: 1px solid #DCE3DF; border-radius: 12px; padding: 1.25rem; display: flex; flex-direction: column; gap: 1rem; min-width: 0; overflow: visible; }
    .tp-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.75rem; flex-wrap: wrap; }
    .tp-head-text { min-width: 0; flex: 1; }
    .tp-title { margin: 0; font-size: 1.05rem; color: #1F4032; }
    .tp-sub { margin: 0.2rem 0 0; font-size: 0.82rem; color: #5B6E65; }
    .tp-actions { display: flex; gap: 0.5rem; flex-wrap: wrap; }
    .tp-btn { border: 1px solid #DCE3DF; background: #fff; color: #1F4032; border-radius: 8px; padding: 0.5rem 0.85rem; font-weight: 600; font-size: 0.82rem; cursor: pointer; white-space: nowrap; }
    .tp-btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .tp-btn--primary { background: #1F4032; color: #fff; border-color: #1F4032; }
    .tp-btn--rust { background: #A14827; color: #fff; border-color: #A14827; width: 100%; padding: 0.7rem; white-space: normal; text-align: center; }
    .tp-btn--full { width: 100%; padding: 0.7rem; }
    .tp-inputs { display: flex; flex-direction: column; gap: 0.65rem; min-width: 0; }
    .tp-inputs h4 { margin: 0.3rem 0 0; font-size: 0.85rem; color: #1F4032; }
    .tp-field { display: flex; flex-direction: column; gap: 0.25rem; font-size: 0.8rem; color: #2D4037; min-width: 0; }
    .tp-field input { width: 100%; min-width: 0; height: 38px; padding: 0.45rem 0.65rem; border: 1.5px solid #DCE3DF; border-radius: 8px; font-size: 0.85rem; }
    .tp-field input:focus { outline: none; border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .tp-res-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 0.65rem; }
    .tp-result { display: flex; flex-direction: column; gap: 0.75rem; min-width: 0; }
    .tp-err-box { padding: 0.7rem 0.85rem; background: #FDECE8; border: 1px solid #E8B5A5; border-radius: 8px; color: #A14827; font-size: 0.8rem; display: flex; flex-direction: column; gap: 0.25rem; }
    .tp-kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(120px, 1fr)); gap: 0.55rem; }
    .tp-kpi { background: #FAFBF9; border: 1px solid #DCE3DF; border-radius: 8px; padding: 0.65rem; display: flex; flex-direction: column; gap: 0.2rem; font-size: 0.75rem; min-width: 0; }
    .tp-kpi--accent { background: #EAF4EE; border-color: #1F4032; }
    .tp-kpi strong { font-size: 0.94rem; color: #1F4032; word-break: break-word; }
    .tp-path { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; font-size: 0.8rem; }
    .tp-step { background: #EAF4EE; color: #1F4032; padding: 0.2rem 0.55rem; border-radius: 6px; font-weight: 600; }
    .tp-details-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 0.65rem; }
    .tp-detail-box { background: #FAFBF9; border: 1px solid #E5EBE7; border-radius: 8px; padding: 0.7rem; display: flex; flex-direction: column; gap: 0.3rem; min-width: 0; }
    .tp-detail-box h5 { margin: 0 0 0.2rem; font-size: 0.78rem; color: #1F4032; text-transform: uppercase; letter-spacing: 0.03em; }
    .tp-kv { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; font-size: 0.78rem; color: #36473F; }
    .tp-kv--total { border-top: 1px solid #DCE3DF; padding-top: 0.3rem; margin-top: 0.2rem; color: #1F4032; }
    .tp-warn-box { padding: 0.6rem; background: #FFF5E6; border-radius: 8px; font-size: 0.8rem; color: #8A5300; }
    .tp-sweep { padding: 0.7rem; background: #F4F7F5; border-radius: 8px; font-size: 0.82rem; color: #1F4032; display: flex; flex-direction: column; gap: 0.35rem; }
    .tp-sweep-errs { color: #A14827; font-size: 0.78rem; display: flex; flex-direction: column; gap: 0.2rem; }
    .tp-status { padding: 0.65rem 0.85rem; border-radius: 8px; font-weight: 600; font-size: 0.84rem; }
    .tp-status--ok { background: #EAF4EE; color: #1F4032; }
    .tp-status--err { background: #FDECE8; color: #A14827; }
    .tp-item { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.6rem; padding: 0.55rem 0.7rem; border-radius: 8px; font-size: 0.8rem; }
    .tp-item__msg { min-width: 0; flex: 1; word-break: break-word; }
    .tp-item--err { background: #FFF6F4; border: 1px solid #E8B5A5; color: #A14827; }
    .tp-item--warn { background: #FFF9EE; border: 1px solid #F3D19E; color: #8A5300; }
    .tp-link { border: none; background: transparent; color: #1F4032; font-weight: 600; text-decoration: underline; cursor: pointer; font-size: 0.78rem; white-space: nowrap; flex-shrink: 0; }
    .tp-pub-footer { margin-top: 0.25rem; }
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

  optionDropdownItems(dec: ProductDecision): DropdownOption[] {
    return (dec.options_json || []).map((opt) => ({
      value: opt.clave,
      label: opt.etiqueta,
    }));
  }

  stringVal(val: unknown): string {
    return val === null || val === undefined ? '' : String(val);
  }

  objectEntries(obj: Record<string, number>): Array<[string, number]> {
    return Object.entries(obj || {});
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
