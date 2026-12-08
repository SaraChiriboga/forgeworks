import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { ActivatedRoute, Router } from '@angular/router';
import {
  FieldValidationError,
  FlowService,
  ProgressStep,
  RenderableStep
} from '../../core/services/flow.service';
import { DynamicDecisionFieldComponent } from './components/dynamic-decision-field/dynamic-decision-field.component';

@Component({
  selector: 'app-flow-runner',
  standalone: true,
  imports: [CommonModule, DynamicDecisionFieldComponent],
  templateUrl: './flow-runner.component.html',
  styleUrls: ['./flow-runner.component.scss']
})
export class FlowRunnerComponent implements OnInit {
  private route = inject(ActivatedRoute);
  private router = inject(Router);
  private flowService = inject(FlowService);

  instanceId = signal<number>(0);
  currentStep = signal<RenderableStep | null>(null);
  draftAnswers = signal<Record<string, unknown>>({});

  loading = signal(true);
  submitting = signal(false);
  errorMessage = signal('');
  fieldErrors = signal<Record<string, string>>({});
  showPriceWhyModal = signal(false);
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
