import { Injectable, inject } from '@angular/core';
import { HttpClient, HttpHeaders, HttpParams } from '@angular/common/http';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import { AuthService } from './auth.service';

export interface CatalogProduct {
  id: number;
  workshop_id: number;
  workshop_name: string;
  workshop_category: string;
  workshop_location: string;
  name: string;
  code: string;
  category: string;
  description: string | null;
  published_version_id: number;
  version_number: number;
  published_at: string | null;
  from_price_cents: number;
  estimated_days: number;
  decisions_count: number;
}

export interface FlowSummary {
  id: number;
  workshop_id: number;
  workshop_name: string;
  product_id: number;
  product_name: string;
  product_code: string;
  product_version_id: number;
  version_number: number;
  current_node_id: number | null;
  status: string;
  estimated_price_cents: number;
  estimated_days: number;
  created_at: string;
  updated_at: string;
}

export interface RenderableOption {
  clave: string;
  etiqueta: string;
  etiquetas: string[];
  blocked: boolean;
  block_reason: string | null;
}

export interface RenderableDecision {
  id: number;
  key: string;
  label: string;
  decision_type: 'opciones' | 'numero' | 'texto' | 'fecha' | string;
  unit: string | null;
  required: boolean;
  required_by_rule: boolean;
  current_value: unknown;
  validation_rules: Record<string, unknown> | null;
  options: RenderableOption[];
}

export interface ProgressStep {
  node_id: number;
  title: string;
  node_type: string;
  status: 'completed' | 'current' | 'upcoming' | 'invalidated';
  clickable: boolean;
  invalidation_reason: string | null;
}

export interface CurrentNodeInfo {
  id: number;
  node_type: string;
  title: string;
  step_index: number;
  total_steps: number;
  editing_previous: boolean;
}

export interface InvalidatedStepInfo {
  node_id: number;
  title: string;
  decision_key: string | null;
  reason: string;
}

export interface DiscardedStepInfo {
  node_id: number;
  title: string;
  removed_keys: string[];
  reason: string;
}

export interface BreakdownItem {
  category: string;
  label: string;
  amount_cents: number;
}

export interface StageProjection {
  stage_id: number;
  name: string;
  work_hours: number;
  wait_hours: number;
  daily_capacity_hours: number;
  estimated_days: number;
}

export interface PriceWhyEstimate {
  piso_cents: number;
  objetivo_cents: number;
  rango_bajo_cents: number;
  rango_alto_cents: number;
  costo_total_cents: number;
  adjustments_cents: number;
  breakdown_visibility: 'detailed' | 'summary' | 'hidden' | string;
  desglose: BreakdownItem[];
  estimated_days: number;
  total_work_hours: number;
  total_wait_hours: number;
  rule_extra_days: number;
  stages: StageProjection[];
}

export interface RenderableStep {
  instance_id: number;
  workshop_id: number;
  workshop_name: string;
  product_id: number;
  product_name: string;
  product_code: string;
  product_version_id: number;
  version_number: number;
  status: string;
  current_node: CurrentNodeInfo | null;
  decisions: RenderableDecision[];
  steps_progress: ProgressStep[];
  invalidated_steps: InvalidatedStepInfo[];
  discarded_steps: DiscardedStepInfo[];
  warnings: string[];
  estimate: PriceWhyEstimate;
  answers: Record<string, unknown>;
  evaluated_variables: Record<string, number>;
  events_count: number;
}

export interface FieldValidationError {
  decision_key: string;
  code: string;
  message: string;
}

export interface FlowEventRecord {
  id: number;
  instance_id: number;
  event_type: string;
  from_node_id: number | null;
  to_node_id: number | null;
  payload_json: Record<string, unknown>;
  trace_json: Record<string, unknown>;
  created_at: string;
}

@Injectable({ providedIn: 'root' })
export class FlowService {
  private http = inject(HttpClient);
  private auth = inject(AuthService);
  private apiUrl = environment.apiUrl;

  private headers(): HttpHeaders {
    const token = this.auth.getToken() || '';
    return new HttpHeaders({ Authorization: `Bearer ${token}` });
  }

  getCatalogProducts(filters?: { workshop_id?: number; category?: string; q?: string }): Observable<{ products: CatalogProduct[] }> {
    let params = new HttpParams();
    if (filters?.workshop_id) params = params.set('workshop_id', String(filters.workshop_id));
    if (filters?.category) params = params.set('category', filters.category);
    if (filters?.q) params = params.set('q', filters.q);
    return this.http.get<{ products: CatalogProduct[] }>(`${this.apiUrl}/catalog/products`, {
      headers: this.headers(),
      params
    });
  }

  getWorkshopCatalog(workshopId: number): Observable<{ workshop: Record<string, unknown>; products: CatalogProduct[] }> {
    return this.http.get<{ workshop: Record<string, unknown>; products: CatalogProduct[] }>(
      `${this.apiUrl}/workshops/${workshopId}/catalog`,
      { headers: this.headers() }
    );
  }

