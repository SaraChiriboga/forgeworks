import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';
import {
  ConditionNode,
  EvaluationTrace,
  ProductRule,
  RuleAction,
} from '../models/rule-ast.model';

export interface SaveRulePayload {
  name: string;
  priority?: number;
  is_active: boolean;
  condition_json: ConditionNode;
  actions: RuleAction[];
}

export interface EvaluatePreviewResponse {
  result: boolean;
  trace: EvaluationTrace;
}

@Injectable({ providedIn: 'root' })
export class RuleService {
  private http = inject(HttpClient);
  private baseUrl = `${environment.apiUrl}/product_versions`;

  list(versionId: number): Observable<{ rules: ProductRule[] }> {
    return this.http.get<{ rules: ProductRule[] }>(`${this.baseUrl}/${versionId}/rules`);
  }

  create(versionId: number, payload: SaveRulePayload): Observable<{ rule: ProductRule }> {
    return this.http.post<{ rule: ProductRule }>(`${this.baseUrl}/${versionId}/rules`, payload);
  }

  update(versionId: number, ruleId: number, payload: SaveRulePayload): Observable<{ rule: ProductRule }> {
    return this.http.put<{ rule: ProductRule }>(`${this.baseUrl}/${versionId}/rules/${ruleId}`, payload);
  }

  delete(versionId: number, ruleId: number): Observable<{ deleted: boolean }> {
    return this.http.delete<{ deleted: boolean }>(`${this.baseUrl}/${versionId}/rules/${ruleId}`);
  }

  reorder(versionId: number, ruleIds: number[]): Observable<{ rules: ProductRule[] }> {
    return this.http.put<{ rules: ProductRule[] }>(`${this.baseUrl}/${versionId}/rules/reorder`, {
      rule_ids: ruleIds,
    });
  }

  evaluatePreview(
    versionId: number,
    conditionJson: ConditionNode,
    context: Record<string, any>
  ): Observable<EvaluatePreviewResponse> {
    return this.http.post<EvaluatePreviewResponse>(
      `${this.baseUrl}/${versionId}/rules/evaluate_preview`,
      { condition_json: conditionJson, context }
    );
  }
}
