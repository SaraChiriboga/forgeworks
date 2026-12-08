import { Component, Input, OnChanges, SimpleChanges, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import {
  ProductStudioService,
  GraphNodeData,
  GraphEdgeData,
  GraphNodeType,
  GraphDiagnosticsReport,
} from '../../../../core/services/product-studio.service';
import { ProductDecision } from '../../../../core/services/product.service';
import { DropdownComponent, DropdownOption } from '../../../../shared/components/dropdown/dropdown.component';

@Component({
  selector: 'app-graph-canvas-panel',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent],
  template: `
    <div class="gc-wrap">
      <div class="gc-toolbar">
        <div class="gc-toolbar__group">
          @if (isDraft) {
            <button type="button" class="gc-btn" (click)="addNode('inicio')">+ Inicio</button>
            <button type="button" class="gc-btn" (click)="addNode('paso')">+ Paso</button>
            <button type="button" class="gc-btn" (click)="addNode('bifurcacion')">+ Bifurcación</button>
            <button type="button" class="gc-btn" (click)="addNode('cotizacion')">+ Cotización</button>
            <button type="button" class="gc-btn" (click)="addNode('produccion')">+ Producción</button>
            <button type="button" class="gc-btn" (click)="addNode('fin')">+ Fin</button>
          }
        </div>
        @if (isDraft) {
          <button type="button" class="gc-btn gc-btn--primary" (click)="saveGraph()" [disabled]="saving()">
            {{ saving() ? 'Guardando...' : 'Guardar grafo' }}
          </button>
        }
      </div>

      @if (diagnostics(); as diag) {
        @if (diag.issues.length > 0) {
          <div class="gc-diag-bar">
            @for (iss of diag.issues; track $index) {
              <span class="gc-issue" [class.gc-issue--err]="iss.severity === 'error'">
                {{ iss.severity === 'error' ? '✕' : '!' }} {{ iss.message }}
              </span>
            }
          </div>
        } @else if (nodes().length > 0) {
          <div class="gc-diag-ok">✓ Grafo válido: todos los nodos son alcanzables y tienen salida correcta.</div>
        }
      }

      <div class="gc-body">
        <div class="gc-canvas" (pointermove)="onCanvasPointerMove($event)" (pointerup)="onCanvasPointerUp()">
          <svg class="gc-svg" [attr.width]="canvasWidth()" [attr.height]="canvasHeight()">
            @for (edge of edges(); track $index) {
              @if (getNodeCoords(edge.source_client_id || edge.source_node_id); as src) {
                @if (getNodeCoords(edge.target_client_id || edge.target_node_id); as tgt) {
                  <line
                    [attr.x1]="src.x + 80"
                    [attr.y1]="src.y + 28"
                    [attr.x2]="tgt.x + 80"
                    [attr.y2]="tgt.y + 28"
                    [attr.stroke]="edge.is_default ? '#1F4032' : '#A14827'"
                    stroke-width="2"
                  />
                }
              }
            }
          </svg>

          @for (node of nodes(); track node.client_id) {
            <div
              class="gc-node"
              [class.gc-node--selected]="selectedNodeId() === node.client_id"
              [class.gc-node--err]="hasNodeError(node)"
              [style.left.px]="node.pos_x"
              [style.top.px]="node.pos_y"
              (pointerdown)="onNodePointerDown($event, node)"
              (click)="selectNode(node)"
            >
              <span class="gc-node__type">{{ node.node_type }}</span>
              <strong class="gc-node__title">{{ node.title }}</strong>
            </div>
          }
        </div>

        <aside class="gc-inspector">
          @if (selectedNode(); as node) {
            <h4 class="gc-insp-title">Inspector de Nodo</h4>
            <label class="gc-field">
              <span>Título</span>
              <input type="text" [(ngModel)]="node.title" [disabled]="!isDraft" />
            </label>
            <div class="gc-coords">
              <label class="gc-field">
                <span>X</span>
                <input type="number" [(ngModel)]="node.pos_x" [disabled]="!isDraft" />
              </label>
              <label class="gc-field">
                <span>Y</span>
                <input type="number" [(ngModel)]="node.pos_y" [disabled]="!isDraft" />
              </label>
            </div>

            @if (node.node_type === 'paso' && decisions.length > 0) {
              <div class="gc-field">
                <span>Decisiones en este paso</span>
                @for (dec of decisions; track dec.id) {
                  <label class="gc-check">
                    <input
                      type="checkbox"
                      [checked]="node.decision_ids_json.includes(dec.id)"
                      [disabled]="!isDraft"
                      (change)="toggleDecision(node, dec.id)"
                    />
                    <span><code>d.{{ dec.key }}</code> — {{ dec.label }}</span>
                  </label>
                }
              </div>
            }

            @if (isDraft) {
              <div class="gc-edge-adder">
                <h5>Conectar arista saliente</h5>
                <app-dropdown
                  [options]="targetNodeOptions(node)"
                  [value]="edgeTargetId"
                  placeholder="Seleccionar destino..."
                  (selectionChange)="edgeTargetId = $event"
                ></app-dropdown>
                <input type="text" [(ngModel)]="edgeLabel" placeholder="Etiqueta (opcional)" />
                <label class="gc-check">
                  <input type="checkbox" [(ngModel)]="edgeIsDefault" />
                  <span>Arista por defecto</span>
                </label>
                <button type="button" class="gc-btn gc-btn--primary" (click)="addEdgeFromSelected()" [disabled]="!edgeTargetId">
                  + Conectar
                </button>
              </div>

              <button type="button" class="gc-btn-del" (click)="removeSelectedNode()">Eliminar nodo</button>
            }
          } @else {
            <p class="gc-empty">Selecciona o arrastra un nodo en el lienzo para editar sus propiedades o conectar aristas.</p>
          }

          <div class="gc-edges-list">
            <h5>Aristas ({{ edges().length }})</h5>
            @for (e of edges(); track $index; let i = $index) {
              <div class="gc-edge-item">
                <span class="gc-edge-text">{{ nodeTitle(e.source_client_id || e.source_node_id) }} → {{ nodeTitle(e.target_client_id || e.target_node_id) }}</span>
                <div class="gc-edge-right">
                  @if (e.is_default) { <span class="gc-badge">defecto</span> }
                  @if (isDraft) {
                    <button type="button" class="gc-x" (click)="removeEdge(i)" title="Eliminar arista">✕</button>
                  }
                </div>
              </div>
            }
          </div>
        </aside>
      </div>
    </div>
  `,
  styles: [`
    :host { display: block; width: 100%; box-sizing: border-box; }
    * { box-sizing: border-box; }
    .gc-wrap { display: flex; flex-direction: column; gap: 0.85rem; width: 100%; }
    .gc-toolbar { display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 0.5rem; }
    .gc-toolbar__group { display: flex; gap: 0.4rem; flex-wrap: wrap; }
    .gc-btn { border: 1px solid #DCE3DF; background: #fff; color: #1F4032; border-radius: 8px; padding: 0.45rem 0.75rem; font-size: 0.82rem; font-weight: 600; cursor: pointer; white-space: nowrap; }
    .gc-btn:disabled { opacity: 0.55; cursor: not-allowed; }
    .gc-btn--primary { background: #1F4032; color: #fff; border-color: #1F4032; }
    .gc-diag-bar { display: flex; flex-wrap: wrap; gap: 0.45rem; }
    .gc-issue { padding: 0.35rem 0.65rem; border-radius: 6px; font-size: 0.78rem; background: #FFF5E6; color: #8A5300; border: 1px solid #F3D19E; }
    .gc-issue--err { background: #FDECE8; color: #A14827; border-color: #E8B5A5; }
    .gc-diag-ok { padding: 0.45rem 0.75rem; border-radius: 8px; background: #EAF4EE; color: #1F4032; font-size: 0.82rem; }
    .gc-body { display: grid; grid-template-columns: minmax(0, 1fr) 310px; gap: 1rem; min-height: 460px; width: 100%; }
    @media (max-width: 980px) { .gc-body { grid-template-columns: minmax(0, 1fr); } }
    .gc-canvas { position: relative; background: #FAFBF9; border: 1px solid #DCE3DF; border-radius: 12px; overflow: auto; min-height: 460px; min-width: 0; user-select: none; }
    .gc-svg { position: absolute; top: 0; left: 0; pointer-events: none; }
    .gc-node { position: absolute; width: 160px; padding: 0.55rem 0.7rem; background: #fff; border: 2px solid #DCE3DF; border-radius: 10px; cursor: grab; box-shadow: 0 2px 6px rgba(0,0,0,0.04); }
    .gc-node:active { cursor: grabbing; }
    .gc-node--selected { border-color: #1F4032; box-shadow: 0 0 0 2px rgba(31, 64, 50, 0.14); }
    .gc-node--err { border-color: #A14827; background: #FFF8F6; }
    .gc-node__type { display: block; font-size: 0.68rem; text-transform: uppercase; letter-spacing: 0.04em; color: #5B6E65; }
    .gc-node__title { font-size: 0.84rem; color: #1F4032; display: block; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .gc-inspector { background: #fff; border: 1px solid #DCE3DF; border-radius: 12px; padding: 1rem; display: flex; flex-direction: column; gap: 0.75rem; min-width: 0; overflow: visible; }
    .gc-insp-title, h5 { margin: 0; color: #1F4032; font-size: 0.9rem; }
    .gc-field { display: flex; flex-direction: column; gap: 0.25rem; font-size: 0.8rem; min-width: 0; }
    .gc-field input, .gc-edge-adder input[type="text"] { width: 100%; height: 36px; padding: 0.45rem 0.6rem; border: 1.5px solid #DCE3DF; border-radius: 8px; font-size: 0.82rem; }
    .gc-coords { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
    .gc-check { display: flex; align-items: center; gap: 0.45rem; font-size: 0.8rem; cursor: pointer; }
    .gc-edge-adder { display: flex; flex-direction: column; gap: 0.5rem; padding-top: 0.6rem; border-top: 1px solid #EEF2F0; }
    .gc-btn-del { background: transparent; border: 1px solid #E5B8A8; color: #A14827; border-radius: 8px; padding: 0.45rem; cursor: pointer; font-size: 0.8rem; }
    .gc-edges-list { display: flex; flex-direction: column; gap: 0.35rem; padding-top: 0.6rem; border-top: 1px solid #EEF2F0; }
    .gc-edge-item { display: flex; justify-content: space-between; align-items: center; gap: 0.4rem; font-size: 0.78rem; padding: 0.35rem 0.5rem; background: #FAFBF9; border-radius: 6px; }
    .gc-edge-text { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .gc-edge-right { display: flex; align-items: center; gap: 0.35rem; flex-shrink: 0; }
    .gc-badge { font-size: 0.68rem; background: #EAF4EE; color: #1F4032; padding: 0.1rem 0.35rem; border-radius: 4px; }
    .gc-x { border: none; background: transparent; color: #A14827; cursor: pointer; }
    .gc-empty { font-size: 0.82rem; color: #6E7F77; margin: 0; }
  `],
})
export class GraphCanvasPanelComponent implements OnChanges {
  @Input({ required: true }) versionId!: number;
  @Input() isDraft = true;
  @Input() decisions: ProductDecision[] = [];

