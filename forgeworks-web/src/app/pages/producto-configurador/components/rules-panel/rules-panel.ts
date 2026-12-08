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
    <div class="rp">
      <header class="rp__toolbar">
        <div>
          <span class="rp__title">{{ editorOpen() ? (editingRuleId() ? 'EDITAR REGLA' : 'NUEVA REGLA DE NEGOCIO') : 'REGLAS DE NEGOCIO' }}</span>
          <p class="rp__subtitle">
            @if (editorOpen()) {
              Configura la regla en 3 pasos: dale un nombre, define cuándo aplica y qué acciones dispara.
            } @else {
              Define condiciones y acciones automáticas (recargos, plazos, bloqueos o avisos) ordenadas por prioridad.
            }
          </p>
        </div>
        @if (isDraft && !editorOpen()) {
          <button type="button" class="rp__primary-btn" (click)="openNewRule()">+ Nueva regla</button>
        }
        @if (editorOpen()) {
          <button type="button" class="rp__ghost-btn" (click)="closeEditor()">← Volver al listado</button>
        }
      </header>

      @if (errorMsg()) {
        <div class="rp__alert">{{ errorMsg() }}</div>
      }

      @if (editorOpen()) {
        <div class="re">
          <!-- PASO 1: NOMBRE Y ESTADO -->
          <section class="re__step">
            <div class="re__step-head">
              <span class="re__step-num">1</span>
              <h4 class="re__step-title">Identificación</h4>
            </div>
            <div class="re__top">
              <label class="re__name-field">
                <span>Nombre descriptivo de la regla</span>
                <input
                  class="re__name"
                  type="text"
                  [ngModel]="ruleName()"
                  (ngModelChange)="ruleName.set($event)"
                  placeholder="Ej. Recargo y tiempo extra por acabado manual"
                />
              </label>
              <label class="re__toggle">
                <input
                  type="checkbox"
                  [ngModel]="ruleActive()"
                  (ngModelChange)="ruleActive.set($event)"
                />
                <span>Regla activa</span>
              </label>
            </div>
          </section>

          <hr class="re__divider" />

          <!-- PASO 2: CONDICIÓN -->
          <section class="re__step">
            <div class="re__step-head">
              <span class="re__step-num">2</span>
              <h4 class="re__step-title">SI se cumple esta condición...</h4>
            </div>

            <app-condition-node
              [node]="draftCondition()"
              [depth]="1"
              [refOptions]="refOptions()"
              [resourceOptions]="resourceOptions()"
              [decisionOptionsMap]="decisionOptionsMap()"
              [canDelete]="false"
              (nodeChange)="draftCondition.set($event)"
            ></app-condition-node>
          </section>

          <hr class="re__divider" />

          <!-- PASO 3: ACCIONES -->
          <section class="re__step">
            <div class="re__step-head">
              <span class="re__step-num">3</span>
              <h4 class="re__step-title">ENTONCES ejecutar estas acciones...</h4>
            </div>

            <app-rule-actions-editor
              [actions]="draftActions()"
              [decisions]="decisions"
              (actionsChange)="draftActions.set($event)"
            ></app-rule-actions-editor>
          </section>

          <hr class="re__divider" />

          <!-- RESUMEN EN LENGUAJE NATURAL -->
          <div class="re__summary">
            <div class="re__summary-head">
              <span>Resumen legible de tu regla</span>
              <span class="re__budget" [class.is-invalid]="!astValidation().valid">
                Profundidad {{ astValidation().maxDepth }}/{{ maxDepth }} · Nodos {{ astValidation().nodeCount }}/{{ maxNodes }}
              </span>
            </div>
            <p class="re__summary-text">
              <strong>SI</strong> {{ naturalLanguagePreview() }}
            </p>
            <div class="re__summary-actions">
              <strong>ENTONCES:</strong>
              @for (act of draftActions(); track $index) {
                <span class="re__summary-pill">{{ formatAction(act) }}</span>
              }
            </div>
            @if (astValidation().errors.length > 0) {
              <ul class="re__errors">
                @for (err of astValidation().errors; track $index) {
                  <li>{{ err }}</li>
                }
              </ul>
            }
          </div>

          <div class="re__footer">
            <button type="button" class="rp__ghost-btn" (click)="runQuickPreview()" [disabled]="!astValidation().valid">
              Probar condición
            </button>
            <div class="re__footer-right">
              <button type="button" class="rp__ghost-btn" (click)="closeEditor()">Cancelar</button>
              <button
                type="button"
                class="rp__primary-btn"
                [disabled]="saving() || !astValidation().valid || !ruleName().trim()"
                (click)="saveRule()"
              >
                {{ saving() ? 'Guardando...' : (editingRuleId() ? 'Actualizar regla' : 'Guardar regla') }}
              </button>
            </div>
          </div>

          @if (previewResult() !== null) {
            <div class="re__preview">
              <strong>Prueba con contexto vacío:</strong>
              <span [class.is-true]="previewResult()" [class.is-false]="!previewResult()">
                {{ previewResult() ? 'SE CUMPLE (true)' : 'NO SE CUMPLE (false)' }}
              </span>
              @if (previewTrace()?.error) {
                <span class="re__preview-err">({{ previewTrace()?.error }})</span>
              }
            </div>
          }
        </div>
      } @else {
        @if (loading()) {
          <p class="rp__empty">Cargando reglas...</p>
        } @else if (rules().length === 0) {
          <div class="rp__empty-box">
            <p>Aún no hay reglas configuradas en esta versión.</p>
            @if (isDraft) {
              <button type="button" class="rp__primary-btn" (click)="openNewRule()">+ Crear primera regla</button>
            }
          </div>
        } @else {
          <div class="rp__list">
            @for (rule of rules(); track rule.id; let idx = $index) {
              <div class="rule-row" [class.rule-row--inactive]="!rule.is_active">
                <div class="rule-row__head">
                  <div class="rule-row__meta">
                    <span class="rule-row__priority">#{{ rule.priority }}</span>
                    <strong class="rule-row__name">{{ rule.name }}</strong>
                    <span class="rule-row__status">{{ rule.is_active ? 'Activa' : 'Inactiva' }}</span>
                  </div>
                  @if (isDraft) {
                    <div class="rule-row__controls">
                      <button type="button" class="rp__mini-btn" [disabled]="idx === 0" (click)="moveRule(idx, -1)" title="Subir prioridad">↑</button>
                      <button type="button" class="rp__mini-btn" [disabled]="idx === rules().length - 1" (click)="moveRule(idx, 1)" title="Bajar prioridad">↓</button>
                      <button type="button" class="rp__mini-btn" (click)="editRule(rule)">Editar</button>
                      <button type="button" class="rp__mini-btn rp__mini-btn--danger" (click)="deleteRule(rule)">Eliminar</button>
                    </div>
                  }
                </div>
                <p class="rule-row__nl"><strong>SI</strong> {{ formatCondition(rule.condition_json) }}</p>
                <div class="rule-row__actions">
                  @for (act of rule.actions; track $index) {
                    <span class="rule-row__badge">{{ formatAction(act) }}</span>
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
    :host { display: block; width: 100%; }
    * { box-sizing: border-box; }
    .rp { display: flex; flex-direction: column; gap: 1rem; width: 100%; }
    .rp__toolbar { display: flex; justify-content: space-between; align-items: center; gap: 1rem; flex-wrap: wrap; }
    .rp__title { display: block; font-family: 'Roboto', sans-serif; font-size: 0.8rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #1F4032; }
    .rp__subtitle { margin: 0.2rem 0 0; font-size: 0.78rem; color: #6C7570; }
    .rp__primary-btn {
      height: 34px; padding: 0 0.95rem; border-radius: 6px; border: none; background: #1F4032;
      color: #fff; font-weight: 500; font-size: 0.78rem; cursor: pointer; display: inline-flex; align-items: center;
    }
    .rp__primary-btn:hover:not(:disabled) { background: #163327; }
    .rp__primary-btn:disabled { opacity: 0.5; cursor: not-allowed; }
    .rp__ghost-btn {
      height: 34px; padding: 0 0.85rem; border-radius: 6px; border: 1px solid #D9E0DC;
      background: #fff; color: #1F4032; font-weight: 500; font-size: 0.78rem; cursor: pointer; display: inline-flex; align-items: center;
    }
    .rp__ghost-btn:hover:not(:disabled) { border-color: #1F4032; }
    .rp__alert {
      padding: 0.65rem 0.9rem; border-radius: 8px; background: #FDECE8;
      color: #A14827; font-size: 0.84rem;
    }

    .re { display: flex; flex-direction: column; }
    .re__step { display: flex; flex-direction: column; gap: 0.75rem; }
    .re__step-head { display: flex; align-items: center; gap: 0.55rem; }
    .re__step-num {
      width: 24px; height: 24px; border-radius: 50%; background: #1F4032; color: #fff;
      font-size: 0.78rem; font-weight: 700; display: inline-grid; place-content: center; flex-shrink: 0;
    }
    .re__step-title { margin: 0; font-family: 'Roboto', sans-serif; font-size: 0.74rem; text-transform: uppercase; letter-spacing: 0.05em; color: #1F4032; font-weight: 700; }
    .re__divider { border: none; border-top: 1px solid #E5EBE7; margin: 1.35rem 0; width: 100%; }

    .re__top { display: flex; gap: 1.25rem; align-items: flex-end; flex-wrap: wrap; }
    .re__name-field { display: flex; flex-direction: column; gap: 0.3rem; flex: 1; min-width: 260px; font-size: 0.78rem; color: #2D4037; font-weight: 500; }
    .re__name {
      height: 40px; padding: 0 0.75rem; border: 1.5px solid #DCE3DF; border-radius: 10px;
      font-size: 0.9rem; color: #231F20; background: #fff;
    }
    .re__name:focus { outline: none; border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.12); }
    .re__toggle {
      display: inline-flex; align-items: center; gap: 0.5rem; height: 40px;
      font-size: 0.84rem; color: #1F4032; font-weight: 500; cursor: pointer;
    }

    .re__summary {
      background: #FAF9F5; border-left: 4px solid #A14827; border-radius: 0 10px 10px 0;
      padding: 0.85rem 1rem; display: flex; flex-direction: column; gap: 0.45rem;
    }
    .re__summary-head {
      display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap;
      font-size: 0.72rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.05em; color: #607269;
    }
    .re__budget { font-variant-numeric: tabular-nums; color: #1F4032; }
    .re__budget.is-invalid { color: #A14827; }
    .re__summary-text { margin: 0; font-size: 0.88rem; color: #1F4032; line-height: 1.45; }
    .re__summary-actions { display: flex; align-items: center; gap: 0.4rem; flex-wrap: wrap; font-size: 0.82rem; color: #1F4032; }
    .re__summary-pill {
      padding: 0.2rem 0.6rem; border-radius: 999px; background: #FBEFE9;
      color: #A14827; font-size: 0.76rem; font-weight: 600;
    }
    .re__errors { margin: 0.3rem 0 0; padding-left: 1.15rem; color: #A14827; font-size: 0.8rem; }

    .re__footer { display: flex; justify-content: space-between; align-items: center; gap: 0.75rem; flex-wrap: wrap; margin-top: 1.1rem; }
    .re__footer-right { display: flex; gap: 0.5rem; }
    .re__preview {
      margin-top: 0.75rem; padding: 0.65rem 0.85rem; border-radius: 8px; background: #F4F7F5;
      font-size: 0.82rem; display: flex; gap: 0.5rem; align-items: center; flex-wrap: wrap;
    }
    .re__preview .is-true { color: #1F4032; font-weight: 700; }
    .re__preview .is-false { color: #A14827; font-weight: 700; }
    .re__preview-err { color: #A14827; font-size: 0.78rem; }

    .rp__list { display: flex; flex-direction: column; }
    .rule-row {
      padding: 0.95rem 0.25rem; border-bottom: 1px solid #E5EBE7;
      display: flex; flex-direction: column; gap: 0.45rem;
    }
    .rule-row--inactive { opacity: 0.6; }
    .rule-row__head { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap; }
    .rule-row__meta { display: flex; align-items: center; gap: 0.5rem; }
    .rule-row__priority {
      font-variant-numeric: tabular-nums; font-size: 0.76rem; font-weight: 700;
      padding: 0.15rem 0.5rem; border-radius: 5px; background: #EBF2EE; color: #1F4032;
    }
    .rule-row__name { color: #1F4032; font-size: 0.94rem; }
    .rule-row__status { font-size: 0.74rem; color: #607269; }
    .rule-row__controls { display: flex; gap: 0.35rem; }
    .rp__mini-btn {
      padding: 0.28rem 0.6rem; border-radius: 6px; border: 1px solid #DCE3DF;
      background: #fff; color: #1F4032; font-size: 0.76rem; font-weight: 500; cursor: pointer;
    }
    .rp__mini-btn:hover:not(:disabled) { border-color: #1F4032; background: #F4F7F5; }
    .rp__mini-btn:disabled { opacity: 0.4; cursor: not-allowed; }
    .rp__mini-btn--danger { color: #A14827; border-color: #E8C5B8; }
    .rp__mini-btn--danger:hover { background: #FBEFE9; border-color: #A14827; }
    .rule-row__nl { margin: 0; font-size: 0.85rem; color: #364940; }
    .rule-row__actions { display: flex; gap: 0.4rem; flex-wrap: wrap; }
    .rule-row__badge {
      padding: 0.2rem 0.6rem; border-radius: 999px; background: #FBEFE9;
      color: #A14827; font-size: 0.76rem; font-weight: 500;
    }
    .rp__empty { color: #607269; font-size: 0.85rem; }
    .rp__empty-box {
      padding: 2.25rem 1rem; text-align: center; border-top: 1px solid #E5EBE7; color: #607269;
      display: flex; flex-direction: column; align-items: center; gap: 0.85rem;
    }
    .rp__empty-box p { margin: 0; font-size: 0.88rem; }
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
    { action_type: 'ajustar_precio', params_json: { mode: 'fixed_cents', amount: 0, label: '' }, sort_order: 0 },
  ]);

  previewResult = signal<boolean | null>(null);
  previewTrace = signal<EvaluationTrace | null>(null);

  private inputsTick = signal(0);

  labels = computed<LabelDictionary>(() => {
    this.inputsTick();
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

  decisionOptionsMap = computed<Record<string, DropdownOption[]>>(() => {
    this.inputsTick();
    const map: Record<string, DropdownOption[]> = {};
    for (const d of this.decisions) {
      if (d.decision_type === 'opciones' && d.options_json?.length) {
        map[d.key] = d.options_json.map((o) => ({ value: o.clave, label: o.etiqueta, subtitle: o.clave }));
      }
    }
    return map;
  });

  refOptions = computed<DropdownOption[]>(() => {
    this.inputsTick();
    const opts: DropdownOption[] = [];
    for (const d of this.decisions) {
      opts.push({ value: `d:${d.key}`, label: d.label, subtitle: `Decisión · d.${d.key}` });
      if (d.decision_type === 'opciones') {
        opts.push({ value: `d:${d.key}:etiquetas`, label: `Etiquetas de ${d.label}`, subtitle: `d.${d.key}.etiquetas` });
      }
    }
    for (const v of this.variables) {
      opts.push({ value: `v:${v.key}`, label: v.description || `v.${v.key}`, subtitle: `Variable · v.${v.key}` });
    }
    for (const r of this.resources) {
      opts.push({ value: `r:${r.internal_name}:disponible`, label: `${r.name} (disponible)`, subtitle: `Recurso · r.${r.internal_name}` });
      if (r.resource_type === 'capacidad') {
        opts.push({ value: `r:${r.internal_name}:libre`, label: `${r.name} (libre)`, subtitle: `Capacidad · r.${r.internal_name}` });
      }
    }
    return opts;
  });

  resourceOptions = computed<DropdownOption[]>(() => {
    this.inputsTick();
    return this.resources.map((r) => ({ value: r.internal_name, label: r.name, subtitle: `r.${r.internal_name}` }));
  });

  astValidation = computed(() => validateConditionAst(this.draftCondition()));
  naturalLanguagePreview = computed(() => translateConditionToSpanish(this.draftCondition(), this.labels()));

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['decisions'] || changes['variables'] || changes['resources']) {
      this.inputsTick.update((n) => n + 1);
    }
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
      { action_type: 'ajustar_precio', params_json: { mode: 'fixed_cents', amount: 0, label: '' }, sort_order: 0 },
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
    const firstDec = this.decisions[0]?.key || '';
    return {
      type: 'group',
      operator: 'y',
      children: [
        {
          type: 'comparison',
          left: { type: 'ref', namespace: 'd', key: firstDec },
          operator: '=',
          right: { type: 'literal', value: '' },
        },
      ],
    };
  }
}
