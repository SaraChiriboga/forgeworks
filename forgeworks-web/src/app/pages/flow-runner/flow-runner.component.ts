import { Component, OnDestroy, OnInit, computed, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { ActivatedRoute, Router } from '@angular/router';
import { Subscription } from 'rxjs';
import {
  FieldValidationError,
  FlowService,
  InstanceDetail,
  ProgressStep,
  RenderableStep
} from '../../core/services/flow.service';
import { FlowEventsService } from '../../core/services/flow-events.service';
import { DynamicDecisionFieldComponent } from './components/dynamic-decision-field/dynamic-decision-field.component';

@Component({
  selector: 'app-flow-runner',
  standalone: true,
  imports: [CommonModule, DynamicDecisionFieldComponent],
  templateUrl: './flow-runner.component.html',
  styleUrls: ['./flow-runner.component.scss']
})
export class FlowRunnerComponent implements OnInit, OnDestroy {
  private route = inject(ActivatedRoute);
  private router = inject(Router);
  private flowService = inject(FlowService);
  private flowEvents = inject(FlowEventsService);
  private sseSub: Subscription | null = null;

  instanceId = signal<number>(0);
  currentStep = signal<RenderableStep | null>(null);
  instanceDetail = signal<InstanceDetail | null>(null);
  draftAnswers = signal<Record<string, unknown>>({});

  loading = signal(true);
  submitting = signal(false);
  errorMessage = signal('');
  fieldErrors = signal<Record<string, string>>({});
  showPriceWhyModal = signal(false);
  showQuoteBreakdown = signal(true);
  showRejectModal = signal(false);
  selectedRejectReason = signal<'precio_alto' | 'plazo_largo' | 'otro'>('precio_alto');
  showJourneyModal = signal(false);
  rerouteAlert = signal<{
    cause: string;
    before: { price_cents?: number; days?: number; node_title?: string };
    after: { price_cents?: number; days?: number; node_title?: string; warnings?: string[] };
  } | null>(null);
  darkMode = signal(false);

  answerEntries = computed(() => {
    const step = this.currentStep();
    if (!step) return [];
    return Object.entries(step.answers || {}).map(([key, value]) => ({
      key,
      value: String(value)
    }));
  });

  ngOnInit(): void {
    const savedTheme = localStorage.getItem('fw_client_theme');
    if (savedTheme === 'dark') this.darkMode.set(true);

    const idParam = Number(this.route.snapshot.paramMap.get('id'));
    if (!idParam || Number.isNaN(idParam)) {
      this.errorMessage.set('Identificador de encargo inválido.');
      this.loading.set(false);
      return;
    }

    this.instanceId.set(idParam);
    this.loadStep();
    this.connectSse(idParam);
  }

  ngOnDestroy(): void {
    this.sseSub?.unsubscribe();
  }

  private connectSse(id: number): void {
    this.sseSub?.unsubscribe();
    this.sseSub = this.flowEvents.connect(id).subscribe({
      next: ev => {
        if (ev.event === 'reencaminado') {
          this.rerouteAlert.set({
            cause: ev.data?.cause || 'cambio_en_taller',
            before: ev.data?.before || {},
            after: ev.data?.after || {}
          });
          this.loadStep();
        } else if (ev.event === 'avance_produccion') {
          this.loadInstanceDetail();
          if (ev.data?.instance_status === 'completado') {
            this.loadStep();
          }
        }
      }
    });
  }

  loadInstanceDetail(): void {
    const id = this.instanceId();
    if (!id) return;
    this.flowService.getInstanceDetail(id).subscribe({
      next: detail => this.instanceDetail.set(detail),
      error: () => {}
    });
  }

  loadStep(stepNodeId?: number): void {
    this.loading.set(true);
    this.errorMessage.set('');
    this.fieldErrors.set({});

    this.flowService.getFlowStep(this.instanceId(), stepNodeId).subscribe({
      next: step => {
        this.applyStep(step);
        this.loading.set(false);
      },
      error: err => {
        this.errorMessage.set(err?.error?.message || 'No se pudo cargar el encargo.');
        this.loading.set(false);
      }
    });
  }

  private applyStep(step: RenderableStep): void {
    this.currentStep.set(step);
    const nextDraft: Record<string, unknown> = {};
    for (const dec of step.decisions) {
      if (dec.current_value !== undefined && dec.current_value !== null) {
        nextDraft[dec.key] = dec.current_value;
      } else if (step.answers && step.answers[dec.key] !== undefined) {
        nextDraft[dec.key] = step.answers[dec.key];
      }
    }
    this.draftAnswers.set(nextDraft);
    if (
      step.status === 'en_produccion' ||
      step.status === 'completado' ||
      step.current_node?.node_type === 'produccion'
    ) {
      this.loadInstanceDetail();
    }
  }

  respondQuote(response: 'accept' | 'adjust' | 'reject'): void {
    const step = this.currentStep();
    if (!step || this.submitting()) return;

    this.submitting.set(true);
    this.errorMessage.set('');
    const reason = response === 'reject' ? this.selectedRejectReason() : undefined;

    this.flowService.respondQuote(step.instance_id, response, reason).subscribe({
      next: nextStep => {
        this.showRejectModal.set(false);
        this.applyStep(nextStep);
        this.submitting.set(false);
      },
      error: err => {
        this.submitting.set(false);
        this.errorMessage.set(err?.error?.message || 'No se pudo procesar tu respuesta a la cotización.');
      }
    });
  }

  dismissRerouteAlert(): void {
    this.rerouteAlert.set(null);
  }

  updateAnswer(key: string, value: unknown): void {
    this.draftAnswers.update(curr => ({ ...curr, [key]: value }));
    if (this.fieldErrors()[key]) {
      this.fieldErrors.update(errs => {
        const copy = { ...errs };
        delete copy[key];
        return copy;
      });
    }
  }

  goToStep(stepItem: ProgressStep): void {
    if (!stepItem.clickable || this.submitting()) return;
    this.loadStep(stepItem.node_id);
  }

  submitStep(): void {
    const step = this.currentStep();
    if (!step || !step.current_node || this.submitting()) return;

    this.submitting.set(true);
    this.errorMessage.set('');
    this.fieldErrors.set({});

    const nodeId = step.current_node.editing_previous ? step.current_node.id : undefined;

    this.flowService.advanceFlow(step.instance_id, this.draftAnswers(), nodeId).subscribe({
      next: nextStep => {
        this.applyStep(nextStep);
        this.submitting.set(false);
      },
      error: err => {
        this.submitting.set(false);
        this.errorMessage.set(err?.error?.message || 'No se pudo avanzar en la configuración.');
        const errs: FieldValidationError[] = err?.error?.errors || [];
        if (errs.length > 0) {
          const map: Record<string, string> = {};
          for (const e of errs) {
            map[e.decision_key] = e.message;
          }
          this.fieldErrors.set(map);
        }
      }
    });
  }

  openPriceWhy(): void {
    this.showPriceWhyModal.set(true);
  }

  closePriceWhy(): void {
    this.showPriceWhyModal.set(false);
  }

  toggleTheme(): void {
    const next = !this.darkMode();
    this.darkMode.set(next);
    localStorage.setItem('fw_client_theme', next ? 'dark' : 'light');
  }

  backToCatalog(): void {
    this.router.navigate(['/cliente']);
  }

  formatCents(cents: number): string {
    return `$${(cents / 100).toFixed(2)}`;
  }

  isTerminalNode(): boolean {
    const nt = this.currentStep()?.current_node?.node_type;
    return nt === 'fin';
  }

  isQuoteNode(): boolean {
    const nt = this.currentStep()?.current_node?.node_type;
    return nt === 'cotizacion';
  }
}
