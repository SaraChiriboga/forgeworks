import { CommonModule } from '@angular/common';
import { Component, EventEmitter, Input, Output } from '@angular/core';
import { FormsModule } from '@angular/forms';
import {
  ComparisonOperator,
  ConditionNode,
  ExpressionNode,
  GroupOperator,
} from '../../../../core/models/rule-ast.model';
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';
import { ExpressionInputComponent } from '../expression-input/expression-input';

@Component({
  selector: 'app-condition-node',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent, ExpressionInputComponent],
  template: `
    <div class="cond-node" [attr.data-depth]="depth % 5">
      @if (node.type === 'group') {
        <div class="cond-node__header">
          <div class="cond-node__op-toggle">
            <span class="cond-node__hint">Cumplir</span>
            <div class="cond-node__segmented">
              <button
                type="button"
                class="cond-node__op-btn"
                [class.is-active]="node.operator === 'y'"
                (click)="setGroupOperator('y')"
              >
                Todas (Y)
              </button>
              <button
                type="button"
                class="cond-node__op-btn"
                [class.is-active]="node.operator === 'o'"
                (click)="setGroupOperator('o')"
              >
                Alguna (O)
              </button>
            </div>
          </div>

          <div class="cond-node__actions">
            @if (depth < 10) {
              <button type="button" class="cond-node__btn cond-node__btn--primary" (click)="addComparison()">+ Condición</button>
              <button type="button" class="cond-node__btn" (click)="addGroup('y')">+ Subgrupo</button>
              <button type="button" class="cond-node__btn" (click)="addNegation()">+ Negar (NO)</button>
            }
            @if (canDelete) {
              <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()" title="Quitar grupo">✕</button>
            }
          </div>
        </div>

        <div class="cond-node__children">
          @for (child of node.children; track $index; let idx = $index) {
            @if (idx > 0) {
              <div class="cond-node__connector">
                <span>{{ node.operator === 'y' ? 'Y' : 'O' }}</span>
              </div>
            }
            <app-condition-node
              [node]="child"
              [depth]="depth + 1"
              [refOptions]="refOptions"
              [resourceOptions]="resourceOptions"
              [decisionOptionsMap]="decisionOptionsMap"
              [canDelete]="node.children.length > 1"
              (nodeChange)="updateChild($index, $event)"
              (remove)="removeChild($index)"
            ></app-condition-node>
          }
        </div>
      }

      @if (node.type === 'not') {
        <div class="cond-node__header">
          <div class="cond-node__op-toggle">
            <span class="cond-node__not-badge">NO se cumpla</span>
          </div>
          @if (canDelete) {
            <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()" title="Quitar negación">✕</button>
          }
        </div>
        <div class="cond-node__children">
          <app-condition-node
            [node]="node.child"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            [decisionOptionsMap]="decisionOptionsMap"
            [canDelete]="false"
            (nodeChange)="updateNegationChild($event)"
          ></app-condition-node>
        </div>
      }

      @if (node.type === 'comparison') {
        <div class="cond-node__comparison">
          <app-expression-input
            [expr]="node.left"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            [decisionOptionsMap]="decisionOptionsMap"
            (exprChange)="updateComparisonSide('left', $event)"
          ></app-expression-input>

          <div class="cond-node__cmp-op">
            <app-dropdown
              [options]="comparisonOpOptions"
              [value]="node.operator"
              (selectionChange)="updateComparisonOp($any($event))"
            ></app-dropdown>
          </div>

          <app-expression-input
            [expr]="node.right"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            [decisionOptionsMap]="decisionOptionsMap"
            [suggestedLiteralOptions]="suggestedRightOptions"
            (exprChange)="updateComparisonSide('right', $event)"
          ></app-expression-input>

          @if (canDelete) {
            <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()" title="Quitar condición">✕</button>
          }
        </div>
      }
    </div>
  `,
  styles: [`
    :host { display: block; width: 100%; }
    * { box-sizing: border-box; }
    .cond-node {
      border-left: 3px solid #1F4032;
      padding: 0.65rem 0 0.65rem 0.9rem;
      display: flex;
      flex-direction: column;
      gap: 0.6rem;
    }
    .cond-node[data-depth="2"] { border-left-color: #A14827; }
    .cond-node[data-depth="3"] { border-left-color: #384D3D; }
    .cond-node[data-depth="4"] { border-left-color: #C27D38; }
    .cond-node[data-depth="0"] { border-left-color: #607269; }

    .cond-node__header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 0.5rem;
      flex-wrap: wrap;
    }
    .cond-node__op-toggle {
      display: flex;
      align-items: center;
      gap: 0.5rem;
    }
    .cond-node__hint {
      font-size: 0.78rem;
      font-weight: 600;
      color: #607269;
    }
    .cond-node__segmented {
      display: inline-flex;
      background: #EEF2F0;
      padding: 2px;
      border-radius: 8px;
    }
    .cond-node__op-btn {
      padding: 0.28rem 0.65rem;
      border-radius: 6px;
      border: none;
      background: transparent;
      font-size: 0.78rem;
      font-weight: 600;
      color: #4A5B53;
      cursor: pointer;
    }
    .cond-node__op-btn.is-active {
      background: #1F4032;
      color: #fff;
    }
    .cond-node__not-badge {
      padding: 0.24rem 0.65rem;
      border-radius: 6px;
      background: #A14827;
      color: #fff;
      font-size: 0.76rem;
      font-weight: 700;
    }
    .cond-node__actions {
      display: flex;
      gap: 0.4rem;
      flex-wrap: wrap;
    }
    .cond-node__btn {
      padding: 0.3rem 0.65rem;
      border-radius: 7px;
      border: 1px solid #DCE3DF;
      background: #fff;
      color: #1F4032;
      font-size: 0.76rem;
      font-weight: 600;
      cursor: pointer;
    }
    .cond-node__btn:hover { border-color: #1F4032; background: #F4F7F5; }
    .cond-node__btn--primary { background: #EBF2EE; border-color: #C7D7CE; }
    .cond-node__btn--danger {
      color: #A14827;
      background: transparent;
      border-color: #E8C5B8;
      padding: 0.3rem 0.55rem;
    }
    .cond-node__btn--danger:hover { background: #FBEFE9; border-color: #A14827; }
    .cond-node__children {
      display: flex;
      flex-direction: column;
      gap: 0.4rem;
    }
    .cond-node__connector {
      display: flex;
      align-items: center;
      gap: 0.5rem;
      font-size: 0.7rem;
      font-weight: 700;
      color: #8C9690;
      padding-left: 0.2rem;
    }
    .cond-node__connector span {
      background: #EEF2F0;
      color: #1F4032;
      padding: 0.1rem 0.45rem;
      border-radius: 999px;
    }
    .cond-node__comparison {
      display: flex;
      align-items: center;
      gap: 0.55rem;
      flex-wrap: wrap;
      background: #FAFBF9;
      border: 1px solid #E5EBE7;
      border-radius: 10px;
      padding: 0.65rem 0.75rem;
    }
    .cond-node__cmp-op { width: 145px; flex-shrink: 0; }
  `],
})
export class ConditionNodeComponent {
  @Input({ required: true }) node!: ConditionNode;
  @Input() depth = 1;
  @Input() refOptions: DropdownOption[] = [];
  @Input() resourceOptions: DropdownOption[] = [];
  @Input() decisionOptionsMap: Record<string, DropdownOption[]> = {};
  @Input() canDelete = false;

