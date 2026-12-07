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
      <select
        class="expr-input__kind"
        [ngModel]="expr.type"
        (ngModelChange)="changeKind($event)"
        title="Tipo de operando"
      >
        <option value="ref">Ref (d/v/r)</option>
        <option value="literal">Valor</option>
        <option value="call">consumo()</option>
        <option value="arithmetic">Aritmética</option>
        <option value="if" [disabled]="depth >= 9">si(...)</option>
      </select>

      @if (expr.type === 'ref') {
        <div class="expr-input__ref">
          <app-dropdown
            [options]="refOptions"
            [searchable]="true"
            [ngModel]="refSelectionValue"
            (ngModelChange)="onRefSelect($event)"
            placeholder="Elegir referencia..."
          ></app-dropdown>
        </div>
      }

      @if (expr.type === 'literal') {
        <input
          class="expr-input__literal"
          type="text"
          [ngModel]="literalDisplay"
          (ngModelChange)="onLiteralChange($event)"
          placeholder="Valor (número o texto)"
        />
      }

      @if (expr.type === 'call') {
        <div class="expr-input__call">
          <span class="expr-input__fn-tag">consumo(</span>
          <app-dropdown
            [options]="resourceOptions"
            [searchable]="true"
            [ngModel]="callResourceKey"
            (ngModelChange)="onCallResourceChange($event)"
            placeholder="Recurso..."
          ></app-dropdown>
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
          <select
            class="expr-input__op"
            [ngModel]="expr.operator"
            (ngModelChange)="updateArithOp($event)"
          >
            <option value="+">+</option>
            <option value="-">-</option>
            <option value="*">*</option>
            <option value="/">/</option>
          </select>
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
    .expr-input {
      display: flex;
      align-items: center;
      gap: 0.4rem;
      flex-wrap: wrap;
    }
    .expr-input--nested {
      flex-direction: column;
      align-items: stretch;
      width: 100%;
      padding: 0.5rem;
      background: rgba(31, 64, 50, 0.03);
      border: 1px dashed #DCE3DF;
      border-radius: 6px;
    }
    .expr-input__kind,
    .expr-input__op {
      height: 34px;
      padding: 0 0.5rem;
      border: 1px solid #DCE3DF;
      border-radius: 6px;
      background: #fff;
      font-size: 0.8rem;
      color: #1F4032;
      font-weight: 500;
    }
    .expr-input__ref {
      min-width: 190px;
      flex: 1;
    }
    .expr-input__literal {
      height: 34px;
      padding: 0 0.6rem;
      border: 1px solid #DCE3DF;
      border-radius: 6px;
      font-size: 0.85rem;
      min-width: 120px;
    }
    .expr-input__call {
      display: flex;
      align-items: center;
      gap: 0.3rem;
      min-width: 210px;
    }
    .expr-input__fn-tag {
      font-family: monospace;
      font-size: 0.82rem;
      color: #A14827;
      font-weight: 600;
    }
    .expr-input__arith {
      display: flex;
      align-items: center;
      gap: 0.4rem;
      flex-wrap: wrap;
    }
    .expr-input__if {
      display: flex;
      flex-direction: column;
      gap: 0.5rem;
      margin-top: 0.25rem;
    }
    .expr-input__if-row {
      display: flex;
      flex-direction: column;
      gap: 0.25rem;
    }
    .expr-input__if-label {
      font-size: 0.72rem;
      font-weight: 700;
      letter-spacing: 0.04em;
      color: #A14827;
    }
  `],
})
export class ExpressionInputComponent {
  @Input({ required: true }) expr!: ExpressionNode;
  @Input() depth = 1;
  @Input() refOptions: DropdownOption[] = [];
  @Input() resourceOptions: DropdownOption[] = [];
  @Output() exprChange = new EventEmitter<ExpressionNode>();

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