  getMyFlows(scope: 'client' | 'workshop' = 'client'): Observable<{ flows: FlowSummary[] }> {
    const params = scope === 'workshop' ? new HttpParams().set('scope', 'workshop') : undefined;
    return this.http.get<{ flows: FlowSummary[] }>(`${this.apiUrl}/flows`, {
      headers: this.headers(),
      params
    });
  }

  startFlow(productId: number): Observable<RenderableStep> {
    return this.http.post<RenderableStep>(
      `${this.apiUrl}/flows`,
      { product_id: productId },
      { headers: this.headers() }
    );
  }

  getFlowStep(instanceId: number, stepNodeId?: number): Observable<RenderableStep> {
    let params = new HttpParams();
    if (stepNodeId !== undefined) {
      params = params.set('step_node_id', String(stepNodeId));
    }
    return this.http.get<RenderableStep>(`${this.apiUrl}/flows/${instanceId}`, {
      headers: this.headers(),
      params
    });
  }

  advanceFlow(
    instanceId: number,
    answers: Record<string, unknown>,
    stepNodeId?: number
  ): Observable<RenderableStep> {
    const body: Record<string, unknown> = { answers };
    if (stepNodeId !== undefined) {
      body['step_node_id'] = stepNodeId;
    }
    return this.http.post<RenderableStep>(
      `${this.apiUrl}/flows/${instanceId}/advance`,
      body,
      { headers: this.headers() }
    );
  }

  getFlowEvents(instanceId: number): Observable<{ events: FlowEventRecord[] }> {
    return this.http.get<{ events: FlowEventRecord[] }>(`${this.apiUrl}/flows/${instanceId}/events`, {
      headers: this.headers()
    });
  }

  respondQuote(
    instanceId: number,
    response: 'accept' | 'adjust' | 'reject',
    reason?: string
  ): Observable<RenderableStep> {
    const body: Record<string, unknown> = { response };
    if (reason) body['reason'] = reason;
    return this.http.post<RenderableStep>(
      `${this.apiUrl}/flows/${instanceId}/quote/respond`,
      body,
      { headers: this.headers() }
    );
  }

  listWorkshopInstances(filters?: { status?: string; product_id?: number }): Observable<{ instances: WorkshopInstanceSummary[] }> {
    let params = new HttpParams();
    if (filters?.status) params = params.set('status', filters.status);
    if (filters?.product_id) params = params.set('product_id', String(filters.product_id));
    return this.http.get<{ instances: WorkshopInstanceSummary[] }>(`${this.apiUrl}/instances`, {
      headers: this.headers(),
      params
    });
  }

  getInstanceDetail(instanceId: number): Observable<InstanceDetail> {
    return this.http.get<InstanceDetail>(`${this.apiUrl}/instances/${instanceId}`, {
      headers: this.headers()
    });
  }

  recordProductionEvent(
    instanceId: number,
    payload: { stage_name: string; stage_status: 'en_progreso' | 'completada'; notes?: string }
  ): Observable<{ event: FlowEventRecord; instance_status: string }> {
    return this.http.post<{ event: FlowEventRecord; instance_status: string }>(
      `${this.apiUrl}/instances/${instanceId}/production_events`,
      payload,
      { headers: this.headers() }
    );
  }
}

export interface WorkshopInstanceSummary {
  id: number;
  status: string;
  current_node_id: number | null;
  estimated_price_cents: number;
  estimated_days: number;
  product_id: number;
  product_name: string;
  version_number: number;
  client_id: number;
  client_name: string;
  client_email: string;
  quote_status: string | null;
  created_at: string;
  updated_at: string;
}

export interface InstanceProductionStage {
  name: string;
  position: number;
  wait_hours_expr: string;
  status: 'pendiente' | 'en_progreso' | 'completada' | string;
  notes: string | null;
  updated_at: string | null;
}

export interface InstanceReservationRecord {
  id: number;
  resource_id: number;
  resource_name: string;
  lot_id: number | null;
  quantity: number;
  status: string;
}

export interface InstanceQuoteRecord {
  id: number;
  total_cost_cents: number;
  floor_cents: number;
  target_cents: number;
  range_low_cents: number;
  range_high_cents: number;
  final_price_cents: number;
  breakdown_json: Record<string, unknown>;
  lead_time_days: number;
  response_status: string;
  rejection_reason: string | null;
  responded_at: string | null;
}

export interface InstanceDetail {
  id: number;
  status: string;
  current_node_id: number | null;
  estimated_price_cents: number;
  estimated_days: number;
  context_json: Record<string, unknown>;
  completed_steps_json: unknown[];
  workshop_id: number;
  workshop_name: string;
  product_id: number;
  product_name: string;
  version_number: number;
  client: { id: number; name: string; email: string };
  quote: InstanceQuoteRecord | null;
  reservations: InstanceReservationRecord[];
  production_stages: InstanceProductionStage[];
  events: FlowEventRecord[];
  created_at: string;
  updated_at: string;
}