  @Output() nodeChange = new EventEmitter<ConditionNode>();
  @Output() remove = new EventEmitter<void>();

  comparisonOpOptions: DropdownOption[] = [
    { value: '=', label: 'es igual a (=)' },
    { value: '!=', label: 'es distinto de (≠)' },
    { value: '>', label: 'es mayor que (>)' },
    { value: '>=', label: 'mayor o igual (≥)' },
    { value: '<', label: 'es menor que (<)' },
    { value: '<=', label: 'menor o igual (≤)' },
    { value: 'contiene', label: 'contiene' },
    { value: 'en', label: 'está en' },
  ];

  get suggestedRightOptions(): DropdownOption[] {
    if (this.node.type !== 'comparison') return [];
    if (this.node.left.type === 'ref' && this.node.left.namespace === 'd' && !this.node.left.property) {
      return this.decisionOptionsMap[this.node.left.key] || [];
    }
    return [];
  }

  setGroupOperator(op: GroupOperator) {
    if (this.node.type !== 'group') return;
    this.nodeChange.emit({ ...this.node, operator: op });
  }

  addComparison() {
    if (this.node.type !== 'group') return;
    const next: ConditionNode = {
      type: 'comparison',
      left: { type: 'ref', namespace: 'd', key: '' },
      operator: '=',
      right: { type: 'literal', value: '' },
    };
    this.nodeChange.emit({ ...this.node, children: [...this.node.children, next] });
  }

  addGroup(op: GroupOperator) {
    if (this.node.type !== 'group') return;
    const next: ConditionNode = {
      type: 'group',
      operator: op,
      children: [
        {
          type: 'comparison',
          left: { type: 'ref', namespace: 'd', key: '' },
          operator: '=',
          right: { type: 'literal', value: '' },
        },
      ],
    };
    this.nodeChange.emit({ ...this.node, children: [...this.node.children, next] });
  }

  addNegation() {
    if (this.node.type !== 'group') return;
    const next: ConditionNode = {
      type: 'not',
      child: {
        type: 'comparison',
        left: { type: 'ref', namespace: 'd', key: '' },
        operator: '=',
        right: { type: 'literal', value: '' },
      },
    };
    this.nodeChange.emit({ ...this.node, children: [...this.node.children, next] });
  }

  updateChild(idx: number, updated: ConditionNode) {
    if (this.node.type !== 'group') return;
    const copy = [...this.node.children];
    copy[idx] = updated;
    this.nodeChange.emit({ ...this.node, children: copy });
  }

  removeChild(idx: number) {
    if (this.node.type !== 'group') return;
    const copy = this.node.children.filter((_, i) => i !== idx);
    this.nodeChange.emit({ ...this.node, children: copy });
  }

  updateNegationChild(updated: ConditionNode) {
    if (this.node.type !== 'not') return;
    this.nodeChange.emit({ ...this.node, child: updated });
  }

  updateComparisonSide(side: 'left' | 'right', expr: ExpressionNode) {
    if (this.node.type !== 'comparison') return;
    this.nodeChange.emit({ ...this.node, [side]: expr });
  }

  updateComparisonOp(op: ComparisonOperator) {
    if (this.node.type !== 'comparison') return;
    this.nodeChange.emit({ ...this.node, operator: op });
  }
}
