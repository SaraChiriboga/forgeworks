import { Injectable, inject } from '@angular/core';
import { HttpClient } from '@angular/common/http';
import { Observable } from 'rxjs';
import { environment } from '../../../environments/environment';

export interface ProductVersion {
  id: number;
  version_number: number;
  status: string;
  sha_hash: string | null;
  created_at: string;
}

export interface Product {
  id: number;
  workshop_id: number;
  name: string;
  code: string;
  category: string;
  description?: string | null;
  base_price_cents: number;
  is_active: boolean;
  status: string;
  versions_count: number;
  versions: ProductVersion[];
  created_at: string;
  updated_at: string;
}

export interface NewProduct {
  name: string;
  code: string;
  category: string;
  description?: string;
  base_price_cents: number;
  is_active?: boolean;
}

export interface DecisionOptionItem {
  clave: string;
  etiqueta: string;
  etiquetas: string[];
}

export interface DecisionValidationRules {
  min?: number | null;
  max?: number | null;
  step?: number | null;
  max_length?: number | null;
  min_lead_days?: number | null;
}

export type DecisionType = 'opciones' | 'numero' | 'texto' | 'fecha';

export interface ProductDecision {
  id: number;
  product_version_id: number;
  key: string;
  label: string;
  decision_type: DecisionType;
  unit?: string | null;
  required: boolean;
  options_json?: DecisionOptionItem[] | null;
  validation_rules?: DecisionValidationRules | null;
  sort_order: number;
  created_at: string;
  updated_at: string;
}

export interface NewProductDecision {
  key: string;
  label: string;
  decision_type: DecisionType;
  unit?: string | null;
  required: boolean;
  options_json?: DecisionOptionItem[] | null;
  validation_rules?: DecisionValidationRules | null;
  sort_order?: number;
}

export interface ProductVariable {
  id: number;
  product_version_id: number;
  key: string;
  expression: string;
  description?: string | null;
  eval_order: number;
  dependencies: string[];
  decision_refs: string[];
  created_at: string;
  updated_at: string;
}

export interface NewProductVariable {
  key: string;
  expression: string;
  description?: string | null;
}

export interface ProductResourceConsumption {
  id: number;
  product_version_id: number;
  resource_id: number;
  resource_name?: string | null;
  resource_type?: string | null;
  resource_unit?: string | null;
  resource_cost_cents?: number | null;
  expression: string;
  description?: string | null;
  dependencies: string[];
  decision_refs: string[];
  created_at: string;
  updated_at: string;
}

export interface NewProductResourceConsumption {
  resource_id: number;
  expression: string;
  description?: string | null;
}

@Injectable({
  providedIn: 'root'
})
export class ProductService {
  private http = inject(HttpClient);
  private apiUrl = environment.apiUrl;

  getProducts(category?: string, includeInactive = false): Observable<Product[]> {
    const queryParts: string[] = [];
    if (category && category.trim() !== '') {
      queryParts.push(`category=${encodeURIComponent(category)}`);
    }
    if (includeInactive) {
      queryParts.push('include_inactive=true');
    }
    const qs = queryParts.length > 0 ? `?${queryParts.join('&')}` : '';
    return this.http.get<Product[]>(`${this.apiUrl}/products${qs}`);
  }

  getProduct(productId: number): Observable<Product> {
    return this.http.get<Product>(`${this.apiUrl}/products/${productId}`);
  }

  createProduct(data: NewProduct): Observable<Product> {
    return this.http.post<Product>(`${this.apiUrl}/products`, { product: data });
  }

  updateProduct(productId: number, data: Partial<NewProduct>): Observable<Product> {
    return this.http.put<Product>(`${this.apiUrl}/products/${productId}`, { product: data });
  }

  deleteProduct(productId: number, hard = false): Observable<{ message: string }> {
    const qs = hard ? '?hard=true' : '';
    return this.http.delete<{ message: string }>(`${this.apiUrl}/products/${productId}${qs}`);
  }

  getDecisions(versionId: number): Observable<ProductDecision[]> {
    return this.http.get<ProductDecision[]>(`${this.apiUrl}/product_versions/${versionId}/decisions`);
  }

  createDecision(versionId: number, data: NewProductDecision): Observable<ProductDecision> {
    return this.http.post<ProductDecision>(`${this.apiUrl}/product_versions/${versionId}/decisions`, {
      product_decision: data
    });
  }

  updateDecision(decisionId: number, data: Partial<NewProductDecision>): Observable<ProductDecision> {
    return this.http.put<ProductDecision>(`${this.apiUrl}/product_decisions/${decisionId}`, {
      product_decision: data
    });
  }

  deleteDecision(decisionId: number): Observable<{ message: string }> {
    return this.http.delete<{ message: string }>(`${this.apiUrl}/product_decisions/${decisionId}`);
  }

  reorderDecisions(versionId: number, orderedIds: number[]): Observable<ProductDecision[]> {
    return this.http.put<ProductDecision[]>(`${this.apiUrl}/product_versions/${versionId}/decisions/reorder`, {
      ordered_ids: orderedIds
    });
  }

  getVariables(versionId: number): Observable<ProductVariable[]> {
    return this.http.get<ProductVariable[]>(`${this.apiUrl}/product_versions/${versionId}/variables`);
  }

  createVariable(versionId: number, data: NewProductVariable): Observable<ProductVariable> {
    return this.http.post<ProductVariable>(`${this.apiUrl}/product_versions/${versionId}/variables`, {
      product_variable: data
    });
  }

  updateVariable(variableId: number, data: Partial<NewProductVariable>): Observable<ProductVariable> {
    return this.http.put<ProductVariable>(`${this.apiUrl}/product_variables/${variableId}`, {
      product_variable: data
    });
  }

  deleteVariable(variableId: number): Observable<{ message: string }> {
    return this.http.delete<{ message: string }>(`${this.apiUrl}/product_variables/${variableId}`);
  }

  getResourceConsumptions(versionId: number): Observable<ProductResourceConsumption[]> {
    return this.http.get<ProductResourceConsumption[]>(`${this.apiUrl}/product_versions/${versionId}/resource_consumptions`);
  }

  createResourceConsumption(versionId: number, data: NewProductResourceConsumption): Observable<ProductResourceConsumption> {
    return this.http.post<ProductResourceConsumption>(`${this.apiUrl}/product_versions/${versionId}/resource_consumptions`, {
      product_resource_consumption: data
    });
  }

  updateResourceConsumption(consumptionId: number, data: Partial<NewProductResourceConsumption>): Observable<ProductResourceConsumption> {
    return this.http.put<ProductResourceConsumption>(`${this.apiUrl}/product_resource_consumptions/${consumptionId}`, {
      product_resource_consumption: data
    });
  }

  deleteResourceConsumption(consumptionId: number): Observable<{ message: string }> {
    return this.http.delete<{ message: string }>(`${this.apiUrl}/product_resource_consumptions/${consumptionId}`);
  }
}
