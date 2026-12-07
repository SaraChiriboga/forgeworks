import { CommonModule } from '@angular/common';
import { Component, EventEmitter, Input, Output } from '@angular/core';
import { FormsModule } from '@angular/forms';
import {
  ComparisonOperator,
  ConditionNode,
  ExpressionNode,
  GroupOperator,
} from '../../../../core/models/rule-ast.model';
import { DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';
import { ExpressionInputComponent } from '../expression-input/expression-input';

@Component({
  selector: 'app-condition-node',
  standalone: true,
  imports: [CommonModule, FormsModule, ExpressionInputComponent],
  template: `
    <div class="cond-node" [attr.data-depth]="depth % 5">
      @if (node.type === 'group') {
        <div class="cond-node__header">
          <div class="cond-node__op-toggle">
            <button
              type="button"
              class="cond-node__op-btn"
              [class.is-active]="node.operator === 'y'"
              (click)="setGroupOperator('y')"
            >
              Y (Todas)
            </button>
            <button
              type="button"
              class="cond-node__op-btn"
              [class.is-active]="node.operator === 'o'"
              (click)="setGroupOperator('o')"
            >
              O (Alguna)
            </button>
            <span class="cond-node__depth-badge">Nivel {{ depth }}</span>
          </div>

          <div class="cond-node__actions">
            @if (depth < 10) {
              <button type="button" class="cond-node__btn" (click)="addComparison()">+ Comparación</button>
              <button type="button" class="cond-node__btn" (click)="addGroup('y')">+ Grupo Y/O</button>
              <button type="button" class="cond-node__btn" (click)="addNegation()">+ NO</button>
            }
            @if (canDelete) {
              <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()">✕</button>
            }
          </div>
        </div>

        <div class="cond-node__children">
          @for (child of node.children; track $index) {
            <app-condition-node
              [node]="child"
              [depth]="depth + 1"
              [refOptions]="refOptions"
              [resourceOptions]="resourceOptions"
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
            <span class="cond-node__not-badge">NO (Negación)</span>
            <span class="cond-node__depth-badge">Nivel {{ depth }}</span>
          </div>
          @if (canDelete) {
            <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()">✕</button>
          }
        </div>
        <div class="cond-node__children">
          <app-condition-node
            [node]="node.child"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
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
            (exprChange)="updateComparisonSide('left', $event)"
          ></app-expression-input>

          <select
            class="cond-node__cmp-op"
            [ngModel]="node.operator"
            (ngModelChange)="updateComparisonOp($event)"
          >
            <option value="=">= (es)</option>
            <option value="!=">!= (no es)</option>
            <option value=">">&gt;</option>
            <option value=">=">&gt;=</option>
            <option value="<">&lt;</option>
            <option value="<=">&lt;=</option>
            <option value="contiene">contiene</option>
            <option value="en">está en</option>
          </select>

          <app-expression-input
            [expr]="node.right"
            [depth]="depth + 1"
            [refOptions]="refOptions"
            [resourceOptions]="resourceOptions"
            (exprChange)="updateComparisonSide('right', $event)"
          ></app-expression-input>

          @if (canDelete) {
            <button type="button" class="cond-node__btn cond-node__btn--danger" (click)="remove.emit()">✕</button>
          }
        </div>
      }
    </div>
  `,
  styles: [`
    .cond-node {
      border: 1px solid #DCE3DF;
      border-left: 4px solid #1F4032;
      border-radius: 8px;
      padding: 0.65rem 0.75rem;
      background: #ffffff;
      display: flex;
      flex-direction: column;
      gap: 0.55rem;
    }
    .cond-node[data-depth="2"] { border-left-color: #A14827; background: #fcfbf9; }
    .cond-node[data-depth="3"] { border-left-color: #2E6F56; background: #f8fbf9; }
    .cond-node[data-depth="4"] { border-left-color: #C27D38; background: #fdfaf6; }
    .cond-node[data-depth="0"] { border-left-color: #4A5568; background: #f9fafb; }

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
      gap: 0.35rem;
    }
    .cond-node__op-btn {
      padding: 0.25rem 0.6rem;
      border-radius: 6px;
      border: 1px solid #DCE3DF;
      background: #fff;
      font-size: 0.78rem;
      font-weight: 600;
      color: #4A5B53;
      cursor: pointer;
    }
    .cond-node__op-btn.is-active {
      background: #1F4032;
      color: #fff;
      border-color: #1F4032;
    }
    .cond-node__not-badge {
      padding: 0.22rem 0.55rem;
      border-radius: 6px;
      background: #A14827;
      color: #fff;
      font-size: 0.75rem;
      font-weight: 700;
    }
    .cond-node__depth-badge {
      font-size: 0.72rem;
      color: #6B7B74;
      font-variant-numeric: tabular-nums;
      margin-left: 0.25rem;
    }
    .cond-node__actions {
      display: flex;
      gap: 0.35rem;
      flex-wrap: wrap;
    }
    .cond-node__btn {
      padding: 0.25rem 0.55rem;
      border-radius: 6px;
      border: 1px solid #DCE3DF;
      background: #F4F7F5;
      color: #1F4032;
      font-size: 0.76rem;
      font-weight: 500;
      cursor: pointer;
    }
    .cond-node__btn:hover { background: #E7EFEA; }
    .cond-node__btn--danger {
      color: #B91C1C;
      background: #FEF2F2;
      border-color: #FECACA;
    }
    .cond-node__children {
      display: flex;
      flex-direction: column;
      gap: 0.5rem;
      padding-left: 0.5rem;
    }
    .cond-node__comparison {
      display: flex;
      align-items: center;
      gap: 0.5rem;
      flex-wrap: wrap;
    }
    .cond-node__cmp-op {
      height: 34px;
      padding: 0 0.5rem;
      border-radius: 6px;
      border: 1px solid #DCE3DF;
      background: #F4F7F5;
      color: #1F4032;
      font-weight: 600;
      font-size: 0.82rem;
    }
  `],
})
export class ConditionNodeComponent {
  @Input({ required: true }) node!: ConditionNode;
  @Input() depth = 1;
  @Input() refOptions: DropdownOption[] = [];
  @Input() resourceOptions: DropdownOption[] = [];
  @Input() canDelete = false;

  @Output() nodeChange = new EventEmitter<ConditionNode>();
  @Output() remove = new EventEmitter<void>();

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
