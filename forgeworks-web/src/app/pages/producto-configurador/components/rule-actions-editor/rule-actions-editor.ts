import { CommonModule } from '@angular/common';
import { Component, EventEmitter, Input, Output } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RuleAction, RuleActionType } from '../../../../core/models/rule-ast.model';
import { ProductDecision } from '../../../../core/services/product.service';
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';

@Component({
  selector: 'app-rule-actions-editor',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent],
  template: `
    <div class="ae">
      <div class="ae__header">
        <div>
          <span class="ae__hint">Se ejecutarán en orden cuando la condición se cumpla.</span>
        </div>
        <button type="button" class="ae__add" (click)="addAction()">+ Agregar acción</button>
      </div>

      @for (action of actions; track $index; let idx = $index) {
        <div class="ae__item">
          <div class="ae__item-top">
            <span class="ae__idx">{{ idx + 1 }}</span>
            <div class="ae__type-dd">
              <app-dropdown
                [options]="actionTypeOptions"
                [value]="action.action_type"
                (selectionChange)="changeType(idx, $any($event))"
              ></app-dropdown>
            </div>
            @if (actions.length > 1) {
              <button type="button" class="ae__remove" (click)="removeAction(idx)" title="Eliminar acción">✕</button>
            }
          </div>

          <div class="ae__fields">
            @if (action.action_type === 'bloquear_opcion') {
              <div class="ae__field">
                <span class="ae__label">Decisión</span>
                <app-dropdown
                  [options]="optionDecisionDropdowns"
                  [value]="action.params_json['decision_key'] || ''"
                  placeholder="Elegir decisión..."
                  (selectionChange)="updateParam(idx, 'decision_key', $event)"
                ></app-dropdown>
              </div>
              <div class="ae__field">
                <span class="ae__label">Opción a bloquear</span>
                @if (optionsForDecision(action.params_json['decision_key']).length > 0) {
                  <app-dropdown
                    [options]="optionsForDecision(action.params_json['decision_key'])"
                    [value]="action.params_json['option_key'] || ''"
                    placeholder="Elegir opción..."
                    (selectionChange)="updateParam(idx, 'option_key', $event)"
                  ></app-dropdown>
                } @else {
                  <input
                    class="ae__input"
                    type="text"
                    [ngModel]="action.params_json['option_key']"
                    (ngModelChange)="updateParam(idx, 'option_key', $event)"
                    placeholder="Clave de opción (ej. expres)"
                  />
                }
              </div>
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Motivo visible</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['reason']"
                  (ngModelChange)="updateParam(idx, 'reason', $event)"
                  placeholder="Ej. No disponible para mesas mayores a 3 m"
                />
              </div>
            }

            @if (action.action_type === 'exigir_decision') {
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Decisión obligatoria</span>
                <app-dropdown
                  [options]="allDecisionDropdowns"
                  [value]="action.params_json['decision_key'] || ''"
                  placeholder="Elegir decisión..."
                  (selectionChange)="updateParam(idx, 'decision_key', $event)"
                ></app-dropdown>
              </div>
            }

            @if (action.action_type === 'ajustar_precio') {
              <div class="ae__field">
                <span class="ae__label">Tipo de ajuste</span>
                <app-dropdown
                  [options]="priceModeOptions"
                  [value]="action.params_json['mode'] || 'fixed_cents'"
                  (selectionChange)="updateParam(idx, 'mode', $event)"
                ></app-dropdown>
              </div>
              <div class="ae__field">
                <span class="ae__label">
                  {{ action.params_json['mode'] === 'percent_bp' ? 'Porcentaje (%)' : 'Monto ($)' }}
                </span>
                @if (action.params_json['mode'] === 'percent_bp') {
                  <div class="ae__affix-input">
                    <input
                      type="number"
                      step="0.5"
                      [ngModel]="(action.params_json['amount'] || 0) / 100"
                      (ngModelChange)="updateParam(idx, 'amount', Math.round((+$event || 0) * 100))"
                      placeholder="10"
                    />
                    <span>%</span>
                  </div>
                } @else {
                  <div class="ae__affix-input">
                    <span class="ae__affix-start">$</span>
                    <input
                      type="number"
                      step="0.5"
                      [ngModel]="(action.params_json['amount'] || 0) / 100"
                      (ngModelChange)="updateParam(idx, 'amount', Math.round((+$event || 0) * 100))"
                      placeholder="50.00"
                    />
                  </div>
                }
              </div>
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Concepto en el desglose</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['label']"
                  (ngModelChange)="updateParam(idx, 'label', $event)"
                  placeholder="Ej. Recargo por acabado manual"
                />
              </div>
            }

            @if (action.action_type === 'agregar_tiempo') {
              <div class="ae__field">
                <span class="ae__label">Unidad</span>
                <app-dropdown
                  [options]="timeUnitOptions"
                  [value]="action.params_json['unit'] || 'days'"
                  (selectionChange)="updateParam(idx, 'unit', $event)"
                ></app-dropdown>
              </div>
              <div class="ae__field">
                <span class="ae__label">Cantidad</span>
                <input
                  class="ae__input"
                  type="number"
                  step="0.5"
                  min="0.5"
                  [ngModel]="action.params_json['amount']"
                  (ngModelChange)="updateParam(idx, 'amount', +$event)"
                  placeholder="2"
                />
              </div>
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Motivo</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['label']"
                  (ngModelChange)="updateParam(idx, 'label', $event)"
                  placeholder="Ej. Secado adicional por lijado manual"
                />
              </div>
            }

            @if (action.action_type === 'aviso') {
              <div class="ae__field">
                <span class="ae__label">Nivel</span>
                <app-dropdown
                  [options]="severityOptions"
                  [value]="action.params_json['severity'] || 'info'"
                  (selectionChange)="updateParam(idx, 'severity', $event)"
                ></app-dropdown>
              </div>
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Mensaje</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['message']"
                  (ngModelChange)="updateParam(idx, 'message', $event)"
                  placeholder="Mensaje para el cliente o artesano"
                />
              </div>
            }

            @if (action.action_type === 'forzar_ruta') {
              <div class="ae__field">
                <span class="ae__label">Nodo o ruta destino</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['target_node_key']"
                  (ngModelChange)="updateParam(idx, 'target_node_key', $event)"
                  placeholder="Nombre del nodo destino"
                />
              </div>
              <div class="ae__field ae__field--wide">
                <span class="ae__label">Motivo del desvío</span>
                <input
                  class="ae__input"
                  type="text"
                  [ngModel]="action.params_json['reason']"
                  (ngModelChange)="updateParam(idx, 'reason', $event)"
                  placeholder="Ej. Requiere revisión técnica previa"
                />
              </div>
            }
          </div>
        </div>
      }
    </div>
  `,
  styles: [`
    :host { display: block; width: 100%; }
    * { box-sizing: border-box; }
    .ae { display: flex; flex-direction: column; gap: 0.75rem; }
    .ae__header { display: flex; justify-content: space-between; align-items: center; gap: 0.75rem; flex-wrap: wrap; }
    .ae__hint { font-size: 0.8rem; color: #607269; }
    .ae__add {
      padding: 0.4rem 0.85rem; border-radius: 8px; border: 1px solid #1F4032;
      background: #fff; color: #1F4032; font-size: 0.8rem; font-weight: 600; cursor: pointer;
    }
    .ae__add:hover { background: #EBF2EE; }
    .ae__item {
      border-left: 3px solid #A14827;
      background: #FAFBF9;
      border-radius: 0 10px 10px 0;
      padding: 0.75rem 0.9rem;
      display: flex;
      flex-direction: column;
      gap: 0.7rem;
    }
    .ae__item-top { display: flex; align-items: center; gap: 0.6rem; }
    .ae__idx {
      width: 22px; height: 22px; border-radius: 50%; background: #FBEFE9; color: #A14827;
      font-size: 0.74rem; font-weight: 700; display: inline-grid; place-content: center; flex-shrink: 0;
    }
    .ae__type-dd { width: 220px; }
    .ae__remove {
      margin-left: auto; padding: 0.28rem 0.55rem; border-radius: 6px; border: 1px solid #E8C5B8;
      background: transparent; color: #A14827; cursor: pointer; font-size: 0.78rem;
    }
    .ae__remove:hover { background: #FBEFE9; }
    .ae__fields {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(180px, 1fr));
      gap: 0.65rem 0.85rem;
    }
    .ae__field { display: flex; flex-direction: column; gap: 0.25rem; min-width: 0; }
    .ae__field--wide { grid-column: span 1; }
    .ae__label { font-size: 0.75rem; font-weight: 500; color: #4A5B53; }
    .ae__input {
      width: 100%; height: 38px; padding: 0 0.65rem; border: 1.5px solid #DCE3DF;
      border-radius: 10px; background: #fff; font-size: 0.84rem; color: #231F20;
    }
    .ae__input:focus { outline: none; border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .ae__affix-input {
      display: flex; align-items: center; height: 38px; border: 1.5px solid #DCE3DF;
      border-radius: 10px; background: #fff; overflow: hidden;
    }
    .ae__affix-input:focus-within { border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.1); }
    .ae__affix-input input { flex: 1; min-width: 0; height: 100%; border: none; outline: none; padding: 0 0.6rem; font-size: 0.85rem; }
    .ae__affix-input span { padding: 0 0.65rem 0 0; font-size: 0.82rem; font-weight: 600; color: #607269; }
    .ae__affix-input .ae__affix-start { padding: 0 0 0 0.65rem; }
  `],
})
export class RuleActionsEditorComponent {
  @Input() actions: RuleAction[] = [];
  @Input() decisions: ProductDecision[] = [];
  @Output() actionsChange = new EventEmitter<RuleAction[]>();