  private studio = inject(ProductStudioService);

  nodes = signal<GraphNodeData[]>([]);
  edges = signal<GraphEdgeData[]>([]);
  diagnostics = signal<GraphDiagnosticsReport | null>(null);
  selectedNodeId = signal<string | null>(null);
  saving = signal(false);

  edgeTargetId = '';
  edgeLabel = '';
  edgeIsDefault = true;

  private draggingNode: GraphNodeData | null = null;
  private dragOffsetX = 0;
  private dragOffsetY = 0;

  ngOnChanges(changes: SimpleChanges): void {
    if (changes['versionId'] && this.versionId) {
      this.loadGraph();
    }
  }

  canvasWidth(): number {
    const maxX = this.nodes().reduce((acc, n) => Math.max(acc, n.pos_x + 220), 820);
    return maxX;
  }

  canvasHeight(): number {
    const maxY = this.nodes().reduce((acc, n) => Math.max(acc, n.pos_y + 120), 460);
    return maxY;
  }

  onNodePointerDown(event: PointerEvent, node: GraphNodeData): void {
    this.selectNode(node);
    if (!this.isDraft) return;
    this.draggingNode = node;
    this.dragOffsetX = event.clientX - node.pos_x;
    this.dragOffsetY = event.clientY - node.pos_y;
  }

