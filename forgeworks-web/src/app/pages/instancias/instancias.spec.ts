import { ComponentFixture, TestBed } from '@angular/core/testing';
import { of } from 'rxjs';
import { vi } from 'vitest';
import { Instancias } from './instancias';
import { FlowService } from '../../core/services/flow.service';

describe('Instancias (W17)', () => {
  let component: Instancias;
  let fixture: ComponentFixture<Instancias>;

  const mockFlowService = {
    listWorkshopInstances: vi.fn().mockReturnValue(
      of({
        instances: [
          {
            id: 101,
            status: 'en_produccion',
            current_node_id: 4,
            estimated_price_cents: 42100,
            estimated_days: 3,
            product_id: 1,
            product_name: 'Mesa de Roble',
            version_number: 1,
            client_id: 2,
            client_name: 'Ana Pérez',
            client_email: 'ana@test.com',
            quote_status: 'aceptada',
            created_at: new Date().toISOString(),
            updated_at: new Date().toISOString()
          }
        ]
      })
    ),
    getInstanceDetail: vi.fn().mockReturnValue(
      of({
        id: 101,
        status: 'en_produccion',
        current_node_id: 4,
        estimated_price_cents: 42100,
        estimated_days: 3,
        context_json: { largo: 2 },
        completed_steps_json: [],
        workshop_id: 1,
        workshop_name: 'Taller Roble',
        product_id: 1,
        product_name: 'Mesa de Roble',
        version_number: 1,
        client: { id: 2, name: 'Ana Pérez', email: 'ana@test.com' },
        quote: null,
        reservations: [],
        production_stages: [
          { name: 'Corte', position: 1, wait_hours_expr: '0', status: 'pendiente', notes: null, updated_at: null }
        ],
        events: [],
        created_at: new Date().toISOString(),
        updated_at: new Date().toISOString()
      })
    ),
    recordProductionEvent: vi.fn().mockReturnValue(of({ event: {}, instance_status: 'completado' }))
  };

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [Instancias],
      providers: [{ provide: FlowService, useValue: mockFlowService }]
    }).compileComponents();

    fixture = TestBed.createComponent(Instancias);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('should create and load workshop instances from the API', () => {
    expect(component).toBeTruthy();
    expect(component.instances().length).toBe(1);
    component.selectInstance(101);
    expect(component.showDrawer()).toBe(true);
    expect(component.selectedDetail()?.product_name).toBe('Mesa de Roble');
  });
});