  Math = Math;

  actionTypeOptions: DropdownOption[] = [
    { value: 'ajustar_precio', label: 'Ajustar precio (recargo / descuento)' },
    { value: 'agregar_tiempo', label: 'Agregar tiempo al plazo' },
    { value: 'bloquear_opcion', label: 'Bloquear opción de decisión' },
    { value: 'exigir_decision', label: 'Exigir decisión adicional' },
    { value: 'aviso', label: 'Mostrar aviso o advertencia' },
    { value: 'forzar_ruta', label: 'Forzar ruta en el grafo' },
  ];

  priceModeOptions: DropdownOption[] = [
    { value: 'fixed_cents', label: 'Monto fijo ($)' },
    { value: 'percent_bp', label: 'Porcentaje (%)' },
  ];

  timeUnitOptions: DropdownOption[] = [
    { value: 'days', label: 'Días' },
    { value: 'hours', label: 'Horas' },
  ];

  severityOptions: DropdownOption[] = [
    { value: 'info', label: 'Información' },
    { value: 'warning', label: 'Advertencia' },
  ];

  get optionDecisionDropdowns(): DropdownOption[] {
    return this.decisions
      .filter((d) => d.decision_type === 'opciones')
      .map((d) => ({ value: d.key, label: d.label, subtitle: `d.${d.key}` }));
  }

