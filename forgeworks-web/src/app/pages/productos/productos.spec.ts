import { ComponentFixture, TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { provideRouter } from '@angular/router';
import { Productos } from './productos';
import { Product } from '../../core/services/product.service';
import { environment } from '../../../environments/environment';

describe('Productos', () => {
  let component: Productos;
  let fixture: ComponentFixture<Productos>;
  let httpTesting: HttpTestingController;

  const mockProducts: Product[] = [
    {
      id: 1,
      workshop_id: 1,
      name: 'Mesa de Roble',
      code: 'MESA-01',
      category: 'Mobiliario',
      description: 'Mesa configurable',
      base_price_cents: 34000,
      is_active: true,
      status: 'draft',
      versions_count: 1,
      versions: [
        { id: 10, version_number: 1, status: 'draft', sha_hash: null, created_at: '2026-12-07T00:00:00Z' }
      ],
      created_at: '2026-12-07T00:00:00Z',
      updated_at: '2026-12-07T00:00:00Z'
    },
    {
      id: 2,
      workshop_id: 1,
      name: 'Ramo Silvestre',
      code: 'RAMO-02',
      category: 'Floristería',
      description: 'Ramo de temporada',
      base_price_cents: 4500,
      is_active: true,
      status: 'published',
      versions_count: 2,
      versions: [
        { id: 11, version_number: 2, status: 'published', sha_hash: 'abcdef123456', created_at: '2026-12-07T00:00:00Z' }
      ],
      created_at: '2026-12-07T00:00:00Z',
      updated_at: '2026-12-07T00:00:00Z'
    }
  ];

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [Productos],
      providers: [provideHttpClient(), provideHttpClientTesting(), provideRouter([])]
    }).compileComponents();

    httpTesting = TestBed.inject(HttpTestingController);
    fixture = TestBed.createComponent(Productos);
    component = fixture.componentInstance;
    fixture.detectChanges();

    const req = httpTesting.expectOne(`${environment.apiUrl}/products?include_inactive=true`);
    req.flush(mockProducts);
    await fixture.whenStable();
  });

  afterEach(() => {
    httpTesting.verify();
  });

  it('debe crearse y cargar los productos desde la API', () => {
    expect(component).toBeTruthy();
    expect(component.products().length).toBe(2);
  });

  it('debe seleccionar un producto y abrir la ficha lateral', () => {
    component.selectProduct(mockProducts[1], true);
    const decReq = httpTesting.expectOne(`${environment.apiUrl}/product_versions/11/decisions`);
    decReq.flush([]);
    expect(component.selectedProduct()?.id).toBe(2);
    expect(component.showInspectorDrawer()).toBe(true);
  });

  it('debe filtrar productos por estado y busqueda', () => {
    component.setStatusTab('published');
    expect(component.filteredProducts().length).toBe(1);
    expect(component.filteredProducts()[0].code).toBe('RAMO-02');

    component.setStatusTab('todos');
    component.searchTerm.set('mesa');
    expect(component.filteredProducts().length).toBe(1);
    expect(component.filteredProducts()[0].code).toBe('MESA-01');
  });
});
