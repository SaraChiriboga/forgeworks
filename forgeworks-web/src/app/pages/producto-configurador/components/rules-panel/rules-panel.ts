import { CommonModule } from '@angular/common';
import { Component, Input, OnChanges, SimpleChanges, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import {
  ConditionNode,
  EvaluationTrace,
  LabelDictionary,
  ProductRule,
  RuleAction,
} from '../../../../core/models/rule-ast.model';
import {
  ProductDecision,
  ProductVariable,
} from '../../../../core/services/product.service';
import { Resource } from '../../../../core/services/inventory.service';
import { RuleService } from '../../../../core/services/rule.service';
import {
  AST_MAX_DEPTH,
  AST_MAX_NODES,
  validateConditionAst,
} from '../../../../core/utils/rule-ast-validator';
import {
  translateActionToSpanish,
  translateConditionToSpanish,
} from '../../../../core/utils/rule-natural-language';
import { DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';
import { ConditionNodeComponent } from '../condition-node/condition-node';
import { RuleActionsEditorComponent } from '../rule-actions-editor/rule-actions-editor';

@Component({
  selector: 'app-rules-panel',
  standalone: true,
  imports: [CommonModule, FormsModule, ConditionNodeComponent, RuleActionsEditorComponent],
  template: `
    <div class="rules-panel">
      <div class="rules-panel__toolbar">
        <div>
          <h3 class="rules-panel__title">Reglas de negocio</h3>
          <p class="rules-panel__subtitle">
            Define condiciones anidadas (Y / O / NO / si) y acciones automáticas ordenadas por prioridad.
          </p>
        </div>
        @if (isDraft && !editorOpen()) {
          <button type="button" class="rules-panel__primary-btn" (click)="openNewRule()">
            + Nueva regla
          </button>
        }
      </div>

      @if (errorMsg()) {
        <div class="rules-panel__alert">{{ errorMsg() }}</div>
      }

      @if (editorOpen()) {
        <div class="rules-editor">
          <div class="rules-editor__top">
            <input
              class="rules-editor__name"
              type="text"
              [ngModel]="ruleName()"
              (ngModelChange)="ruleName.set($event)"
              placeholder="Nombre de la regla (ej. Mesa larga sin entrega exprés)"
            />
            <label class="rules-editor__toggle">
              <input
                type="checkbox"
                [ngModel]="ruleActive()"
                (ngModelChange)="ruleActive.set($event)"
              />
              Activa
            </label>
          </div>

          <div class="rules-editor__nl-card">
            <div class="rules-editor__nl-header">
              <span>Lectura en lenguaje natural</span>
              <span class="rules-editor__budget" [class.is-invalid]="!astValidation().valid">
                Profundidad: {{ astValidation().maxDepth }}/{{ maxDepth }} · Nodos: {{ astValidation().nodeCount }}/{{ maxNodes }}
              </span>
            </div>
            <p class="rules-editor__nl-text">{{ naturalLanguagePreview() }}</p>
            @if (astValidation().errors.length > 0) {
              <ul class="rules-editor__errors">
                @for (err of astValidation().errors; track $index) {
                  <li>{{ err }}</li>
                }
              </ul>
            }
          </div>

          <div class="rules-editor__section">
            <h4>Cuando se cumpla...</h4>
            <app-condition-node
              [node]="draftCondition()"
              [depth]="1"
              [refOptions]="refOptions()"
              [resourceOptions]="resourceOptions()"
              [canDelete]="false"
              (nodeChange)="draftCondition.set($event)"
            ></app-condition-node>
          </div>

          <div class="rules-editor__section">
            <app-rule-actions-editor
              [actions]="draftActions()"
              [decisions]="decisions"
              (actionsChange)="draftActions.set($event)"
            ></app-rule-actions-editor>
          </div>

          <div class="rules-editor__footer">
            <button type="button" class="rules-panel__ghost-btn" (click)="runQuickPreview()" [disabled]="!astValidation().valid">
              Probar condición
            </button>
            <div class="rules-editor__footer-right">
              <button type="button" class="rules-panel__ghost-btn" (click)="closeEditor()">Cancelar</button>
              <button
                type="button"
                class="rules-panel__primary-btn"
                [disabled]="saving() || !astValidation().valid || !ruleName().trim()"
                (click)="saveRule()"
              >
                {{ saving() ? 'Guardando...' : (editingRuleId() ? 'Actualizar regla' : 'Guardar regla') }}
              </button>
            </div>
          </div>

          @if (previewResult() !== null) {
            <div class="rules-editor__preview">
              <strong>Resultado prueba (contexto vacío):</strong>
              <span [class.is-true]="previewResult()" [class.is-false]="!previewResult()">
                {{ previewResult() ? 'SE CUMPLE (true)' : 'NO SE CUMPLE (false)' }}
              </span>
              @if (previewTrace()?.error) {
                <span class="rules-editor__preview-err">({{ previewTrace()?.error }})</span>
              }
            </div>
          }
        </div>
      } @else {
        @if (loading()) {
          <p class="rules-panel__empty">Cargando reglas...</p>
        } @else if (rules().length === 0) {
          <div class="rules-panel__empty-box">
            <p>Aún no hay reglas configuradas en esta versión.</p>
          </div>
        } @else {
          <div class="rules-list">
            @for (rule of rules(); track rule.id; let idx = $index) {
              <div class="rule-card" [class.rule-card--inactive]="!rule.is_active">
                <div class="rule-card__head">
                  <div class="rule-card__meta">
                    <span class="rule-card__priority">#{{ rule.priority }}</span>
                    <strong class="rule-card__name">{{ rule.name }}</strong>
                    <span class="rule-card__status">{{ rule.is_active ? 'Activa' : 'Inactiva' }}</span>
                  </div>
                  @if (isDraft) {
                    <div class="rule-card__controls">
                      <button type="button" class="rules-panel__mini-btn" [disabled]="idx === 0" (click)="moveRule(idx, -1)">↑</button>
                      <button type="button" class="rules-panel__mini-btn" [disabled]="idx === rules().length - 1" (click)="moveRule(idx, 1)">↓</button>
                      <button type="button" class="rules-panel__mini-btn" (click)="editRule(rule)">Editar</button>
                      <button type="button" class="rules-panel__mini-btn rules-panel__mini-btn--danger" (click)="deleteRule(rule)">Eliminar</button>
                    </div>
                  }
                </div>
                <p class="rule-card__nl">{{ formatCondition(rule.condition_json) }}</p>
                <div class="rule-card__actions">
                  @for (act of rule.actions; track $index) {
                    <span class="rule-card__badge">{{ formatAction(act) }}</span>
                  }
                </div>
              </div>
            }
          </div>
        }
      }
    </div>
  `,
  styles: [`
    .rules-panel { display: flex; flex-direction: column; gap: 1rem; }
    .rules-panel__toolbar { display: flex; justify-content: space-between; align-items: flex-start; gap: 1rem; flex-wrap: wrap; }
    .rules-panel__title { margin: 0; font-size: 1.05rem; color: #1F4032; }
    .rules-panel__subtitle { margin: 0.2rem 0 0; font-size: 0.85rem; color: #607269; }
    .rules-panel__primary-btn {
      padding: 0.5rem 1rem; border-radius: 8px; border: none; background: #1F4032;
      color: #fff; font-weight: 600; font-size: 0.85rem; cursor: pointer;
    }
    .rules-panel__primary-btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .rules-panel__ghost-btn {
      padding: 0.5rem 0.9rem; border-radius: 8px; border: 1px solid #DCE3DF;
      background: #fff; color: #1F4032; font-weight: 500; font-size: 0.85rem; cursor: pointer;
    }
    .rules-panel__alert {
      padding: 0.65rem 0.9rem; border-radius: 8px; background: #FEF2F2;
      border: 1px solid #FECACA; color: #991B1B; font-size: 0.85rem;
    }
    .rules-editor {
      border: 1px solid #DCE3DF; border-radius: 10px; padding: 1rem; background: #FAFBF9;
      display: flex; flex-direction: column; gap: 1rem;
    }
    .rules-editor__top { display: flex; gap: 1rem; align-items: center; flex-wrap: wrap; }
    .rules-editor__name {
      flex: 1; min-width: 260px; height: 38px; padding: 0 0.75rem;
      border: 1px solid #DCE3DF; border-radius: 8px; font-size: 0.92rem;
    }
    .rules-editor__toggle { display: flex; align-items: center; gap: 0.4rem; font-size: 0.85rem; color: #1F4032; font-weight: 500; }
    .rules-editor__nl-card {
      background: #fff; border: 1px solid #DCE3DF; border-left: 4px solid #A14827;
      border-radius: 8px; padding: 0.75rem 0.9rem;
    }
    .rules-editor__nl-header {
      display: flex; justify-content: space-between; align-items: center;
      font-size: 0.75rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.04em; color: #607269;
    }
    .rules-editor__budget { font-variant-numeric: tabular-nums; color: #1F4032; }
    .rules-editor__budget.is-invalid { color: #B91C1C; }
    .rules-editor__nl-text { margin: 0.45rem 0 0; font-size: 0.92rem; color: #1F4032; line-height: 1.45; }
    .rules-editor__errors { margin: 0.5rem 0 0; padding-left: 1.2rem; color: #B91C1C; font-size: 0.8rem; }
    .rules-editor__section h4 { margin: 0 0 0.5rem; font-size: 0.88rem; color: #1F4032; }
    .rules-editor__footer { display: flex; justify-content: space-between; align-items: center; gap: 0.75rem; flex-wrap: wrap; }
    .rules-editor__footer-right { display: flex; gap: 0.5rem; }
    .rules-editor__preview {
      padding: 0.6rem 0.85rem; border-radius: 8px; background: #fff; border: 1px solid #DCE3DF;
      font-size: 0.84rem; display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap;
    }
    .rules-editor__preview .is-true { color: #15803D; font-weight: 700; }
    .rules-editor__preview .is-false { color: #A14827; font-weight: 700; }
    .rules-editor__preview-err { color: #B91C1C; font-size: 0.8rem; }
    .rules-list { display: flex; flex-direction: column; gap: 0.75rem; }
    .rule-card {
      border: 1px solid #DCE3DF; border-radius: 10px; padding: 0.85rem 1rem; background: #fff;
      display: flex; flex-direction: column; gap: 0.5rem;
    }
    .rule-card--inactive { opacity: 0.65; }
    .rule-card__head { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap; }
    .rule-card__meta { display: flex; align-items: center; gap: 0.5rem; }
    .rule-card__priority {
      font-variant-numeric: tabular-nums; font-size: 0.78rem; font-weight: 700;
      padding: 0.15rem 0.45rem; border-radius: 5px; background: #E7EFEA; color: #1F4032;
    }
    .rule-card__name { color: #1F4032; font-size: 0.94rem; }
    .rule-card__status { font-size: 0.75rem; color: #607269; }
    .rule-card__controls { display: flex; gap: 0.3rem; }
    .rules-panel__mini-btn {
      padding: 0.25rem 0.55rem; border-radius: 6px; border: 1px solid #DCE3DF;
      background: #F4F7F5; color: #1F4032; font-size: 0.76rem; cursor: pointer;
    }
    .rules-panel__mini-btn--danger { color: #B91C1C; background: #FEF2F2; border-color: #FECACA; }
    .rule-card__nl { margin: 0; font-size: 0.86rem; color: #364940; }
    .rule-card__actions { display: flex; gap: 0.4rem; flex-wrap: wrap; }
    .rule-card__badge {
      padding: 0.2rem 0.55rem; border-radius: 999px; background: #FBF3EE;
      border: 1px solid #EBD3C5; color: #A14827; font-size: 0.76rem; font-weight: 500;
    }
    .rules-panel__empty-box {
      padding: 2rem; text-align: center; border: 1px dashed #DCE3DF; border-radius: 10px; color: #607269;
    }
  `],
})
export class RulesPanelComponent implements OnChanges {
  private ruleService = inject(RuleService);

  @Input({ required: true }) versionId!: number;
  @Input() isDraft = true;
  @Input() decisions: ProductDecision[] = [];
  @Input() variables: ProductVariable[] = [];
  @Input() resources: Resource[] = [];

  maxDepth = AST_MAX_DEPTH;
  maxNodes = AST_MAX_NODES;

  rules = signal<ProductRule[]>([]);
  loading = signal(false);
  saving = signal(false);
  errorMsg = signal<string | null>(null);

  editorOpen = signal(false);
  editingRuleId = signal<number | null>(null);
  ruleName = signal('');
  ruleActive = signal(true);
  draftCondition = signal<ConditionNode>(this.createDefaultCondition());
  draftActions = signal<RuleAction[]>([
    { action_type: 'aviso', params_json: { severity: 'info', message: '' }, sort_order: 0 },
  ]);

  previewResult = signal<boolean | null>(null);
  previewTrace = signal<EvaluationTrace | null>(null);

  labels = computed<LabelDictionary>(() => {
    const decs: Record<string, string> = {};
    const decOpts: Record<string, Record<string, string>> = {};
    for (const d of this.decisions) {
      decs[d.key] = d.label;
      if (d.options_json) {
        decOpts[d.key] = {};
        for (const o of d.options_json) decOpts[d.key][o.clave] = o.etiqueta;
      }
    }
    const vars: Record<string, string> = {};
    for (const v of this.variables) vars[v.key] = v.description || `v.${v.key}`;
    const ress: Record<string, string> = {};
    for (const r of this.resources) ress[r.internal_name] = r.name;
    return { decisions: decs, decisionOptions: decOpts, variables: vars, resources: ress };
  });

  refOptions = computed<DropdownOption[]>(() => {
    const opts: DropdownOption[] = [];
    for (const d of this.decisions) {
      opts.push({ value: `d:${d.key}`, label: `d.${d.key} — ${d.label}` });
      if (d.decision_type === 'opciones') {
        opts.push({ value: `d:${d.key}:etiquetas`, label: `d.${d.key}.etiquetas — Etiquetas de ${d.label}` });
      }
    }
    for (const v of this.variables) {
      opts.push({ value: `v:${v.key}`, label: `v.${v.key}${v.description ? ` — ${v.description}` : ''}` });
    }
    for (const r of this.resources) {
      opts.push({ value: `r:${r.internal_name}:disponible`, label: `r.${r.internal_name}.disponible — ${r.name}` });
      if (r.resource_type === 'capacidad') {
        opts.push({ value: `r:${r.internal_name}:libre`, label: `r.${r.internal_name}.libre — ${r.name} (libre)` });
      }
    }
    return opts;
  });

  resourceOptions = computed<DropdownOption[]>(() =>
    this.resources.map((r) => ({ value: r.internal_name, label: `${r.name} (${r.internal_name})` }))
  );

  astValidation = computed(() => validateConditionAst(this.draftCondition()));
  naturalLanguagePreview = computed(() => translateConditionToSpanish(this.draftCondition(), this.labels()));

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['versionId'] && this.versionId) {
      this.loadRules();
    }
  }

  loadRules() {
    this.loading.set(true);
    this.errorMsg.set(null);
    this.ruleService.list(this.versionId).subscribe({
      next: (res) => {
        this.rules.set(res.rules || []);
        this.loading.set(false);
      },
      error: () => {
        this.errorMsg.set('No se pudieron cargar las reglas.');
        this.loading.set(false);
      },
    });
  }

  openNewRule() {
    this.editingRuleId.set(null);
    this.ruleName.set('');
    this.ruleActive.set(true);
    this.draftCondition.set(this.createDefaultCondition());
    this.draftActions.set([
      { action_type: 'aviso', params_json: { severity: 'info', message: '' }, sort_order: 0 },
    ]);
    this.previewResult.set(null);
    this.previewTrace.set(null);
    this.errorMsg.set(null);
    this.editorOpen.set(true);
  }

  editRule(rule: ProductRule) {
    this.editingRuleId.set(rule.id);
    this.ruleName.set(rule.name);
    this.ruleActive.set(rule.is_active);
    this.draftCondition.set(structuredClone(rule.condition_json));
    this.draftActions.set(structuredClone(rule.actions));
    this.previewResult.set(null);
    this.previewTrace.set(null);
    this.errorMsg.set(null);
    this.editorOpen.set(true);
  }

  closeEditor() {
    this.editorOpen.set(false);
  }

  saveRule() {
    if (!this.astValidation().valid || !this.ruleName().trim()) return;
    this.saving.set(true);
    this.errorMsg.set(null);

    const payload = {
      name: this.ruleName().trim(),
      is_active: this.ruleActive(),
      condition_json: this.draftCondition(),
      actions: this.draftActions().map((a, idx) => ({ ...a, sort_order: idx })),
    };

    const id = this.editingRuleId();
    const req$ = id
      ? this.ruleService.update(this.versionId, id, payload)
      : this.ruleService.create(this.versionId, payload);

    req$.subscribe({
      next: () => {
        this.saving.set(false);
        this.editorOpen.set(false);
        this.loadRules();
      },
      error: (err) => {
        this.saving.set(false);
        const errs = err?.error?.errors;
        if (errs && typeof errs === 'object') {
          this.errorMsg.set(Object.values(errs).flat().join(' · '));
        } else {
          this.errorMsg.set(err?.error?.error || 'Error al guardar la regla.');
        }
      },
    });
  }

  deleteRule(rule: ProductRule) {
    this.ruleService.delete(this.versionId, rule.id).subscribe({
      next: () => this.loadRules(),
      error: () => this.errorMsg.set('No se pudo eliminar la regla.'),
    });
  }

  moveRule(index: number, delta: number) {
    const list = [...this.rules()];
    const target = index + delta;
    if (target < 0 || target >= list.length) return;
    [list[index], list[target]] = [list[target], list[index]];
    this.ruleService.reorder(this.versionId, list.map((r) => r.id)).subscribe({
      next: (res) => this.rules.set(res.rules),
      error: () => this.errorMsg.set('No se pudo reordenar.'),
    });
  }

  runQuickPreview() {
    this.ruleService.evaluatePreview(this.versionId, this.draftCondition(), {}).subscribe({
      next: (res) => {
        this.previewResult.set(res.result);
        this.previewTrace.set(res.trace);
      },
      error: (err) => {
        this.errorMsg.set(err?.error?.error || 'Error al probar condición.');
      },
    });
  }

  formatCondition(cond: ConditionNode): string {
    return translateConditionToSpanish(cond, this.labels());
  }

  formatAction(act: RuleAction): string {
    return translateActionToSpanish(act, this.labels());
  }

  private createDefaultCondition(): ConditionNode {
    return {
      type: 'group',
      operator: 'y',
      children: [
        {
          type: 'comparison',
          left: { type: 'ref', namespace: 'd', key: '' },
          operator: '=',
          right: { type: 'literal', value: '' },
        },
      ],
    };
  }
}
