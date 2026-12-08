import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { CommonModule, DatePipe } from '@angular/common';
import { FormsModule } from '@angular/forms';
import {
  FlowService,
  InstanceDetail,
  WorkshopInstanceSummary
} from '../../core/services/flow.service';
import { DropdownComponent, DropdownOption } from '../../shared/components/dropdown/dropdown.component';

type StatusTab = 'todos' | 'en_curso' | 'cotizado' | 'en_produccion' | 'completado' | 'cancelado';
type DrawerTab = 'produccion' | 'traza' | 'reservas';

@Component({
  selector: 'app-instancias',
  standalone: true,
  imports: [CommonModule, FormsModule, DatePipe, DropdownComponent],
  templateUrl: './instancias.html',
  styleUrl: './instancias.scss'
})
export class InstanciasComponent implements OnInit {
  private readonly flowService = inject(FlowService);

  instances = signal<WorkshopInstanceSummary[]>([]);
  selectedDetail = signal<InstanceDetail | null>(null);
  selectedInstanceId = signal<number | null>(null);
  showDrawer = signal(false);
  activeDrawerTab = signal<DrawerTab>('produccion');

  loadingList = signal(true);
  loadingDetail = signal(false);
  recordingStage = signal<string | null>(null);
  errorMessage = signal('');

  searchTerm = signal('');
  selectedStatusTab = signal<StatusTab>('todos');
  selectedProductFilter = signal<string>('');
  expandedTraceEventId = signal<number | null>(null);
  stageNotes: Record<string, string> = {};

  productFilterOptions = computed<DropdownOption[]>(() => {
    const unique = new Map<number, string>();
    for (const item of this.instances()) {
      unique.set(item.product_id, item.product_name);
    }
    const opts: DropdownOption[] = [{ value: '', label: 'Todos los productos' }];
    unique.forEach((name, id) => opts.push({ value: String(id), label: name }));
    return opts;
  });

  statusCounts = computed(() => {
    const all = this.instances();
    return {
      todos: all.length,
      en_curso: all.filter(i => i.status === 'en_curso').length,
      cotizado: all.filter(i => i.status === 'cotizado').length,
      en_produccion: all.filter(i => i.status === 'en_produccion').length,
      completado: all.filter(i => i.status === 'completado').length,
      cancelado: all.filter(i => i.status === 'cancelado').length
    };
  });

  filteredInstances = computed(() => {
    const tab = this.selectedStatusTab();
    const productFilter = this.selectedProductFilter();
    const query = this.searchTerm().trim().toLowerCase();

    return this.instances().filter(item => {
      if (tab !== 'todos' && item.status !== tab) return false;
      if (productFilter && String(item.product_id) !== productFilter) return false;
      if (query) {
        const haystack = `#${item.id} ${item.product_name} ${item.client_name} ${item.client_email} ${item.status}`.toLowerCase();
        if (!haystack.includes(query)) return false;
      }
      return true;
    });
  });

  ngOnInit(): void {
    this.loadInstances();
  }

  loadInstances(): void {
    this.loadingList.set(true);
    this.errorMessage.set('');

    this.flowService.listWorkshopInstances().subscribe({
      next: res => {
        this.instances.set(res.instances || []);
        this.loadingList.set(false);
        const currentId = this.selectedInstanceId();
        if (currentId && this.showDrawer()) {
          this.loadInstanceDetail(currentId);
        }
      },
      error: err => {
        this.errorMessage.set(err?.error?.message || 'No se pudieron cargar las instancias del taller.');
        this.loadingList.set(false);
      }
    });
  }

  setStatusTab(tab: StatusTab): void {
    this.selectedStatusTab.set(tab);
  }

  onProductFilterChange(val: string | number | null): void {
    this.selectedProductFilter.set(val ? String(val) : '');
  }

  selectInstance(instanceId: number): void {
    this.selectedInstanceId.set(instanceId);
    this.showDrawer.set(true);
    this.expandedTraceEventId.set(null);
    this.loadInstanceDetail(instanceId);
  }

  private loadInstanceDetail(instanceId: number): void {
    this.loadingDetail.set(true);
    this.flowService.getInstanceDetail(instanceId).subscribe({
      next: detail => {
        this.selectedDetail.set(detail);
        this.loadingDetail.set(false);
      },
      error: err => {
        this.errorMessage.set(err?.error?.message || 'No se pudo cargar el detalle del encargo.');
        this.loadingDetail.set(false);
      }
    });
  }

  closeDrawer(): void {
    this.showDrawer.set(false);
  }

  recordStage(stageName: string, stageStatus: 'en_progreso' | 'completada'): void {
    const detail = this.selectedDetail();
    if (!detail || this.recordingStage()) return;

    this.recordingStage.set(stageName);
    const notes = (this.stageNotes[stageName] || '').trim() || undefined;

    this.flowService
      .recordProductionEvent(detail.id, {
        stage_name: stageName,
        stage_status: stageStatus,
        notes
      })
      .subscribe({
        next: () => {
          this.stageNotes[stageName] = '';
          this.recordingStage.set(null);
          this.loadInstanceDetail(detail.id);
          this.loadInstances();
        },
        error: err => {
          this.errorMessage.set(err?.error?.message || 'No se pudo registrar el avance de producción.');
          this.recordingStage.set(null);
        }
      });
  }

  toggleTrace(eventId: number): void {
    this.expandedTraceEventId.set(this.expandedTraceEventId() === eventId ? null : eventId);
  }

  statusLabel(status: string): string {
    switch (status) {
      case 'en_curso': return 'En curso';
      case 'cotizado': return 'Cotizado';
      case 'en_produccion': return 'En producción';
      case 'completado': return 'Completado';
      case 'cancelado': return 'Cancelado';
      case 'en_progreso': return 'En progreso';
      case 'completada': return 'Completada';
      case 'pendiente': return 'Pendiente';
      default: return status;
    }
  }

  formatCents(cents: number): string {
    return `$${(cents / 100).toFixed(2)}`;
  }

  formatJson(obj: unknown): string {
    try {
      return JSON.stringify(obj, null, 2);
    } catch {
      return String(obj);
    }
  }
}

export { InstanciasComponent as Instancias };
