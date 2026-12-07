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
}