  onCanvasPointerMove(event: PointerEvent): void {
    if (!this.draggingNode) return;
    this.draggingNode.pos_x = Math.max(10, Math.round(event.clientX - this.dragOffsetX));
    this.draggingNode.pos_y = Math.max(10, Math.round(event.clientY - this.dragOffsetY));
  }

  onCanvasPointerUp(): void {
    this.draggingNode = null;
  }

  loadGraph(): void {
    this.studio.getGraph(this.versionId).subscribe(({ nodes, edges, diagnostics }) => {
      const mappedNodes = nodes.map((n) => ({ ...n, client_id: String(n.id) }));
      const mappedEdges = edges.map((e) => ({
        ...e,
        source_client_id: String(e.source_node_id),
        target_client_id: String(e.target_node_id),
      }));
      this.nodes.set(mappedNodes);
      this.edges.set(mappedEdges);
      this.diagnostics.set(diagnostics);
    });
  }

  selectedNode(): GraphNodeData | undefined {
    return this.nodes().find((n) => n.client_id === this.selectedNodeId());
  }

  selectNode(node: GraphNodeData): void {
    this.selectedNodeId.set(node.client_id || null);
  }

  targetNodeOptions(current: GraphNodeData): DropdownOption[] {
    return this.nodes()
      .filter((other) => other.client_id !== current.client_id)
      .map((other) => ({
        value: other.client_id || String(other.id),
        label: `${other.title} (${other.node_type})`,
      }));
  }

