import { Component, Input, OnChanges, SimpleChanges, inject, signal, computed } from '@angular/core';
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
    <div class="cs-grid">
      <section class="cs-card">
        <div class="cs-card__head">
          <div>
            <h3 class="cs-card__title">Modelo de Costos (Centavos Int64)</h3>
            <p class="cs-card__sub">Define márgenes en puntos base (100 bp = 1%), prima artesanal y redondeo.</p>
          </div>
          @if (isDraft) {
            <button type="button" class="cs-btn cs-btn--primary" (click)="saveCostModel()" [disabled]="savingCost()">
              {{ savingCost() ? 'Guardando...' : 'Guardar costos' }}
            </button>
          }
        </div>

        <div class="cs-form-grid">
          <label class="cs-field">
            <span>Costo fijo ($)</span>
            <input type="number" step="0.5" [(ngModel)]="fixedDollars" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Mano de obra ($/hora)</span>
            <input type="number" step="0.5" [(ngModel)]="laborRateDollars" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Indirectos (%)</span>
            <input type="number" step="0.5" [(ngModel)]="indirectPct" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Margen mínimo (%)</span>
            <input type="number" step="1" [(ngModel)]="marginMinPct" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Margen objetivo (%)</span>
            <input type="number" step="1" [(ngModel)]="marginTargetPct" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Prima de oficio ($)</span>
            <input type="number" step="1" [(ngModel)]="craftPremiumDollars" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Banda de rango (±%)</span>
            <input type="number" step="1" [(ngModel)]="rangeBandPct" [disabled]="!isDraft" />
          </label>
          <label class="cs-field">
            <span>Redondeo ($)</span>
            <input type="number" step="0.5" [(ngModel)]="roundingDollars" [disabled]="!isDraft" />
          </label>
          <div class="cs-field">
            <span>Visibilidad del desglose</span>
            <app-dropdown
              [options]="visibilityOptions"
              [value]="breakdownVisibility"
              (selectionChange)="breakdownVisibility = $any($event)"
            ></app-dropdown>
          </div>
        </div>

        @if (statusMessage()) {
          <div class="cs-alert">{{ statusMessage() }}</div>
        }
      </section>

      <section class="cs-card">
        <div class="cs-card__head">
          <div>
            <h3 class="cs-card__title">Etapas de Producción y Plazos</h3>
            <p class="cs-card__sub">Usa fórmulas con d.* o v.* (ej. v.horas_taller) y vincula un recurso de capacidad.</p>
          </div>
        </div>

        @if (isDraft) {
          <div class="cs-stage-form">
            <input type="text" [(ngModel)]="newStageName" placeholder="Nombre etapa (ej. Corte y ensamble)" />
            <input type="text" [(ngModel)]="newStageHours" placeholder="Horas (ej. v.horas_taller)" />
            <input type="text" [(ngModel)]="newStageWait" placeholder="Espera h (ej. 24)" />
            <app-dropdown
              [options]="capacityOptions()"
              [value]="newStageCapId"
              (selectionChange)="newStageCapId = $event"
              placeholder="Capacidad..."
            ></app-dropdown>
            <button type="button" class="cs-btn cs-btn--rust" (click)="addStage()" [disabled]="!newStageName.trim()">
              + Agregar
            </button>
          </div>
        }

        <div class="cs-stages-list">
          @for (st of stages(); track st.id) {
            <div class="cs-stage-row">
              <div>
                <strong>{{ st.name }}</strong>
                <div class="cs-stage-meta">
                  <span>Trabajo: <code>{{ st.hours_expr }}</code></span>
                  <span>Espera: <code>{{ st.wait_hours_expr }}h</code></span>
                </div>
              </div>
              @if (isDraft) {
                <button type="button" class="cs-btn-del" (click)="deleteStage(st.id)">Eliminar</button>
              }
            </div>
          } @empty {
            <p class="cs-empty">No hay etapas de producción registradas todavía.</p>
          }
        </div>
      </section>
    </div>
  `,
  styles: [`
    .cs-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 1.25rem; }
    @media (max-width: 1024px) { .cs-grid { grid-template-columns: 1fr; } }
    .cs-card { background: #fff; border: 1px solid #DCE3DF; border-radius: 12px; padding: 1.25rem; display: flex; flex-direction: column; gap: 1rem; }
    .cs-card__head { display: flex; justify-content: space-between; align-items: flex-start; gap: 1rem; }
    .cs-card__title { margin: 0; font-size: 1.05rem; color: #1F4032; }
    .cs-card__sub { margin: 0.2rem 0 0; font-size: 0.82rem; color: #5B6E65; }
    .cs-form-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 0.85rem; }
    .cs-field { display: flex; flex-direction: column; gap: 0.3rem; font-size: 0.82rem; color: #2D4037; font-weight: 500; }
    .cs-field input { padding: 0.5rem 0.65rem; border: 1px solid #DCE3DF; border-radius: 8px; font-size: 0.9rem; }
    .cs-btn { border: none; border-radius: 8px; padding: 0.55rem 1rem; font-weight: 600; cursor: pointer; font-size: 0.85rem; }
    .cs-btn--primary { background: #1F4032; color: #fff; }
    .cs-btn--rust { background: #A14827; color: #fff; }
    .cs-alert { padding: 0.6rem 0.85rem; background: #EAF4EE; color: #1F4032; border-radius: 8px; font-size: 0.84rem; }
    .cs-stage-form { display: grid; grid-template-columns: 1.4fr 1fr 0.7fr 1.2fr auto; gap: 0.5rem; align-items: center; }
    .cs-stage-form input { padding: 0.5rem 0.6rem; border: 1px solid #DCE3DF; border-radius: 8px; font-size: 0.84rem; }
    .cs-stages-list { display: flex; flex-direction: column; gap: 0.6rem; }
    .cs-stage-row { display: flex; justify-content: space-between; align-items: center; padding: 0.75rem; border: 1px solid #DCE3DF; border-radius: 10px; background: #FAFBF9; }
    .cs-stage-meta { display: flex; gap: 1rem; font-size: 0.8rem; color: #5B6E65; margin-top: 0.25rem; }
    .cs-btn-del { background: transparent; border: 1px solid #E5B8A8; color: #A14827; border-radius: 6px; padding: 0.3rem 0.6rem; cursor: pointer; font-size: 0.78rem; }
    .cs-empty { color: #6E7F77; font-size: 0.85rem; text-align: center; padding: 1.5rem 0; }
  `],
})
export class CostStagesPanelComponent implements OnChanges {
  @Input({ required: true }) versionId!: number;
  @Input() isDraft = true;
  @Input() resources: Resource[] = [];

  private studio = inject(ProductStudioService);

  savingCost = signal(false);
  statusMessage = signal('');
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

  capacityOptions = computed<DropdownOption[]>(() => [
    { value: '', label: 'Sin recurso asignado' },
    ...this.resources
      .filter((r) => r.resource_type === 'capacidad')
      .map((r) => ({ value: String(r.id), label: `${r.name} (${r.capacity_per_week || 40}h/sem)` })),
  ]);

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['versionId'] && this.versionId) {
      this.loadAll();
    }
  }

  loadAll(): void {
    this.studio.getCostModel(this.versionId).subscribe(({ cost_model }) => {
      this.fixedDollars = (cost_model.components_json?.fixed_cost_cents || 0) / 100;
      this.laborRateDollars = (cost_model.components_json?.labor_rate_cents_per_hour || 0) / 100;
      this.indirectPct = (cost_model.components_json?.indirect_cost_bp || 0) / 100;
      this.marginMinPct = (cost_model.margin_min_bp || 1500) / 100;
      this.marginTargetPct = (cost_model.margin_target_bp || 3000) / 100;
      this.craftPremiumDollars = (cost_model.craft_premium_cents || 0) / 100;
      this.rangeBandPct = (cost_model.range_band_bp || 1000) / 100;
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
