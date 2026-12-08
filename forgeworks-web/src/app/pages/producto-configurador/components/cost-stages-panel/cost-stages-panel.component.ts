import { Component, Input, OnChanges, SimpleChanges, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { ProductStudioService, CostModelData, ProductionStageData } from '../../../../core/services/product-studio.service';
import { Resource } from '../../../../core/services/inventory.service';
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';

@Component({
  selector: 'app-cost-stages-panel',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent],
  template: `
    <div class="cs">
      <section class="cs-section">
        <header class="cs-section__head">
          <div class="cs-section__text">
            <span class="cs-section__title">MODELO DE COSTOS</span>
            <p class="cs-section__sub">Todos los montos se guardan en centavos enteros. Los márgenes se aplican sobre el costo total.</p>
          </div>
          @if (isDraft) {
            <button type="button" class="cs-btn cs-btn--primary" (click)="saveCostModel()" [disabled]="savingCost()">
              {{ savingCost() ? 'Guardando...' : 'Guardar costos' }}
            </button>
          }
        </header>

        <div class="cs-group">
          <h4 class="cs-group__title">Costos base</h4>
          <div class="cs-fields">
            <label class="cs-field">
              <span class="cs-field__label">Costo fijo</span>
              <div class="cs-input">
                <span class="cs-input__affix">$</span>
                <input type="number" step="0.5" min="0" [(ngModel)]="fixedDollars" [disabled]="!isDraft" />
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Mano de obra</span>
              <div class="cs-input">
                <span class="cs-input__affix">$</span>
                <input type="number" step="0.5" min="0" [(ngModel)]="laborRateDollars" [disabled]="!isDraft" />
                <span class="cs-input__affix cs-input__affix--end">/ hora</span>
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Costos indirectos</span>
              <div class="cs-input">
                <input type="number" step="0.5" min="0" [(ngModel)]="indirectPct" [disabled]="!isDraft" />
                <span class="cs-input__affix cs-input__affix--end">%</span>
              </div>
            </label>
          </div>
        </div>

        <div class="cs-group">
          <h4 class="cs-group__title">Márgenes y precio al cliente</h4>
          <div class="cs-fields">
            <label class="cs-field">
              <span class="cs-field__label">Margen mínimo (piso)</span>
              <div class="cs-input">
                <input type="number" step="1" min="0" [(ngModel)]="marginMinPct" [disabled]="!isDraft" />
                <span class="cs-input__affix cs-input__affix--end">%</span>
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Margen objetivo</span>
              <div class="cs-input">
                <input type="number" step="1" min="0" [(ngModel)]="marginTargetPct" [disabled]="!isDraft" />
                <span class="cs-input__affix cs-input__affix--end">%</span>
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Prima de oficio</span>
              <div class="cs-input">
                <span class="cs-input__affix">$</span>
                <input type="number" step="1" min="0" [(ngModel)]="craftPremiumDollars" [disabled]="!isDraft" />
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Banda de rango</span>
              <div class="cs-input">
                <span class="cs-input__affix">±</span>
                <input type="number" step="1" min="0" [(ngModel)]="rangeBandPct" [disabled]="!isDraft" />
                <span class="cs-input__affix cs-input__affix--end">%</span>
              </div>
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Redondear a múltiplos de</span>
              <div class="cs-input">
                <span class="cs-input__affix">$</span>
                <input type="number" step="0.5" min="0.01" [(ngModel)]="roundingDollars" [disabled]="!isDraft" />
              </div>
            </label>
            <div class="cs-field">
              <span class="cs-field__label">Desglose visible al cliente</span>
              <app-dropdown
                [options]="visibilityOptions"
                [value]="breakdownVisibility"
                [disabled]="!isDraft"
                (selectionChange)="breakdownVisibility = $any($event)"
              ></app-dropdown>
            </div>
          </div>
        </div>

        @if (statusMessage()) {
          <div class="cs-alert" [class.cs-alert--err]="statusError()">{{ statusMessage() }}</div>
        }
      </section>

      <hr class="cs-divider" />

      <section class="cs-section">
        <header class="cs-section__head">
          <div class="cs-section__text">
            <span class="cs-section__title">ETAPAS DE PRODUCCIÓN Y PLAZOS</span>
            <p class="cs-section__sub">
              Las horas pueden ser una fórmula con <code>d.*</code> o <code>v.*</code>. El plazo se calcula con la capacidad diaria del recurso (capacidad semanal ÷ 5).
            </p>
          </div>
        </header>

        @if (isDraft) {
          <div class="cs-stage-form">
            <label class="cs-field cs-stage-form__name">
              <span class="cs-field__label">Nombre de la etapa</span>
              <input class="cs-plain-input" type="text" [(ngModel)]="newStageName" placeholder="Ej. Corte, ensamble y acabado" />
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Horas de trabajo</span>
              <input class="cs-plain-input cs-plain-input--mono" type="text" [(ngModel)]="newStageHours" placeholder="v.horas_taller" />
            </label>
            <label class="cs-field">
              <span class="cs-field__label">Espera / secado (h)</span>
              <input class="cs-plain-input cs-plain-input--mono" type="text" [(ngModel)]="newStageWait" placeholder="24" />
            </label>
            <div class="cs-field cs-stage-form__cap">
              <span class="cs-field__label">Recurso de capacidad</span>
              <app-dropdown
                [options]="capacityOptions"
                [value]="newStageCapId"
                placeholder="Seleccionar capacidad..."
                (selectionChange)="newStageCapId = $event"
              ></app-dropdown>
            </div>
            <div class="cs-stage-form__actions">
              <button type="button" class="cs-btn cs-btn--rust" (click)="addStage()" [disabled]="!newStageName.trim()">
                + Agregar etapa
              </button>
            </div>
          </div>
        }

        <div class="cs-table">
          <div class="cs-table__row cs-table__row--head">
            <span>#</span>
            <span>Etapa</span>
            <span>Horas de trabajo</span>
            <span>Espera</span>
            <span>Capacidad</span>
            <span></span>
          </div>
          @for (st of stages(); track st.id; let i = $index) {
            <div class="cs-table__row">
              <span class="cs-table__idx">{{ i + 1 }}</span>
              <strong class="cs-table__name">{{ st.name }}</strong>
              <code>{{ st.hours_expr }}</code>
              <code>{{ st.wait_hours_expr }} h</code>
              <span class="cs-table__cap">{{ capacityName(st.capacity_resource_id) }}</span>
              <span class="cs-table__act">
                @if (isDraft) {
                  <button type="button" class="cs-btn-del" (click)="deleteStage(st.id)">Eliminar</button>
                }
              </span>
            </div>
          } @empty {
            <p class="cs-empty">No hay etapas de producción registradas todavía.</p>
          }
        </div>
      </section>
    </div>
  `,
  styles: [`
    :host { display: block; width: 100%; }
    * { box-sizing: border-box; }
    .cs { display: flex; flex-direction: column; width: 100%; }
    .cs-section { display: flex; flex-direction: column; gap: 1rem; min-width: 0; width: 100%; }
    .cs-section__head { display: flex; justify-content: space-between; align-items: center; gap: 1rem; flex-wrap: wrap; }
    .cs-section__text { min-width: 0; flex: 1; }
    .cs-section__title { display: block; font-family: 'Roboto', sans-serif; font-size: 0.8rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #1F4032; }
    .cs-section__sub { margin: 0.2rem 0 0; font-size: 0.78rem; color: #6C7570; line-height: 1.4; }
    .cs-section__sub code { font-size: 0.76rem; color: #A14827; }
    .cs-divider { border: none; border-top: 1px solid #E5EBE7; margin: 1.5rem 0; width: 100%; }

    .cs-group { display: flex; flex-direction: column; gap: 0.55rem; width: 100%; }
    .cs-group__title { margin: 0; font-family: 'Roboto', sans-serif; font-size: 0.7rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #7A8580; }
    .cs-fields { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.85rem 1.1rem; width: 100%; }
    @media (max-width: 900px) { .cs-fields { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
    @media (max-width: 600px) { .cs-fields { grid-template-columns: minmax(0, 1fr); } }
    .cs-field { display: flex; flex-direction: column; gap: 0.28rem; min-width: 0; }
    .cs-field__label { font-size: 0.76rem; color: #3E4742; font-weight: 500; }

    .cs-input { display: flex; align-items: center; height: 36px; border: 1px solid #D9E0DC; border-radius: 6px; background: #fff; overflow: hidden; transition: border-color 0.15s, box-shadow 0.15s; }
    .cs-input:focus-within { border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .cs-input input { flex: 1; min-width: 0; height: 100%; border: none; outline: none; padding: 0 0.6rem; font-size: 0.82rem; background: transparent; color: #231F20; }
    .cs-input input:disabled { color: #8C9690; }
    .cs-input__affix { padding: 0 0 0 0.6rem; font-size: 0.78rem; color: #6C7570; font-weight: 600; white-space: nowrap; }
    .cs-input__affix--end { padding: 0 0.6rem 0 0; font-weight: 500; }

    .cs-plain-input { width: 100%; height: 36px; padding: 0 0.65rem; border: 1px solid #D9E0DC; border-radius: 6px; font-size: 0.82rem; background: #fff; color: #231F20; }
    .cs-plain-input:focus { outline: none; border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .cs-plain-input--mono { font-family: 'Roboto Mono', ui-monospace, monospace !important; font-size: 0.8rem; }

    .cs-btn { border: none; border-radius: 6px; height: 34px; padding: 0 0.95rem; font-weight: 500; cursor: pointer; font-size: 0.78rem; white-space: nowrap; display: inline-flex; align-items: center; justify-content: center; }
    .cs-btn:disabled { opacity: 0.55; cursor: not-allowed; }
    .cs-btn--primary { background: #1F4032; color: #fff; }
    .cs-btn--primary:hover:not(:disabled) { background: #163327; }
    .cs-btn--rust { background: #A14827; color: #fff; height: 36px; }
    .cs-btn--rust:hover:not(:disabled) { background: #88391C; }
    ::ng-deep .cs .fw-dropdown__trigger { min-height: 36px; height: 36px; border: 1px solid #D9E0DC; border-radius: 6px; font-size: 0.82rem; }
    .cs-alert { padding: 0.6rem 0.85rem; background: #EBF2EE; color: #1F4032; border-radius: 8px; font-size: 0.82rem; }
    .cs-alert--err { background: #FDECE8; color: #A14827; }

    .cs-stage-form {
      display: grid;
      grid-template-columns: minmax(0, 2fr) minmax(0, 1.2fr) minmax(0, 1fr) minmax(0, 1.6fr) auto;
      gap: 0.75rem;
      align-items: end;
    }
    .cs-stage-form__actions { display: flex; justify-content: flex-end; }
    @media (max-width: 1100px) {
      .cs-stage-form { grid-template-columns: repeat(2, minmax(0, 1fr)); }
      .cs-stage-form__actions { grid-column: 1 / -1; }
    }
    @media (max-width: 640px) { .cs-stage-form { grid-template-columns: minmax(0, 1fr); } }

    .cs-table { display: flex; flex-direction: column; }
    .cs-table__row {
      display: grid;
      grid-template-columns: 36px minmax(0, 2fr) minmax(0, 1.3fr) minmax(0, 0.8fr) minmax(0, 1.6fr) 90px;
      gap: 0.75rem;
      align-items: center;
      padding: 0.7rem 0.25rem;
      border-bottom: 1px solid #EEF2F0;
      font-size: 0.84rem;
      color: #2D4037;
    }
    .cs-table__row--head { font-size: 0.72rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.04em; color: #8C9690; padding-top: 0.3rem; padding-bottom: 0.45rem; }
    .cs-table__row code { font-size: 0.8rem; color: #A14827; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .cs-table__idx { width: 24px; height: 24px; border-radius: 50%; background: #EBF2EE; color: #1F4032; font-size: 0.75rem; font-weight: 700; display: inline-grid; place-content: center; }
    .cs-table__name { color: #1F4032; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .cs-table__cap { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .cs-table__act { display: flex; justify-content: flex-end; }
    @media (max-width: 760px) {
      .cs-table__row--head { display: none; }
      .cs-table__row { grid-template-columns: 36px minmax(0, 1fr) auto; }
      .cs-table__row code, .cs-table__cap { grid-column: 2 / 3; }
    }
    .cs-btn-del { background: transparent; border: 1px solid #E5B8A8; color: #A14827; border-radius: 6px; padding: 0.3rem 0.6rem; cursor: pointer; font-size: 0.76rem; }
    .cs-btn-del:hover { background: #FBEFE9; }
    .cs-empty { color: #6E7F77; font-size: 0.84rem; text-align: center; padding: 1.25rem 0; margin: 0; }
  `],
})
export class CostStagesPanelComponent implements OnChanges {
  @Input({ required: true }) versionId!: number;
  @Input() isDraft = true;
  @Input() resources: Resource[] = [];