  addNode(type: GraphNodeType): void {
    const count = this.nodes().length;
    const cid = `tmp_${Date.now()}_${count}`;
    const labels: Record<GraphNodeType, string> = {
      inicio: 'Inicio',
      paso: 'Paso de configuración',
      bifurcacion: 'Bifurcación',
      cotizacion: 'Cotización',
      produccion: 'Producción',
      fin: 'Fin / Entrega',
    };
    const newNode: GraphNodeData = {
      client_id: cid,
      node_type: type,
      title: labels[type],
      decision_ids_json: [],
      stage_id: null,
      config_json: {},
      pos_x: 30 + (count % 4) * 185,
      pos_y: 30 + Math.floor(count / 4) * 105,
    };
    this.nodes.update((list) => [...list, newNode]);
    this.selectedNodeId.set(cid);
  }

  toggleDecision(node: GraphNodeData, decId: number): void {
    if (node.decision_ids_json.includes(decId)) {
      node.decision_ids_json = node.decision_ids_json.filter((id) => id !== decId);
    } else {
      node.decision_ids_json = [...node.decision_ids_json, decId];
    }
  }

  addEdgeFromSelected(): void {
    const src = this.selectedNodeId();
    if (!src || !this.edgeTargetId) return;
    this.edges.update((list) => [
      ...list,
      {
        source_client_id: src,
        target_client_id: this.edgeTargetId,
        label: this.edgeLabel.trim() || null,
        condition_json: null,
        priority: 10,
        is_default: this.edgeIsDefault,
      },
    ]);
    this.edgeTargetId = '';
    this.edgeLabel = '';
  }

  removeEdge(index: number): void {
    this.edges.update((list) => list.filter((_, i) => i !== index));
  }

  removeSelectedNode(): void {
    const cid = this.selectedNodeId();
    if (!cid) return;
    this.nodes.update((list) => list.filter((n) => n.client_id !== cid));
    this.edges.update((list) => list.filter((e) => e.source_client_id !== cid && e.target_client_id !== cid));
    this.selectedNodeId.set(null);
  }

  saveGraph(): void {
    this.saving.set(true);
    this.studio.saveGraph(this.versionId, this.nodes(), this.edges()).subscribe({
      next: ({ nodes, edges, diagnostics }) => {
        this.nodes.set(nodes.map((n) => ({ ...n, client_id: String(n.id) })));
        this.edges.set(edges.map((e) => ({ ...e, source_client_id: String(e.source_node_id), target_client_id: String(e.target_node_id) })));
        this.diagnostics.set(diagnostics);
        this.saving.set(false);
      },
      error: () => this.saving.set(false),
    });
  }

  getNodeCoords(idOrCid: string | number | undefined): { x: number; y: number } | null {
    const key = String(idOrCid ?? '');
    const found = this.nodes().find((n) => n.client_id === key || String(n.id) === key);
    return found ? { x: found.pos_x, y: found.pos_y } : null;
  }

  nodeTitle(idOrCid: string | number | undefined): string {
    const key = String(idOrCid ?? '');
    return this.nodes().find((n) => n.client_id === key || String(n.id) === key)?.title || '?';
  }

  hasNodeError(node: GraphNodeData): boolean {
    const diag = this.diagnostics();
    if (!diag || !node.id) return false;
    return diag.dead_end_node_ids.includes(node.id) || diag.incomplete_branch_node_ids.includes(node.id);
  }
}
