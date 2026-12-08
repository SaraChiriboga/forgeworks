import { ComponentFixture, TestBed } from '@angular/core/testing';
import { ActivatedRoute, Router, convertToParamMap } from '@angular/router';
import { of } from 'rxjs';
import { vi } from 'vitest';
import { FlowRunnerComponent } from './flow-runner.component';
import { FlowService, RenderableStep } from '../../core/services/flow.service';

const MOCK_STEP: RenderableStep = {
  instance_id: 42,
  workshop_id: 7,
  workshop_name: 'Taller Roble & Sierra',
  product_id: 10,
  product_name: 'Mesa de comedor a medida',
  product_code: 'MESA1',
  product_version_id: 15,
  version_number: 1,
  status: 'en_curso',
  current_node: {
    id: 101,
    node_type: 'paso',
    title: 'Medidas y acabado',
    step_index: 1,
    total_steps: 3,
    editing_previous: false
  },
  decisions: [
    {
      id: 1,
      key: 'largo',
      label: 'Largo de la mesa',
      decision_type: 'numero',
      unit: 'm',
      required: true,
      required_by_rule: false,
      current_value: 2,
      validation_rules: { min: 1.2, max: 4.0 },
      options: []
    },
    {
      id: 2,
      key: 'acabado',
      label: 'Tipo de acabado',
      decision_type: 'opciones',
      unit: null,
      required: true,
      required_by_rule: false,
      current_value: null,
      validation_rules: null,
      options: [
        {
          clave: 'barniz',
          etiqueta: 'Barniz estándar',
          etiquetas: ['clasico'],
          blocked: false,
          block_reason: null
        },
        {
          clave: 'laca_oro',
          etiqueta: 'Laca con pan de oro',
          etiquetas: ['lujo'],
          blocked: true,
          block_reason: 'No disponible: se agotó el stock de Roble'
        }
      ]
    }
  ],
  steps_progress: [
    { node_id: 101, title: 'Medidas y acabado', node_type: 'paso', status: 'current', clickable: true, invalidation_reason: null },
    { node_id: 102, title: 'Cotización', node_type: 'cotizacion', status: 'upcoming', clickable: false, invalidation_reason: null }
  ],
  invalidated_steps: [
    {
      node_id: 101,
      title: 'Medidas y acabado',
      decision_key: 'acabado',
      reason: 'La opción seleccionada quedó bloqueada tras tu cambio anterior.'
    }
  ],
  discarded_steps: [],
  warnings: ['Este pedido requiere 24h de secado adicional.'],
  estimate: {
    piso_cents: 34600,
    objetivo_cents: 42100,
    rango_bajo_cents: 37900,
    rango_alto_cents: 46300,
    costo_total_cents: 30082,
    adjustments_cents: 0,
    breakdown_visibility: 'detailed',
    desglose: [
      { category: 'material', label: 'Madera de Roble', amount_cents: 10350 },
      { category: 'mano_obra', label: 'Mano de obra (8h)', amount_cents: 14400 }
    ],
    estimated_days: 2,
    total_work_hours: 8,
    total_wait_hours: 24,
    rule_extra_days: 0,
    stages: []
  },
  answers: { largo: 2 },
  evaluated_variables: { area_m2: 2 },
  events_count: 2
};

describe('FlowRunnerComponent', () => {
  let fixture: ComponentFixture<FlowRunnerComponent>;
  let component: FlowRunnerComponent;
  let flowServiceMock: {
    getFlowStep: ReturnType<typeof vi.fn>;
    advanceFlow: ReturnType<typeof vi.fn>;
  };

  beforeEach(async () => {
    flowServiceMock = {
      getFlowStep: vi.fn().mockReturnValue(of(MOCK_STEP)),
      advanceFlow: vi.fn().mockReturnValue(of({
        ...MOCK_STEP,
        status: 'cotizado',
        invalidated_steps: [],
        current_node: {
          id: 102,
          node_type: 'cotizacion',
          title: 'Cotización',
          step_index: 2,
          total_steps: 3,
          editing_previous: false
        }
      }))
    };

    await TestBed.configureTestingModule({
      imports: [FlowRunnerComponent],
      providers: [
        { provide: FlowService, useValue: flowServiceMock },
        { provide: Router, useValue: { navigate: vi.fn() } },
        {
          provide: ActivatedRoute,
          useValue: { snapshot: { paramMap: convertToParamMap({ id: '42' }) } }
        }
      ]
    }).compileComponents();

    fixture = TestBed.createComponent(FlowRunnerComponent);
    component = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('renderiza opciones bloqueadas deshabilitadas con candado y motivo exacto (W4)', () => {
    const el: HTMLElement = fixture.nativeElement;
    const blockedBtn = el.querySelector('.ddf__option--blocked') as HTMLButtonElement;
    expect(blockedBtn).toBeTruthy();
    expect(blockedBtn.disabled).toBe(true);
    expect(blockedBtn.querySelector('.ddf__lock')).toBeTruthy();
    expect(el.textContent).toContain('No disponible: se agotó el stock de Roble');
  });

  it('muestra el banner de paso invalidado cuando el servidor devuelve invalidated_steps', () => {
    const el: HTMLElement = fixture.nativeElement;
    const invBanner = el.querySelector('.fr__banner--invalidated');
    expect(invBanner).toBeTruthy();
    expect(invBanner?.textContent).toContain('La opción seleccionada quedó bloqueada tras tu cambio anterior.');
  });

  it('envía respuestas válidas al servidor y avanza al siguiente paso', () => {
    component.updateAnswer('acabado', 'barniz');
    component.submitStep();
    fixture.detectChanges();

    expect(flowServiceMock.advanceFlow).toHaveBeenCalledWith(42, { largo: 2, acabado: 'barniz' }, undefined);
    expect(component.currentStep()?.current_node?.node_type).toBe('cotizacion');
  });

  it('abre el modal "¿Por qué este precio?" con el desglose calculado por el servidor', () => {
    component.openPriceWhy();
    fixture.detectChanges();

    const modal = fixture.nativeElement.querySelector('.fr__modal');
    expect(modal).toBeTruthy();
    expect(modal.textContent).toContain('Madera de Roble');
    expect(modal.textContent).toContain('$103.50');
  });
});