  private studio = inject(ProductStudioService);

  savingCost = signal(false);
  statusMessage = signal('');
  statusError = signal(false);
  stages = signal<ProductionStageData[]>([]);

  fixedDollars = 0;
  laborRateDollars = 15;
  indirectPct = 5;
  marginMinPct = 15;
  marginTargetPct = 30;
  craftPremiumDollars = 0;
  rangeBandPct = 10;
  roundingDollars = 1;
  breakdownVisibility: 'hidden' | 'summary' | 'detailed' = 'summary';

  newStageName = '';
  newStageHours = 'v.horas_taller';
  newStageWait = '0';
  newStageCapId = '';

  visibilityOptions: DropdownOption[] = [
    { value: 'hidden', label: 'Oculto al cliente' },
    { value: 'summary', label: 'Resumen' },
    { value: 'detailed', label: 'Detallado' },
  ];

  capacityOptions: DropdownOption[] = [{ value: '', label: 'Sin recurso asignado (8 h/día)' }];

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['resources']) {
      this.rebuildCapacityOptions();
    }
    if (changes['versionId'] && this.versionId) {
      this.loadAll();
    }
  }

  private weeklyCapacity(res: Resource): number {
    return res.capacity_per_week && res.capacity_per_week > 0 ? res.capacity_per_week : 40;
  }

  private rebuildCapacityOptions(): void {
    this.capacityOptions = [
      { value: '', label: 'Sin recurso asignado (8 h/día)' },
      ...(this.resources || [])
        .filter((r) => r.resource_type === 'capacidad')
        .map((r) => ({
          value: String(r.id),
          label: r.name,
          subtitle: `${this.weeklyCapacity(r)} h/semana`,
        })),
    ];
  }

  capacityName(resourceId: number | null): string {
    if (!resourceId) return 'Por defecto (8 h/día)';
    const res = this.resources.find((r) => r.id === resourceId);
    if (!res) return `Recurso #${resourceId}`;
    return `${res.name} · ${this.weeklyCapacity(res)} h/sem`;
  }

  loadAll(): void {
    this.studio.getCostModel(this.versionId).subscribe(({ cost_model }) => {
      this.fixedDollars = (cost_model.components_json?.fixed_cost_cents || 0) / 100;
      this.laborRateDollars = (cost_model.components_json?.labor_rate_cents_per_hour || 0) / 100;
      this.indirectPct = (cost_model.components_json?.indirect_cost_bp || 0) / 100;
      this.marginMinPct = (cost_model.margin_min_bp ?? 1500) / 100;
      this.marginTargetPct = (cost_model.margin_target_bp ?? 3000) / 100;
      this.craftPremiumDollars = (cost_model.craft_premium_cents || 0) / 100;
      this.rangeBandPct = (cost_model.range_band_bp ?? 1000) / 100;
      this.roundingDollars = (cost_model.rounding_step_cents || 100) / 100;
      this.breakdownVisibility = cost_model.breakdown_visibility || 'summary';
    });

    this.studio.getStages(this.versionId).subscribe(({ production_stages }) => {
      this.stages.set(production_stages);
    });
  }

  saveCostModel(): void {
    this.savingCost.set(true);
    this.statusMessage.set('');
    this.statusError.set(false);
    const payload: Partial<CostModelData> = {
      components_json: {
        fixed_cost_cents: Math.round(this.fixedDollars * 100),
        labor_rate_cents_per_hour: Math.round(this.laborRateDollars * 100),
        indirect_cost_bp: Math.round(this.indirectPct * 100),
      },
      margin_min_bp: Math.round(this.marginMinPct * 100),
      margin_target_bp: Math.round(this.marginTargetPct * 100),
      craft_premium_cents: Math.round(this.craftPremiumDollars * 100),
      range_band_bp: Math.round(this.rangeBandPct * 100),
      rounding_step_cents: Math.max(1, Math.round(this.roundingDollars * 100)),
      breakdown_visibility: this.breakdownVisibility,
    };
    this.studio.saveCostModel(this.versionId, payload).subscribe({
      next: () => {
        this.savingCost.set(false);
        this.statusMessage.set('Modelo de costos guardado correctamente.');
      },
      error: (err) => {
        this.savingCost.set(false);
        this.statusError.set(true);
        this.statusMessage.set(err?.error?.error || 'Error al guardar modelo de costos.');
      },
    });
  }

  addStage(): void {
    if (!this.newStageName.trim()) return;
    this.studio.createStage(this.versionId, {
      name: this.newStageName.trim(),
      hours_expr: this.newStageHours.trim() || '1',
      wait_hours_expr: this.newStageWait.trim() || '0',
      capacity_resource_id: this.newStageCapId ? Number(this.newStageCapId) : null,
    }).subscribe(({ production_stage }) => {
      this.stages.update((list) => [...list, production_stage]);
      this.newStageName = '';
    });
  }

  deleteStage(id: number): void {
    this.studio.deleteStage(id).subscribe(() => {
      this.stages.update((list) => list.filter((s) => s.id !== id));
    });
  }
}
