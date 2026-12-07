import { CommonModule } from '@angular/common';
import { Component, EventEmitter, Input, Output } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RuleAction, RuleActionType } from '../../../../core/models/rule-ast.model';
import { ProductDecision } from '../../../../core/services/product.service';

@Component({
  selector: 'app-rule-actions-editor',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="actions-editor">
      <div class="actions-editor__header">
        <h4>Entonces hacer... ({{ actions.length }})</h4>
        <button type="button" class="actions-editor__add" (click)="addAction()">+ Agregar acción</button>
      </div>

      @for (action of actions; track $index) {
        <div class="actions-editor__card">
          <div class="actions-editor__row">
            <select
              class="actions-editor__select"
              [ngModel]="action.action_type"
              (ngModelChange)="changeType($index, $event)"
            >
              <option value="bloquear_opcion">Bloquear opción</option>
              <option value="exigir_decision">Exigir decisión</option>
              <option value="ajustar_precio">Ajustar precio</option>
              <option value="agregar_tiempo">Agregar tiempo</option>
              <option value="aviso">Mostrar aviso</option>
              <option value="forzar_ruta">Forzar ruta</option>
            </select>

            @if (actions.length > 1) {
              <button type="button" class="actions-editor__remove" (click)="removeAction($index)">✕</button>
            }
          </div>

          <div class="actions-editor__fields">
            @if (action.action_type === 'bloquear_opcion') {
              <select
                class="actions-editor__input"
                [ngModel]="action.params_json['decision_key']"
                (ngModelChange)="updateParam($index, 'decision_key', $event)"
              >
                <option value="">Elegir decisión...</option>
                @for (d of optionDecisions; track d.key) {
                  <option [value]="d.key">{{ d.label }}</option>
                }
              </select>
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['option_key']"
                (ngModelChange)="updateParam($index, 'option_key', $event)"
                placeholder="Clave de opción (ej. expres)"
              />
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['reason']"
                (ngModelChange)="updateParam($index, 'reason', $event)"
                placeholder="Motivo del bloqueo"
              />
            }

            @if (action.action_type === 'exigir_decision') {
              <select
                class="actions-editor__input"
                [ngModel]="action.params_json['decision_key']"
                (ngModelChange)="updateParam($index, 'decision_key', $event)"
              >
                <option value="">Elegir decisión...</option>
                @for (d of decisions; track d.key) {
                  <option [value]="d.key">{{ d.label }}</option>
                }
              </select>
            }

            @if (action.action_type === 'ajustar_precio') {
              <select
                class="actions-editor__input"
                [ngModel]="action.params_json['mode']"
                (ngModelChange)="updateParam($index, 'mode', $event)"
              >
                <option value="fixed_cents">Monto fijo (centavos)</option>
                <option value="percent_bp">Porcentaje (puntos base, 100 = 1%)</option>
              </select>
              <input
                class="actions-editor__input"
                type="number"
                [ngModel]="action.params_json['amount']"
                (ngModelChange)="updateParam($index, 'amount', +$event)"
                placeholder="Monto entero (ej. 1500)"
              />
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['label']"
                (ngModelChange)="updateParam($index, 'label', $event)"
                placeholder="Concepto del recargo/descuento"
              />
            }

            @if (action.action_type === 'agregar_tiempo') {
              <select
                class="actions-editor__input"
                [ngModel]="action.params_json['unit']"
                (ngModelChange)="updateParam($index, 'unit', $event)"
              >
                <option value="hours">Horas</option>
                <option value="days">Días</option>
              </select>
              <input
                class="actions-editor__input"
                type="number"
                step="0.5"
                [ngModel]="action.params_json['amount']"
                (ngModelChange)="updateParam($index, 'amount', +$event)"
                placeholder="Cantidad"
              />
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['label']"
                (ngModelChange)="updateParam($index, 'label', $event)"
                placeholder="Descripción"
              />
            }

            @if (action.action_type === 'aviso') {
              <select
                class="actions-editor__input"
                [ngModel]="action.params_json['severity']"
                (ngModelChange)="updateParam($index, 'severity', $event)"
              >
                <option value="info">Información</option>
                <option value="warning">Advertencia</option>
              </select>
              <input
                class="actions-editor__input actions-editor__input--wide"
                type="text"
                [ngModel]="action.params_json['message']"
                (ngModelChange)="updateParam($index, 'message', $event)"
                placeholder="Mensaje para el cliente o artesano"
              />
            }

            @if (action.action_type === 'forzar_ruta') {
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['target_node_key']"
                (ngModelChange)="updateParam($index, 'target_node_key', $event)"
                placeholder="Clave del nodo destino"
              />
              <input
                class="actions-editor__input"
                type="text"
                [ngModel]="action.params_json['reason']"
                (ngModelChange)="updateParam($index, 'reason', $event)"
                placeholder="Motivo del desvío"
              />
            }
          </div>
        </div>
      }
    </div>
  `,
  styles: [`
    .actions-editor { display: flex; flex-direction: column; gap: 0.6rem; }
    .actions-editor__header { display: flex; justify-content: space-between; align-items: center; }
    .actions-editor__header h4 { margin: 0; font-size: 0.9rem; color: #1F4032; }
    .actions-editor__add {
      padding: 0.3rem 0.7rem; border-radius: 6px; border: 1px solid #1F4032;
      background: #fff; color: #1F4032; font-size: 0.8rem; font-weight: 600; cursor: pointer;
    }
    .actions-editor__card {
      border: 1px solid #DCE3DF; border-radius: 8px; padding: 0.65rem; background: #FAFBF9;
      display: flex; flex-direction: column; gap: 0.5rem;
    }
    .actions-editor__row { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; }
    .actions-editor__select, .actions-editor__input {
      height: 34px; padding: 0 0.55rem; border: 1px solid #DCE3DF; border-radius: 6px;
      background: #fff; font-size: 0.82rem; color: #1F4032;
    }
    .actions-editor__fields { display: flex; gap: 0.45rem; flex-wrap: wrap; }
    .actions-editor__input--wide { flex: 1; min-width: 220px; }
    .actions-editor__remove {
      padding: 0.2rem 0.5rem; border-radius: 6px; border: 1px solid #FECACA;
      background: #FEF2F2; color: #B91C1C; cursor: pointer;
    }
  `],
})
export class RuleActionsEditorComponent {
  @Input() actions: RuleAction[] = [];
  @Input() decisions: ProductDecision[] = [];
  @Output() actionsChange = new EventEmitter<RuleAction[]>();

  get optionDecisions(): ProductDecision[] {
    return this.decisions.filter((d) => d.decision_type === 'opciones');
  }

  addAction() {
    const next: RuleAction = {
      action_type: 'aviso',
      params_json: { severity: 'info', message: '' },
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
      agregar_tiempo: { unit: 'hours', amount: 1, label: '' },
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
