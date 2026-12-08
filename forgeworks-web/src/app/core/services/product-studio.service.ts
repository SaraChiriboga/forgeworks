import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import { ConditionNode } from '../models/rule-ast.model';

export interface CostModelData {
  id: number | null;
  product_version_id: number;
  components_json: {
    fixed_cost_cents?: number;
    labor_rate_cents_per_hour?: number;
    indirect_cost_bp?: number;
    extra_components?: Array<{ name: string; amount_cents: number }>;
  };
  margin_min_bp: number;
  margin_target_bp: number;
  craft_premium_cents: number;
  range_band_bp: number;
  rounding_step_cents: number;
  breakdown_visibility: 'hidden' | 'summary' | 'detailed';
}

export interface ProductionStageData {
  id: number;
  product_version_id: number;
  capacity_resource_id: number | null;
  name: string;
  hours_expr: string;
  wait_hours_expr: string;
  sort_order: number;
}

export type GraphNodeType = 'inicio' | 'paso' | 'bifurcacion' | 'cotizacion' | 'produccion' | 'fin';

export interface GraphNodeData {
  id?: number;
  client_id?: string;
  node_type: GraphNodeType;
  title: string;
  decision_ids_json: number[];
  stage_id: number | null;
  config_json: Record<string, unknown>;
  pos_x: number;
  pos_y: number;
}

export interface GraphEdgeData {
  id?: number;
  source_node_id?: number;
  target_node_id?: number;
  source_client_id?: string;
  target_client_id?: string;
  label: string | null;
  condition_json: ConditionNode | null;
  priority: number;
  is_default: boolean;
}

export interface GraphDiagnosticIssue {
  severity: 'error' | 'warning';
  code: string;
  message: string;
  node_id: number | null;
}

export interface GraphDiagnosticsReport {
  unreachable_node_ids: number[];
  dead_end_node_ids: number[];
  incomplete_branch_node_ids: number[];
  dependencies: Record<string, string[]>;
  issues: GraphDiagnosticIssue[];
}

export interface SimulationResult {
  visited_path: Array<{
    node_id: number;
    node_type: string;
    title: string;
    edge_taken_id: number | null;
    edge_label: string | null;
  }>;
  evaluated_variables: Record<string, number>;
  evaluated_consumptions: Record<string, number>;
  resource_availability: Record<string, number>;
  blocked_options: Array<Record<string, unknown>>;
  required_decisions: string[];
  warnings: string[];
  forced_routes: string[];
  rule_report: {
    results: Array<{
      rule_id: number;
      rule_name: string;
      priority: number;
      matched: boolean;
      trace: unknown;
    }>;
    triggered_actions: Array<{
      rule_id: number;
      rule_name: string;
      action_type: string;
      params_json: Record<string, unknown>;
    }>;
  };
  cost: {
    costo_total_cents: number;
    piso_cents: number;
    objetivo_cents: number;
    rango_bajo_cents: number;
    rango_alto_cents: number;
    adjustments_cents: number;
    breakdown_visibility: string;
    desglose: Array<{ category: string; label: string; amount_cents: number }>;
  };
  lead_time: {
    total_work_hours: number;
    total_wait_hours: number;
    rule_extra_days: number;
    estimated_days: number;
    stages: Array<{
      stage_id: number;
      name: string;
      work_hours: number;
      wait_hours: number;
      daily_capacity_hours: number;
      estimated_days: number;
    }>;
  };
  errors: string[];
}

export interface SweepReport {
  total_combinations: number;
  reached_end_count: number;
  error_cases_count: number;
  covered_node_ids: number[];
  total_nodes: number;
  cases: Array<{
    inputs: Record<string, unknown>;
    reached_end: boolean;
    visited_node_ids: number[];
    objetivo_cents: number;
    estimated_days: number;
    warnings_count: number;
    errors: string[];
  }>;
}

export interface ValidationReport {
  valid: boolean;
  errors: Array<{ severity: string; code: string; section: string; message: string }>;
  warnings: Array<{ severity: string; code: string; section: string; message: string }>;
}

export interface PublishResult {
  published: boolean;
  version_id: number;
  version_number: number;
  sha_hash: string | null;
  published_at: string | null;
  validation: ValidationReport;
}

export interface TestCaseData {
  id: number;
  product_version_id: number;
  name: string;
  inputs_json: Record<string, unknown>;
  resource_overrides_json: Record<string, number>;
}

@Injectable({ providedIn: 'root' })
export class ProductStudioService {
  private http = inject(HttpClient);
  private apiUrl = environment.apiUrl;

