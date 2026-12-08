import { Component, EventEmitter, Input, Output } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { RenderableDecision, RenderableOption } from '../../../../core/services/flow.service';

@Component({
  selector: 'app-dynamic-decision-field',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="ddf" [class.ddf--error]="!!errorMessage">
      <div class="ddf__header">
        <label class="ddf__label" [attr.for]="'field-' + decision.key">
          {{ decision.label }}
          @if (decision.required) {
            <span class="ddf__req" aria-label="obligatorio">*</span>
          }
        </label>
        @if (decision.required_by_rule) {
          <span class="ddf__rule-badge">Requerido por regla</span>
        }
      </div>

      <!-- Tipo: opciones (tarjetas seleccionables + estado bloqueado W4 con candado) -->
      @if (decision.decision_type === 'opciones') {
        <div class="ddf__options" role="radiogroup" [attr.aria-label]="decision.label">
          @for (opt of decision.options; track opt.clave) {
            <button
              type="button"
              class="ddf__option"
              [class.ddf__option--selected]="!opt.blocked && value === opt.clave"
              [class.ddf__option--blocked]="opt.blocked"
              [disabled]="opt.blocked || disabled"
              (click)="selectOption(opt)"
            >
              <div class="ddf__option-top">
                <span class="ddf__option-label">{{ opt.etiqueta }}</span>
                @if (opt.blocked) {
                  <span class="ddf__lock" title="Opción bloqueada" aria-label="Opción bloqueada">
                    <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                      <rect x="3" y="11" width="18" height="11" rx="2" ry="2"></rect>
                      <path d="M7 11V7a5 5 0 0 1 10 0v4"></path>
                    </svg>
                  </span>
                } @else if (value === opt.clave) {
                  <span class="ddf__check" aria-hidden="true">
                    <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round">
                      <polyline points="20 6 9 17 4 12"></polyline>
                    </svg>
                  </span>
                }
              </div>

              @if (opt.blocked && opt.block_reason) {
                <span class="ddf__block-reason">{{ opt.block_reason }}</span>
              } @else if (opt.etiquetas.length > 0) {
                <div class="ddf__tags">
                  @for (tag of opt.etiquetas; track tag) {
                    <span class="ddf__tag">{{ tag }}</span>
                  }
                </div>
              }
            </button>
          }
        </div>
      }

      <!-- Tipo: numero -->
      @else if (decision.decision_type === 'numero') {
        <div class="ddf__input-wrap">
          <input
            [id]="'field-' + decision.key"
            type="number"
            step="any"
            class="ddf__input"
            [disabled]="disabled"
            [attr.min]="minRule"
            [attr.max]="maxRule"
            [ngModel]="value ?? ''"
            (ngModelChange)="onNumberChange($event)"
            [placeholder]="rangePlaceholder"
          />
          @if (decision.unit) {
            <span class="ddf__unit">{{ decision.unit }}</span>
          }
        </div>
        @if (rangeHint) {
          <div class="ddf__hint">{{ rangeHint }}</div>
        }
      }

      <!-- Tipo: fecha -->
      @else if (decision.decision_type === 'fecha') {
        <div class="ddf__input-wrap">
          <input
            [id]="'field-' + decision.key"
            type="date"
            class="ddf__input"
            [disabled]="disabled"
            [attr.min]="minRule"
            [attr.max]="maxRule"
            [ngModel]="value ?? ''"
            (ngModelChange)="valueChange.emit($event)"
          />
        </div>
      }

      <!-- Tipo: texto -->
      @else {
        <div class="ddf__input-wrap">
          <input
            [id]="'field-' + decision.key"
            type="text"
            class="ddf__input"
            [disabled]="disabled"
            [ngModel]="value ?? ''"
            (ngModelChange)="valueChange.emit($event)"
            placeholder="Escribe tu respuesta..."
          />
        </div>
      }

      @if (errorMessage) {
        <div class="ddf__error" role="alert">{{ errorMessage }}</div>
      }
    </div>
  `,
  styles: [`
    .ddf {
      display: flex;
      flex-direction: column;
      gap: 0.45rem;
    }

    .ddf__header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 0.5rem;
      flex-wrap: wrap;
    }

    .ddf__label {
      font-family: 'Roboto', sans-serif;
      font-size: 0.92rem;
      font-weight: 600;
      color: var(--fr-text, #1a2420);
    }

    .ddf__req {
      color: var(--fr-accent, #a14827);
      margin-left: 0.15rem;
    }

    .ddf__rule-badge {
      font-size: 0.7rem;
      font-weight: 700;
      text-transform: uppercase;
      letter-spacing: 0.04em;
      padding: 0.15rem 0.5rem;
      border-radius: 4px;
      background: rgba(161, 72, 39, 0.12);
      color: var(--fr-accent, #a14827);
    }

    .ddf__options {
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
      gap: 0.65rem;
    }

    .ddf__option {
      text-align: left;
      padding: 0.85rem 1rem;
      border-radius: 8px;
      border: 1.5px solid var(--fr-border, #d9e0dc);
      background: var(--fr-surface, #ffffff);
      color: var(--fr-text, #1a2420);
      font-family: 'Roboto', sans-serif;
      cursor: pointer;
      display: flex;
      flex-direction: column;
      gap: 0.4rem;
      transition: border-color 0.15s ease, background 0.15s ease;
    }

    .ddf__option:hover:not(:disabled) {
      border-color: var(--fr-brand, #1f4032);
    }

    .ddf__option--selected {
      border-color: var(--fr-brand, #1f4032);
      background: rgba(31, 64, 50, 0.08);
      box-shadow: inset 0 0 0 1px var(--fr-brand, #1f4032);
    }

    .ddf__option--blocked {
      background: var(--fr-subtle, #ecebe7);
      border-color: var(--fr-border, #d9e0dc);
      color: var(--fr-muted, #76837d);
      cursor: not-allowed;
      opacity: 0.85;
    }

    .ddf__option-top {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 0.5rem;
      width: 100%;
    }

    .ddf__option-label {
      font-size: 0.9rem;
      font-weight: 600;
    }

    .ddf__lock {
      display: inline-flex;
      color: var(--fr-muted, #76837d);
      flex-shrink: 0;
    }

    .ddf__check {
      display: inline-flex;
      color: var(--fr-brand, #1f4032);
      flex-shrink: 0;
    }

    .ddf__block-reason {
      font-size: 0.78rem;
      color: var(--fr-accent, #a14827);
      line-height: 1.35;
    }

    .ddf__tags {
      display: flex;
      flex-wrap: wrap;
      gap: 0.3rem;
    }

    .ddf__tag {
      font-size: 0.7rem;
      padding: 0.12rem 0.45rem;
      border-radius: 4px;
      background: var(--fr-subtle, #efebe2);
      color: var(--fr-muted, #54635c);
    }

    .ddf__input-wrap {
      display: flex;
      align-items: center;
      border: 1px solid var(--fr-border, #d9e0dc);
      border-radius: 6px;
      background: var(--fr-surface, #ffffff);
      overflow: hidden;
      max-width: 380px;
    }

    .ddf__input-wrap:focus-within {
      border-color: var(--fr-brand, #1f4032);
    }

    .ddf--error .ddf__input-wrap {
      border-color: var(--fr-accent, #a14827);
    }

    .ddf__input {
      flex: 1;
      height: 38px;
      padding: 0 0.75rem;
      border: none;
      background: transparent;
      color: var(--fr-text, #1a2420);
      font-family: 'Roboto', sans-serif;
      font-size: 0.9rem;
      box-sizing: border-box;
      width: 100%;
    }

    .ddf__input:focus {
      outline: none;
    }

    .ddf__unit {
      padding: 0 0.75rem;
      font-size: 0.82rem;
      font-weight: 600;
      color: var(--fr-muted, #54635c);
      border-left: 1px solid var(--fr-border, #d9e0dc);
      height: 38px;
      display: inline-flex;
      align-items: center;
      background: var(--fr-subtle, #f4f1ea);
    }

    .ddf__hint {
      font-size: 0.78rem;
      color: var(--fr-muted, #54635c);
    }

    .ddf__error {
      font-size: 0.8rem;
      font-weight: 500;
      color: var(--fr-accent, #a14827);
    }
  `]
})
export class DynamicDecisionFieldComponent {
  @Input({ required: true }) decision!: RenderableDecision;
  @Input() value: unknown = null;
  @Input() errorMessage: string | null = null;
  @Input() disabled = false;

  @Output() valueChange = new EventEmitter<unknown>();

  get minRule(): string | number | null {
    const v = this.decision.validation_rules?.['min'];
    return v !== undefined && v !== null ? (v as string | number) : null;
  }

  get maxRule(): string | number | null {
    const v = this.decision.validation_rules?.['max'];
    return v !== undefined && v !== null ? (v as string | number) : null;
  }

  get rangeHint(): string {
    const min = this.minRule;
    const max = this.maxRule;
    const unit = this.decision.unit ? ` ${this.decision.unit}` : '';
    if (min !== null && max !== null) return `Rango permitido: ${min} a ${max}${unit}`;
    if (min !== null) return `Valor mínimo: ${min}${unit}`;
    if (max !== null) return `Valor máximo: ${max}${unit}`;
    return '';
  }

  get rangePlaceholder(): string {
    const min = this.minRule;
    const max = this.maxRule;
    if (min !== null && max !== null) return `${min} – ${max}`;
    return 'Ingresa un número';
  }

  selectOption(opt: RenderableOption): void {
    if (opt.blocked || this.disabled) return;
    this.valueChange.emit(opt.clave);
  }

  onNumberChange(raw: string | number): void {
    if (raw === '' || raw === null || raw === undefined) {
      this.valueChange.emit(null);
      return;
    }
    const parsed = Number(raw);
    this.valueChange.emit(Number.isNaN(parsed) ? raw : parsed);
  }
}