  get allDecisionDropdowns(): DropdownOption[] {
    return this.decisions.map((d) => ({ value: d.key, label: d.label, subtitle: `d.${d.key}` }));
  }

  optionsForDecision(decKey: string | undefined): DropdownOption[] {
    if (!decKey) return [];
    const found = this.decisions.find((d) => d.key === decKey);
    return (found?.options_json || []).map((o) => ({ value: o.clave, label: o.etiqueta, subtitle: o.clave }));
  }

  addAction() {
    const next: RuleAction = {
      action_type: 'ajustar_precio',
      params_json: { mode: 'fixed_cents', amount: 0, label: '' },
      sort_order: this.actions.length,
    };
    this.actionsChange.emit([...this.actions, next]);
  }

  removeAction(idx: number) {
    this.actionsChange.emit(
      this.actions.filter((_, i) => i !== idx).map((a, i) => ({ ...a, sort_order: i }))
    );
  }

  changeType(idx: number, type: RuleActionType) {
    const defaults: Record<RuleActionType, Record<string, any>> = {
      bloquear_opcion: { decision_key: '', option_key: '', reason: '' },
      exigir_decision: { decision_key: '' },
      ajustar_precio: { mode: 'fixed_cents', amount: 0, label: '' },
      agregar_tiempo: { unit: 'days', amount: 1, label: '' },
      aviso: { severity: 'info', message: '' },
      forzar_ruta: { target_node_key: '', reason: '' },
    };
    const copy = [...this.actions];
    copy[idx] = { ...copy[idx], action_type: type, params_json: defaults[type] };
    this.actionsChange.emit(copy);
  }

  updateParam(idx: number, key: string, value: any) {
    const copy = [...this.actions];
    copy[idx] = {
      ...copy[idx],
      params_json: { ...copy[idx].params_json, [key]: value },
    };
    this.actionsChange.emit(copy);
  }
}
