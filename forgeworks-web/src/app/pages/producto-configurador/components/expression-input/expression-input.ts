import { CommonModule } from '@angular/common';
import { Component, EventEmitter, Input, Output, forwardRef } from '@angular/core';
import { FormsModule } from '@angular/forms';
import {
  ArithmeticOperator,
  ConditionNode,
  ExpressionNode,
  RefNamespace,
} from '../../../../core/models/rule-ast.model';
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';
import { ConditionNodeComponent } from '../condition-node/condition-node';

@Component({
  selector: 'app-expression-input',
  standalone: true,
  imports: [
    CommonModule,
    FormsModule,
    DropdownComponent,
    forwardRef(() => ConditionNodeComponent),
  ],
  template: `
    <div class="expr-input" [class.expr-input--nested]="expr.type === 'if' || expr.type === 'arithmetic'">
      <div class="expr-input__kind">
        <app-dropdown
          [options]="kindOptions"
          [value]="expr.type"
          (selectionChange)="changeKind($any($event))"
          placeholder="Tipo..."
        ></app-dropdown>
      </div>

      @if (expr.type === 'ref') {
        <div class="expr-input__ref">
          <app-dropdown
            [options]="refOptions"
            [searchable]="true"
            [value]="refSelectionValue"
            (selectionChange)="onRefSelect($event)"
            placeholder="Elegir decisión, variable o recurso..."
          ></app-dropdown>
        </div>
      }

      @if (expr.type === 'literal') {
        @if (suggestedLiteralOptions.length > 0) {
          <div class="expr-input__ref">
            <app-dropdown
              [options]="suggestedLiteralOptions"
              [searchable]="true"
              [value]="literalDisplay"
              (selectionChange)="onLiteralChange($event)"
              placeholder="Elegir opción..."
            ></app-dropdown>
          </div>
        } @else {
          <input
            class="expr-input__literal"
            type="text"
            [ngModel]="literalDisplay"
            (ngModelChange)="onLiteralChange($event)"
            placeholder="Escribe un número o texto..."
          />
        }
      }

      @if (expr.type === 'call') {
        <div class="expr-input__call">
          <span class="expr-input__fn-tag">consumo(</span>
          <div class="expr-input__call-dd">
            <app-dropdown
              [options]="resourceOptions"
              [searchable]="true"
              [value]="callResourceKey"
              (selectionChange)="onCallResourceChange($event)"
              placeholder="Elegir recurso..."
            ></app-dropdown>
          </div>
          <span class="expr-input__fn-tag">)</span>
        </div>
      }

      @if (expr.type === 'arithmetic') {
        <div class="expr-input__arith">
          <app-expression-input
            [expr]="expr.left"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            (exprChange)="updateArith('left', $event)"
          ></app-expression-input>
          <div class="expr-input__op">
            <app-dropdown
              [options]="arithOpOptions"
              [value]="expr.operator"
              (selectionChange)="updateArithOp($any($event))"
            ></app-dropdown>
          </div>
          <app-expression-input
            [expr]="expr.right"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            (exprChange)="updateArith('right', $event)"
          ></app-expression-input>
        </div>
      }

      @if (expr.type === 'if') {
        <div class="expr-input__if">
          <div class="expr-input__if-row">
            <span class="expr-input__if-label">SI</span>
            <app-condition-node
              [node]="expr.condition"
              [depth]="depth + 1"
              [refOptions]="refOptions"
              [resourceOptions]="resourceOptions"
              [decisionOptionsMap]="decisionOptionsMap"
              [canDelete]="false"
              (nodeChange)="updateIfCondition($event)"
            ></app-condition-node>
          </div>
          <div class="expr-input__if-row">
            <span class="expr-input__if-label">ENTONCES</span>
            <app-expression-input
              [expr]="expr.then_expr"
              [depth]="depth + 1"
              [refOptions]="refOptions"
              [resourceOptions]="resourceOptions"
              (exprChange)="updateIfBranch('then_expr', $event)"
            ></app-expression-input>
          </div>
          <div class="expr-input__if-row">
            <span class="expr-input__if-label">SI NO</span>
            <app-expression-input
              [expr]="expr.else_expr"
              [depth]="depth + 1"
              [refOptions]="refOptions"
              [resourceOptions]="resourceOptions"
              (exprChange)="updateIfBranch('else_expr', $event)"
            ></app-expression-input>
          </div>
        </div>
      }
    </div>
  `,
  styles: [`
    :host { display: block; min-width: 0; flex: 1; }
    * { box-sizing: border-box; }
    .expr-input {
      display: flex;
      align-items: center;
      gap: 0.45rem;
      flex-wrap: wrap;
      min-width: 0;
    }
    .expr-input--nested {
      flex-direction: column;
      align-items: stretch;
      width: 100%;
      padding: 0.65rem;
      background: #FAFBF9;
      border: 1px dashed #CBD6D0;
      border-radius: 10px;
    }
    .expr-input__kind { width: 132px; flex-shrink: 0; }
    .expr-input__op { width: 76px; flex-shrink: 0; }
    .expr-input__ref { min-width: 185px; flex: 1; }
    .expr-input__literal {
      height: 38px;
      padding: 0 0.7rem;
      border: 1.5px solid #DCE3DF;
      border-radius: 10px;
      font-size: 0.84rem;
      min-width: 140px;
      flex: 1;
      background: #fff;
      color: #231F20;
    }
    .expr-input__literal:focus {
      outline: none;
      border-color: #1F4032;
      box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.12);
    }
    .expr-input__call {
      display: flex;
      align-items: center;
      gap: 0.35rem;
      flex: 1;
      min-width: 210px;
    }
    .expr-input__call-dd { flex: 1; min-width: 140px; }
    .expr-input__fn-tag {
      font-family: monospace;
      font-size: 0.82rem;
      color: #A14827;
      font-weight: 700;
    }
    .expr-input__arith {
      display: flex;
      align-items: center;
      gap: 0.45rem;
      flex-wrap: wrap;
      width: 100%;
    }
    .expr-input__if {
      display: flex;
      flex-direction: column;
      gap: 0.6rem;
      margin-top: 0.25rem;
    }
    .expr-input__if-row {
      display: flex;
      flex-direction: column;
      gap: 0.3rem;
    }
    .expr-input__if-label {
      font-size: 0.72rem;
      font-weight: 700;
      letter-spacing: 0.05em;
      color: #A14827;
    }
  `],
})
export class ExpressionInputComponent {
  @Input({ required: true }) expr!: ExpressionNode;
  @Input() depth = 1;
  @Input() refOptions: DropdownOption[] = [];
  @Input() resourceOptions: DropdownOption[] = [];
  @Input() suggestedLiteralOptions: DropdownOption[] = [];
  @Input() decisionOptionsMap: Record<string, DropdownOption[]> = {};
  @Output() exprChange = new EventEmitter<ExpressionNode>();