  getCostModel(versionId: number): Observable<{ cost_model: CostModelData }> {
    return this.http.get<{ cost_model: CostModelData }>(`${this.apiUrl}/product_versions/${versionId}/cost_model`);
  }

  saveCostModel(versionId: number, payload: Partial<CostModelData>): Observable<{ cost_model: CostModelData }> {
    return this.http.put<{ cost_model: CostModelData }>(`${this.apiUrl}/product_versions/${versionId}/cost_model`, payload);
  }

  getStages(versionId: number): Observable<{ production_stages: ProductionStageData[] }> {
    return this.http.get<{ production_stages: ProductionStageData[] }>(`${this.apiUrl}/product_versions/${versionId}/production_stages`);
  }

  createStage(versionId: number, payload: Partial<ProductionStageData>): Observable<{ production_stage: ProductionStageData }> {
    return this.http.post<{ production_stage: ProductionStageData }>(`${this.apiUrl}/product_versions/${versionId}/production_stages`, payload);
  }

  updateStage(stageId: number, payload: Partial<ProductionStageData>): Observable<{ production_stage: ProductionStageData }> {
    return this.http.put<{ production_stage: ProductionStageData }>(`${this.apiUrl}/production_stages/${stageId}`, payload);
  }

  deleteStage(stageId: number): Observable<{ deleted: boolean }> {
    return this.http.delete<{ deleted: boolean }>(`${this.apiUrl}/production_stages/${stageId}`);
  }

  getGraph(versionId: number): Observable<{ nodes: GraphNodeData[]; edges: GraphEdgeData[]; diagnostics: GraphDiagnosticsReport }> {
    return this.http.get<{ nodes: GraphNodeData[]; edges: GraphEdgeData[]; diagnostics: GraphDiagnosticsReport }>(`${this.apiUrl}/product_versions/${versionId}/graph`);
  }

  saveGraph(versionId: number, nodes: GraphNodeData[], edges: GraphEdgeData[]): Observable<{ nodes: GraphNodeData[]; edges: GraphEdgeData[]; diagnostics: GraphDiagnosticsReport }> {
    return this.http.put<{ nodes: GraphNodeData[]; edges: GraphEdgeData[]; diagnostics: GraphDiagnosticsReport }>(`${this.apiUrl}/product_versions/${versionId}/graph`, { nodes, edges });
  }

  simulate(versionId: number, inputs: Record<string, unknown>, resourceOverrides: Record<string, number>): Observable<SimulationResult> {
    return this.http.post<SimulationResult>(`${this.apiUrl}/product_versions/${versionId}/simulate`, {
      inputs,
      resource_overrides: resourceOverrides,
    });
  }

  sweep(versionId: number, inputs: Record<string, unknown>, resourceOverrides: Record<string, number>): Observable<SweepReport> {
    return this.http.post<SweepReport>(`${this.apiUrl}/product_versions/${versionId}/sweep`, {
      inputs,
      resource_overrides: resourceOverrides,
    });
  }

  getTestCases(versionId: number): Observable<{ test_cases: TestCaseData[] }> {
    return this.http.get<{ test_cases: TestCaseData[] }>(`${this.apiUrl}/product_versions/${versionId}/test_cases`);
  }

  createTestCase(versionId: number, name: string, inputs: Record<string, unknown>, overrides: Record<string, number>): Observable<{ test_case: TestCaseData }> {
    return this.http.post<{ test_case: TestCaseData }>(`${this.apiUrl}/product_versions/${versionId}/test_cases`, {
      name,
      inputs_json: inputs,
      resource_overrides_json: overrides,
    });
  }

  deleteTestCase(id: number): Observable<{ deleted: boolean }> {
    return this.http.delete<{ deleted: boolean }>(`${this.apiUrl}/test_cases/${id}`);
  }

  validateVersion(versionId: number): Observable<ValidationReport> {
    return this.http.get<ValidationReport>(`${this.apiUrl}/product_versions/${versionId}/validate`);
  }

  publishVersion(versionId: number): Observable<PublishResult> {
    return this.http.post<PublishResult>(`${this.apiUrl}/product_versions/${versionId}/publish`, {});
  }

  cloneVersion(productId: number, sourceVersionId?: number): Observable<{ version: { id: number; version_number: number; status: string } }> {
    return this.http.post<{ version: { id: number; version_number: number; status: string } }>(`${this.apiUrl}/products/${productId}/versions/clone`, {
      source_version_id: sourceVersionId,
    });
  }
}
