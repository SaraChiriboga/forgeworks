import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { provideRouter, ActivatedRoute } from '@angular/router';
import { ProductoConfigurador } from './producto-configurador';
import { environment } from '../../../environments/environment';

describe('ProductoConfigurador', () => {
  let component: ProductoConfigurador;
  let fixture: ComponentFixture<ProductoConfigurador>;
  let httpTesting: HttpTestingController;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [ProductoConfigurador],
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        provideRouter([]),
        {
          provide: ActivatedRoute,
          useValue: { snapshot: { paramMap: { get: () => '1' } } }
        }
      ]
    }).compileComponents();

    httpTesting = TestBed.inject(HttpTestingController);
    fixture = TestBed.createComponent(ProductoConfigurador);
    component = fixture.componentInstance;
    fixture.detectChanges();

    const prodReq = httpTesting.expectOne(`${environment.apiUrl}/products/1`);
    prodReq.flush({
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
    });

    const resReq = httpTesting.expectOne(`${environment.apiUrl}/resources`);
    resReq.flush([]);

    const decReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/decisions`);
    decReq.flush([]);

    const varReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/variables`);
    varReq.flush([
      {
        id: 1,
        product_version_id: 10,
        key: 'area',
        expression: 'd.largo * d.ancho',
        description: 'Área de superficie',
        eval_order: 0,
        dependencies: [],
        decision_refs: ['largo', 'ancho'],
        created_at: '2026-12-07T00:00:00Z',
        updated_at: '2026-12-07T00:00:00Z'
      }
    ]);

    const consReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/10/resource_consumptions`);
    consReq.flush([]);

    await fixture.whenStable();
  });

  afterEach(() => {
    httpTesting.verify();
  });

  it('debe cargar el producto, su version borrador, decisiones y variables con orden topologico', () => {
    expect(component).toBeTruthy();
    expect(component.product()?.code).toBe('MESA-01');
    expect(component.canEdit()).toBe(true);
    expect(component.variables().length).toBe(1);
    expect(component.variables()[0].eval_order).toBe(0);
  });
});