  arithOpOptions: DropdownOption[] = [
    { value: '+', label: '+' },
    { value: '-', label: '−' },
    { value: '*', label: '×' },
    { value: '/', label: '÷' },
  ];

  get kindOptions(): DropdownOption[] {
    return [
      { value: 'ref', label: 'Dato (d/v/r)' },
      { value: 'literal', label: 'Valor fijo' },
      { value: 'call', label: 'consumo()' },
      { value: 'arithmetic', label: 'Cálculo (+−×÷)' },
      { value: 'if', label: 'Condicional si()', disabled: this.depth >= 9 },
    ];
  }

  get refSelectionValue(): string {
    if (this.expr.type !== 'ref') return '';
    return this.expr.property
      ? `${this.expr.namespace}:${this.expr.key}:${this.expr.property}`
      : `${this.expr.namespace}:${this.expr.key}`;
  }

  get literalDisplay(): string {
    if (this.expr.type !== 'literal') return '';
    return Array.isArray(this.expr.value) ? this.expr.value.join(', ') : String(this.expr.value ?? '');
  }

  get callResourceKey(): string {
    if (this.expr.type !== 'call') return '';
    const first = this.expr.arguments[0];
    if (first?.type === 'literal' && typeof first.value === 'string') return first.value;
    return '';
  }

  changeKind(kind: ExpressionNode['type']) {
    if (kind === this.expr.type) return;
    switch (kind) {
      case 'ref':
        this.exprChange.emit({ type: 'ref', namespace: 'd', key: '' });
        break;
      case 'literal':
        this.exprChange.emit({ type: 'literal', value: '' });
        break;
      case 'call':
        this.exprChange.emit({
          type: 'call',
          function: 'consumo',
          arguments: [{ type: 'literal', value: '' }],
        });
        break;
      case 'arithmetic':
        this.exprChange.emit({
          type: 'arithmetic',
          left: { type: 'ref', namespace: 'd', key: '' },
          operator: '+',
          right: { type: 'literal', value: 0 },
        });
        break;
      case 'if':
        this.exprChange.emit({
          type: 'if',
          condition: {
            type: 'comparison',
            left: { type: 'ref', namespace: 'd', key: '' },
            operator: '=',
            right: { type: 'literal', value: '' },
          },
          then_expr: { type: 'literal', value: 0 },
          else_expr: { type: 'literal', value: 0 },
        });
        break;
    }
  }

  onRefSelect(val: string) {
    if (!val) return;
    const parts = val.split(':');
    const ns = parts[0] as RefNamespace;
    const key = parts[1] || '';
    const prop = parts[2] || undefined;
    this.exprChange.emit({
      type: 'ref',
      namespace: ns,
      key,
      ...(prop ? { property: prop } : {}),
    });
  }

  onLiteralChange(raw: string) {
    const trimmed = raw.trim();
    if (trimmed !== '' && !Number.isNaN(Number(trimmed))) {
      this.exprChange.emit({ type: 'literal', value: Number(trimmed) });
    } else if (trimmed === 'true' || trimmed === 'false') {
      this.exprChange.emit({ type: 'literal', value: trimmed === 'true' });
    } else {
      this.exprChange.emit({ type: 'literal', value: raw });
    }
  }

  onCallResourceChange(resourceKey: string) {
    this.exprChange.emit({
      type: 'call',
      function: 'consumo',
      arguments: [{ type: 'literal', value: resourceKey }],
    });
  }

  updateArith(side: 'left' | 'right', next: ExpressionNode) {
    if (this.expr.type !== 'arithmetic') return;
    this.exprChange.emit({ ...this.expr, [side]: next });
  }

  updateArithOp(op: ArithmeticOperator) {
    if (this.expr.type !== 'arithmetic') return;
    this.exprChange.emit({ ...this.expr, operator: op });
  }

  updateIfCondition(cond: ConditionNode) {
    if (this.expr.type !== 'if') return;
    this.exprChange.emit({ ...this.expr, condition: cond });
  }

  updateIfBranch(branch: 'then_expr' | 'else_expr', next: ExpressionNode) {
    if (this.expr.type !== 'if') return;
    this.exprChange.emit({ ...this.expr, [branch]: next });
  }
}
