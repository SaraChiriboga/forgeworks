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
    <div class="tp">
      <!-- PROBADOR -->
      <section class="tp-section">
        <header class="tp-section__head">
          <div class="tp-section__text">
            <span class="tp-section__title">PROBADOR INTERACTIVO</span>
            <p class="tp-section__sub">Simula las respuestas del cliente y altera el stock en caliente. Nada de esto modifica tu inventario real.</p>
          </div>
          <div class="tp-actions">
            <button type="button" class="tp-btn" (click)="runSweep()" [disabled]="sweeping()">
              {{ sweeping() ? 'Barriendo...' : 'Barrido automático' }}
            </button>
            <button type="button" class="tp-btn tp-btn--primary" (click)="runSimulation()" [disabled]="running()">
              {{ running() ? 'Simulando...' : 'Simular' }}
            </button>
          </div>
        </header>

        <div class="tp-group">
          <h4 class="tp-group__title">Respuestas simuladas</h4>
          <div class="tp-fields">
            @for (dec of decisions; track dec.id) {
              <div class="tp-field">
                <span class="tp-field__label">{{ dec.label }} <code>d.{{ dec.key }}</code></span>
                @if (dec.decision_type === 'opciones' && dec.options_json) {
                  <app-dropdown
                    [options]="optionDropdownItems(dec)"
                    [value]="stringVal(simInputs[dec.key])"
                    placeholder="Seleccionar opción..."
                    (selectionChange)="simInputs[dec.key] = $event"
                  ></app-dropdown>
                } @else if (dec.decision_type === 'numero') {
                  <div class="tp-input">
                    <input type="number" step="any" [(ngModel)]="simInputs[dec.key]" />
                    @if (dec.unit) { <span class="tp-input__affix">{{ dec.unit }}</span> }
                  </div>
                } @else {
                  <input class="tp-plain-input" type="text" [(ngModel)]="simInputs[dec.key]" />
                }
              </div>
            } @empty {
              <p class="tp-muted">Este producto aún no tiene decisiones configuradas.</p>
            }
          </div>
        </div>

        @if (resources.length > 0) {
          <div class="tp-group">
            <h4 class="tp-group__title">Stock en caliente <span class="tp-group__hint">(opcional · deja vacío para usar el real)</span></h4>
            <div class="tp-fields">
              @for (res of resources; track res.id) {
                <label class="tp-field">
                  <span class="tp-field__label">{{ res.name }} <code>r.{{ res.internal_name }}</code></span>
                  <div class="tp-input">
                    <input type="number" step="any" placeholder="Real" [(ngModel)]="resourceOverrides[res.internal_name]" />
                    <span class="tp-input__affix">{{ res.unit }}</span>
                  </div>
                </label>
              }
            </div>
          </div>
        }

        @if (simResult(); as sim) {
          <div class="tp-result">
            @if (sim.errors.length > 0) {
              <div class="tp-alert tp-alert--err">
                <strong>Errores detectados durante la simulación</strong>
                @for (err of sim.errors; track $index) {
                  <div>✕ {{ err }}</div>
                }
              </div>
            }

            <div class="tp-kpis">
              <div class="tp-kpi">
                <span class="tp-kpi__label">Piso</span>
                <strong class="tp-kpi__value">{{ formatCents(sim.cost.piso_cents) }}</strong>
              </div>
              <div class="tp-kpi tp-kpi--accent">
                <span class="tp-kpi__label">Objetivo</span>
                <strong class="tp-kpi__value">{{ formatCents(sim.cost.objetivo_cents) }}</strong>
              </div>
              <div class="tp-kpi">
                <span class="tp-kpi__label">Rango de cotización</span>
                <strong class="tp-kpi__value">{{ formatCents(sim.cost.rango_bajo_cents) }} – {{ formatCents(sim.cost.rango_alto_cents) }}</strong>
              </div>
              <div class="tp-kpi">
                <span class="tp-kpi__label">Plazo estimado</span>
                <strong class="tp-kpi__value">{{ sim.lead_time.estimated_days }} {{ sim.lead_time.estimated_days === 1 ? 'día' : 'días' }}</strong>
              </div>
            </div>

            <div class="tp-path">
              <span class="tp-path__label">Ruta recorrida</span>
              <div class="tp-path__steps">
                @for (step of sim.visited_path; track step.node_id; let last = $last) {
                  <span class="tp-step">{{ step.title }}</span>
                  @if (!last) { <span class="tp-path__arrow">→</span> }
                } @empty {
                  <span class="tp-muted">El grafo no tiene nodo de inicio.</span>
                }
              </div>
            </div>

            @if (sim.warnings.length > 0) {
              <div class="tp-alert tp-alert--warn">
                @for (w of sim.warnings; track $index) { <div>⚠ {{ w }}</div> }
              </div>
            }

            <div class="tp-details">
              @if (objectEntries(sim.evaluated_variables).length > 0) {
                <div class="tp-detail">
                  <h5 class="tp-detail__title">Variables evaluadas</h5>
                  @for (kv of objectEntries(sim.evaluated_variables); track kv[0]) {
                    <div class="tp-kv"><code>v.{{ kv[0] }}</code><span>{{ kv[1] }}</span></div>
                  }
                </div>
              }

              @if (objectEntries(sim.evaluated_consumptions).length > 0) {
                <div class="tp-detail">
                  <h5 class="tp-detail__title">Consumo de recursos</h5>
                  @for (kv of objectEntries(sim.evaluated_consumptions); track kv[0]) {
                    <div class="tp-kv"><code>r.{{ kv[0] }}</code><span>{{ kv[1] }}</span></div>
                  }
                </div>
              }

              @if (sim.cost.desglose.length > 0) {
                <div class="tp-detail">
                  <h5 class="tp-detail__title">Desglose de costos</h5>
                  @for (item of sim.cost.desglose; track $index) {
                    <div class="tp-kv"><span>{{ item.label }}</span><strong>{{ formatCents(item.amount_cents) }}</strong></div>
                  }
                  <div class="tp-kv tp-kv--total"><span>Costo total base</span><strong>{{ formatCents(sim.cost.costo_total_cents) }}</strong></div>
                </div>
              }

              <div class="tp-detail">
                <h5 class="tp-detail__title">Plazo por etapa</h5>
                @for (st of sim.lead_time.stages; track st.stage_id) {
                  <div class="tp-kv"><span>{{ st.name }}</span><span>{{ st.work_hours }} h + {{ st.wait_hours }} h espera</span></div>
                } @empty {
                  <div class="tp-muted">Sin etapas configuradas.</div>
                }
                @if (sim.lead_time.rule_extra_days > 0) {
                  <div class="tp-kv"><span>Días extra por reglas</span><span>+{{ sim.lead_time.rule_extra_days }}</span></div>
                }
              </div>

              <div class="tp-detail">
                <h5 class="tp-detail__title">Reglas disparadas ({{ sim.rule_report.triggered_actions.length }})</h5>
                @for (act of sim.rule_report.triggered_actions; track $index) {
                  <div class="tp-kv"><span>{{ act.rule_name }}</span><code>{{ act.action_type }}</code></div>
                } @empty {
                  <div class="tp-muted">Ninguna regla se cumplió con estas respuestas.</div>
                }
              </div>
            </div>
          </div>
        }

        @if (sweepReport(); as sw) {
          <div class="tp-alert" [class.tp-alert--err]="sw.error_cases_count > 0" [class.tp-alert--ok]="sw.error_cases_count === 0">
            <div>
              <strong>Barrido:</strong> {{ sw.total_combinations }} combinaciones ·
              {{ sw.reached_end_count }} llegaron a Fin ·
              {{ sw.covered_node_ids.length }}/{{ sw.total_nodes }} nodos cubiertos ·
              {{ sw.error_cases_count }} con errores
            </div>
            @for (c of sw.cases; track $index) {
              @if (c.errors.length > 0) {
                <div>✕ Caso #{{ $index + 1 }}: {{ c.errors.join(' | ') }}</div>
              }
            }
          </div>
        }
      </section>

      <hr class="tp-divider" />

      <!-- VALIDACIÓN Y PUBLICACIÓN -->
      <section class="tp-section">
        <header class="tp-section__head">
          <div class="tp-section__text">
            <span class="tp-section__title">VALIDACIÓN Y PUBLICACIÓN</span>
            <p class="tp-section__sub">Al publicar se congela una copia inmutable de la versión con huella SHA-256. Los encargos en curso nunca cambian.</p>
          </div>
          <button type="button" class="tp-btn" (click)="runValidation()">Revalidar</button>
        </header>

        @if (validation(); as val) {
          <div class="tp-status" [class.tp-status--ok]="val.valid" [class.tp-status--err]="!val.valid">
            {{ val.valid ? '✓ Listo para publicar · 0 errores bloqueantes' : '✕ ' + val.errors.length + ' error(es) bloqueante(s) impiden publicar' }}
            @if (val.warnings.length > 0) {
              <span class="tp-status__warn">· {{ val.warnings.length }} advertencia(s)</span>
            }
          </div>

          @if (val.errors.length > 0 || val.warnings.length > 0) {
            <ul class="tp-findings">
              @for (err of val.errors; track $index) {
                <li class="tp-finding tp-finding--err">
                  <span class="tp-finding__dot"></span>
                  <span class="tp-finding__msg">{{ err.message }}</span>
                  <button type="button" class="tp-link" (click)="goToTab.emit(err.section)">Ir a corregir</button>
                </li>
              }
              @for (warn of val.warnings; track $index) {
                <li class="tp-finding tp-finding--warn">
                  <span class="tp-finding__dot"></span>
                  <span class="tp-finding__msg">{{ warn.message }}</span>
                  <button type="button" class="tp-link" (click)="goToTab.emit(warn.section)">Revisar</button>
                </li>
              }
            </ul>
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
              {{ publishing() ? 'Publicando...' : 'Publicar versión inmutable' }}
            </button>
          } @else {
            <button type="button" class="tp-btn tp-btn--primary" (click)="cloneToNewDraft()">
              + Crear nuevo borrador v(N+1)
            </button>
          }
        </div>

        @if (publishResult(); as pub) {
          @if (pub.published) {
            <div class="tp-alert tp-alert--ok">
              <strong>¡Versión v{{ pub.version_number }} publicada!</strong>
              <div class="tp-hash">SHA-256: <code>{{ pub.sha_hash }}</code></div>
            </div>
          }
        }
      </section>
    </div>
  `,
  styles: [`
    :host { display: block; width: 100%; }
    * { box-sizing: border-box; }
    .tp { display: flex; flex-direction: column; width: 100%; }
    .tp-section { display: flex; flex-direction: column; gap: 1rem; min-width: 0; width: 100%; }
    .tp-section__head { display: flex; justify-content: space-between; align-items: center; gap: 1rem; flex-wrap: wrap; }
    .tp-section__text { min-width: 0; flex: 1; }
    .tp-section__title { display: block; font-family: 'Roboto', sans-serif; font-size: 0.8rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #1F4032; }
    .tp-section__sub { margin: 0.2rem 0 0; font-size: 0.78rem; color: #6C7570; line-height: 1.4; }
    .tp-divider { border: none; border-top: 1px solid #E5EBE7; margin: 1.5rem 0; width: 100%; }
    .tp-actions { display: flex; gap: 0.5rem; flex-wrap: wrap; }

    .tp-btn { border: 1px solid #D9E0DC; background: #fff; color: #1F4032; border-radius: 6px; height: 34px; padding: 0 0.9rem; font-weight: 500; font-size: 0.78rem; cursor: pointer; white-space: nowrap; display: inline-flex; align-items: center; justify-content: center; }
    .tp-btn:hover:not(:disabled) { border-color: #1F4032; }
    .tp-btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .tp-btn--primary { background: #1F4032; color: #fff; border-color: #1F4032; }
    .tp-btn--primary:hover:not(:disabled) { background: #163327; }
    .tp-btn--rust { background: #A14827; color: #fff; border-color: #A14827; height: 36px; padding: 0 1.25rem; }
    .tp-btn--rust:hover:not(:disabled) { background: #88391C; border-color: #88391C; }

    .tp-group { display: flex; flex-direction: column; gap: 0.55rem; width: 100%; }
    .tp-group__title { margin: 0; font-family: 'Roboto', sans-serif; font-size: 0.7rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #7A8580; }
    .tp-group__hint { text-transform: none; letter-spacing: 0; font-weight: 400; color: #8C9690; }
    .tp-fields { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.85rem 1.1rem; width: 100%; }
    @media (max-width: 900px) { .tp-fields { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
    @media (max-width: 600px) { .tp-fields { grid-template-columns: minmax(0, 1fr); } }
    .tp-field { display: flex; flex-direction: column; gap: 0.28rem; min-width: 0; }
    .tp-field__label { font-size: 0.76rem; color: #3E4742; font-weight: 500; }
    .tp-field__label code { font-size: 0.72rem; color: #8C9690; font-weight: 400; margin-left: 0.2rem; }
    .tp-input { display: flex; align-items: center; height: 36px; border: 1px solid #D9E0DC; border-radius: 6px; background: #fff; overflow: hidden; }
    .tp-input:focus-within { border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .tp-input input { flex: 1; min-width: 0; height: 100%; border: none; outline: none; padding: 0 0.6rem; font-size: 0.82rem; background: transparent; color: #231F20; }
    .tp-input__affix { padding: 0 0.6rem 0 0; font-size: 0.78rem; color: #6C7570; white-space: nowrap; }
    .tp-plain-input { width: 100%; height: 36px; padding: 0 0.65rem; border: 1px solid #D9E0DC; border-radius: 6px; font-size: 0.82rem; color: #231F20; }
    .tp-plain-input:focus { outline: none; border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .tp-muted { color: #8C9690; font-size: 0.78rem; margin: 0; }
    ::ng-deep .tp .fw-dropdown__trigger { min-height: 36px; height: 36px; border: 1px solid #D9E0DC; border-radius: 6px; font-size: 0.82rem; }

    .tp-result { display: flex; flex-direction: column; gap: 1rem; padding-top: 0.25rem; width: 100%; }
    .tp-kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.75rem; width: 100%; }
    @media (max-width: 900px) { .tp-kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
    .tp-kpi { background: #F6F8F7; border-radius: 10px; padding: 0.75rem 0.9rem; display: flex; flex-direction: column; gap: 0.25rem; min-width: 0; }
    .tp-kpi--accent { background: #EBF2EE; box-shadow: inset 3px 0 0 #1F4032; }
    .tp-kpi__label { font-size: 0.74rem; color: #607269; }
    .tp-kpi__value { font-size: 1.05rem; color: #1F4032; word-break: break-word; }

    .tp-path { display: flex; flex-direction: column; gap: 0.4rem; }
    .tp-path__label { font-size: 0.74rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #607269; }
    .tp-path__steps { display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; }
    .tp-path__arrow { color: #8C9690; }
    .tp-step { background: #EBF2EE; color: #1F4032; padding: 0.25rem 0.6rem; border-radius: 6px; font-weight: 600; font-size: 0.8rem; }

    .tp-details { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 1.25rem 1.5rem; padding-top: 0.5rem; border-top: 1px dashed #DCE3DF; }
    .tp-detail { display: flex; flex-direction: column; gap: 0.35rem; min-width: 0; padding-top: 0.5rem; }
    .tp-detail__title { margin: 0 0 0.2rem; font-size: 0.74rem; font-weight: 700; color: #1F4032; text-transform: uppercase; letter-spacing: 0.04em; }
    .tp-kv { display: flex; justify-content: space-between; align-items: center; gap: 0.75rem; font-size: 0.8rem; color: #36473F; padding: 0.15rem 0; }
    .tp-kv code { font-size: 0.76rem; color: #A14827; }
    .tp-kv--total { border-top: 1px solid #DCE3DF; padding-top: 0.4rem; margin-top: 0.2rem; color: #1F4032; font-weight: 600; }

    .tp-alert { padding: 0.7rem 0.9rem; border-radius: 8px; font-size: 0.82rem; display: flex; flex-direction: column; gap: 0.25rem; background: #F4F7F5; color: #1F4032; }
    .tp-alert--err { background: #FDECE8; color: #A14827; }
    .tp-alert--warn { background: #FFF5E6; color: #8A5300; }
    .tp-alert--ok { background: #EBF2EE; color: #1F4032; }
    .tp-hash { word-break: break-all; }

    .tp-status { padding: 0.7rem 0.9rem; border-radius: 8px; font-weight: 600; font-size: 0.86rem; }
    .tp-status--ok { background: #EBF2EE; color: #1F4032; }
    .tp-status--err { background: #FDECE8; color: #A14827; }
    .tp-status__warn { font-weight: 500; color: #8A5300; margin-left: 0.25rem; }
    .tp-findings { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; }
    .tp-finding { display: flex; align-items: center; gap: 0.7rem; padding: 0.65rem 0.25rem; border-bottom: 1px solid #EEF2F0; font-size: 0.82rem; }
    .tp-finding__dot { width: 8px; height: 8px; border-radius: 50%; flex-shrink: 0; }
    .tp-finding--err .tp-finding__dot { background: #A14827; }
    .tp-finding--warn .tp-finding__dot { background: #D99A2B; }
    .tp-finding--err .tp-finding__msg { color: #7A3219; }
    .tp-finding--warn .tp-finding__msg { color: #6B4A10; }
    .tp-finding__msg { flex: 1; min-width: 0; word-break: break-word; }
    .tp-link { border: none; background: transparent; color: #1F4032; font-weight: 600; text-decoration: underline; cursor: pointer; font-size: 0.78rem; white-space: nowrap; flex-shrink: 0; }
    .tp-pub-footer { display: flex; justify-content: flex-start; }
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
    return (dec.options_json || []).map((opt) => ({ value: opt.clave, label: opt.etiqueta }));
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
      if (v !== null && v !== undefined && String(v) !== '' && !Number.isNaN(Number(v))) {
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
