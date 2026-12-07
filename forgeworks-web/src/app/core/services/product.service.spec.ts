import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { firstValueFrom } from 'rxjs';
import { ProductService, Product } from './product.service';
import { environment } from '../../../environments/environment';

describe('ProductService', () => {
  let service: ProductService;
  let httpTesting: HttpTestingController;

  const mockProduct: Product = {
    id: 1,
    workshop_id: 1,
    name: 'Mesa de Roble',
    code: 'MESA-01',
    category: 'Mobiliario',
    description: 'Mesa a medida',
    base_price_cents: 25000,
    is_active: true,
    status: 'draft',
    versions_count: 1,
    versions: [
      { id: 10, version_number: 1, status: 'draft', sha_hash: null, created_at: '2026-12-07T00:00:00Z' }
    ],
    created_at: '2026-12-07T00:00:00Z',
    updated_at: '2026-12-07T00:00:00Z'
  };

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        ProductService
      ]
    });
    service = TestBed.inject(ProductService);
    httpTesting = TestBed.inject(HttpTestingController);
  });

  afterEach(() => {
    httpTesting.verify();
  });

  it('should be created', () => {
    expect(service).toBeTruthy();
  });

  it('should fetch products and support category filter', async () => {
    const promise = firstValueFrom(service.getProducts('Mobiliario'));

    const req = httpTesting.expectOne(`${environment.apiUrl}/products?category=Mobiliario`);
    expect(req.request.method).toBe('GET');
    req.flush([mockProduct]);

    const products = await promise;
    expect(products.length).toBe(1);
    expect(products[0].code).toBe('MESA-01');
  });

  it('should create a product wrapping payload under product key', async () => {
    const payload = {
      name: 'Mesa de Roble',
      code: 'MESA-01',
      category: 'Mobiliario',
      base_price_cents: 25000
    };
    const promise = firstValueFrom(service.createProduct(payload));

    const req = httpTesting.expectOne(`${environment.apiUrl}/products`);
    expect(req.request.method).toBe('POST');
    expect(req.request.body).toEqual({ product: payload });
    req.flush(mockProduct);

    const created = await promise;
    expect(created.status).toBe('draft');
    expect(created.versions_count).toBe(1);
  });

  it('should update and delete a product', async () => {
    const updatePromise = firstValueFrom(service.updateProduct(1, { name: 'Mesa Ébano' }));
    const putReq = httpTesting.expectOne(`${environment.apiUrl}/products/1`);
    expect(putReq.request.method).toBe('PUT');
    expect(putReq.request.body).toEqual({ product: { name: 'Mesa Ébano' } });
    putReq.flush({ ...mockProduct, name: 'Mesa Ébano' });

    const updated = await updatePromise;
    expect(updated.name).toBe('Mesa Ébano');

    const deletePromise = firstValueFrom(service.deleteProduct(1));
    const delReq = httpTesting.expectOne(`${environment.apiUrl}/products/1`);
    expect(delReq.request.method).toBe('DELETE');
    delReq.flush({ message: 'producto desactivado correctamente' });

    const deleted = await deletePromise;
    expect(deleted.message).toContain('desactivado');
  });

  it('should manage product decisions CRUD and reorder', async () => {
    const listPromise = firstValueFrom(service.getDecisions(10));
    const getReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/decisions`);
    expect(getReq.request.method).toBe('GET');
    getReq.flush([]);
    expect(await listPromise).toEqual([]);

    const createPromise = firstValueFrom(service.createDecision(10, {
      key: 'acabado',
      label: 'Tipo de acabado',
      decision_type: 'opciones',
      required: true,
      options_json: [{ clave: 'manual', etiqueta: 'Manual', etiquetas: ['artesanal'] }]
    }));
    const postReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/decisions`);
    expect(postReq.request.method).toBe('POST');
    expect(postReq.request.body.product_decision.key).toBe('acabado');
    postReq.flush({ id: 5, product_version_id: 10, key: 'acabado', label: 'Tipo de acabado', decision_type: 'opciones', required: true, sort_order: 0 });
    expect((await createPromise).id).toBe(5);

    const reorderPromise = firstValueFrom(service.reorderDecisions(10, [6, 5]));
    const putReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/decisions/reorder`);
    expect(putReq.request.method).toBe('PUT');
    expect(putReq.request.body).toEqual({ ordered_ids: [6, 5] });
    putReq.flush([]);
    await reorderPromise;
  });

  it('should manage derived variables and resource consumptions CRUD', async () => {
    const varPromise = firstValueFrom(service.createVariable(10, {
      key: 'area',
      expression: 'd.largo * d.ancho',
      description: 'Área de superficie'
    }));
    const varReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/variables`);
    expect(varReq.request.method).toBe('POST');
    expect(varReq.request.body.product_variable.key).toBe('area');
    varReq.flush({ id: 2, product_version_id: 10, key: 'area', expression: 'd.largo * d.ancho', eval_order: 0, dependencies: [], decision_refs: ['largo', 'ancho'] });
    expect((await varPromise).eval_order).toBe(0);

    const consPromise = firstValueFrom(service.createResourceConsumption(10, {
      resource_id: 9,
      expression: 'v.area * 1.15',
      description: 'Tablero principal'
    }));
    const consReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/resource_consumptions`);
    expect(consReq.request.method).toBe('POST');
    expect(consReq.request.body.product_resource_consumption.resource_id).toBe(9);
    consReq.flush({ id: 3, product_version_id: 10, resource_id: 9, expression: 'v.area * 1.15', dependencies: ['area'], decision_refs: [] });
    expect((await consPromise).id).toBe(3);
  });
});
