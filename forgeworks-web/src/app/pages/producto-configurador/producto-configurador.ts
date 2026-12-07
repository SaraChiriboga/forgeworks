import { Component, OnInit, signal, computed, inject } from '@angular/core';
import { ActivatedRoute, Router, RouterLink } from '@angular/router';
import { FormsModule } from '@angular/forms';
import {
  ProductService,
  Product,
  ProductVersion,
  ProductDecision,
  DecisionType,
  DecisionOptionItem,
  DecisionValidationRules
} from '../../core/services/product.service';
import { DropdownComponent, DropdownOption } from '../../shared/components/dropdown/dropdown.component';

type StudioTab = 'decisiones' | 'variables' | 'costos' | 'reglas' | 'grafo' | 'publicar';

interface ToastMessage {
  id: number;
  type: 'success' | 'error' | 'warning' | 'info';
  title: string;
  message?: string;
}

interface ConfirmDialogState {
  isOpen: boolean;
  title: string;
  message: string;
  confirmText: string;
  cancelText: string;
  isDestructive: boolean;
  onConfirm: (() => void) | null;
}

@Component({
  selector: 'app-producto-configurador',
  standalone: true,
  imports: [FormsModule, RouterLink, DropdownComponent],
  templateUrl: './producto-configurador.html',
  styleUrl: './producto-configurador.scss'
})
export class ProductoConfigurador implements OnInit {
  private route = inject(ActivatedRoute);
  private router = inject(Router);
  private productService = inject(ProductService);

  product = signal<Product | null>(null);
  isLoadingProduct = signal<boolean>(true);
  selectedVersionId = signal<number | null>(null);
  activeTab = signal<StudioTab>('decisiones');

  decisions = signal<ProductDecision[]>([]);
  decisionsLoading = signal<boolean>(false);
  decisionSearch = signal<string>('');
  decisionTypeFilter = signal<string>('todos');

  showDecisionModal = signal<boolean>(false);
  isEditingDecision = signal<boolean>(false);
  decisionSaving = signal<boolean>(false);
  editingDecisionId: number | null = null;
  decisionKeyManuallyEdited = false;

  previewAnswers = signal<Record<string, string | number>>({});

  toasts = signal<ToastMessage[]>([]);
  private toastCounter = 0;

  confirmModal = signal<ConfirmDialogState>({
    isOpen: false,
    title: '',
    message: '',
    confirmText: 'Confirmar',
    cancelText: 'Cancelar',
    isDestructive: false,
    onConfirm: null
  });

  formDecision: {
    label: string;
    key: string;
    decision_type: DecisionType;
    unit: string;
    required: boolean;
    options: Array<{ clave: string; etiqueta: string; etiquetas: string[]; newTag: string }>;
    min: number | null;
    max: number | null;
    step: number | null;
    max_length: number | null;
    min_lead_days: number | null;
  } = {
    label: '',
    key: '',
    decision_type: 'opciones',
    unit: 'cm',
    required: true,
    options: [],
    min: null,
    max: null,
    step: null,
    max_length: null,
    min_lead_days: null
  };

  readonly decisionTypeOptions: DropdownOption[] = [
    { value: 'opciones', label: 'Opciones (con etiquetas)' },
    { value: 'numero', label: 'Número con unidad' },
    { value: 'texto', label: 'Texto libre' },
    { value: 'fecha', label: 'Fecha' }
  ];

  readonly decisionTypeFilterOptions: DropdownOption[] = [
    { value: 'todos', label: 'Tipos: Todos' },
    { value: 'opciones', label: 'Opciones' },
    { value: 'numero', label: 'Número' },
    { value: 'texto', label: 'Texto' },
    { value: 'fecha', label: 'Fecha' }
  ];

  readonly decisionUnitOptions: DropdownOption[] = [
    { value: 'cm', label: 'Centímetros (cm)' },
    { value: 'm', label: 'Metros (m)' },
    { value: 'mm', label: 'Milímetros (mm)' },
    { value: 'unidades', label: 'Unidades' },
    { value: 'tallos', label: 'Tallos' },
    { value: 'horas', label: 'Horas' },
    { value: 'kg', label: 'Kilogramos (kg)' },
    { value: 'g', label: 'Gramos (g)' },
    { value: 'litros', label: 'Litros (L)' }
  ];

  activeVersion = computed<ProductVersion | null>(() => {
    const prod = this.product();
    if (!prod || !prod.versions || prod.versions.length === 0) return null;
    const chosenId = this.selectedVersionId();
    return prod.versions.find(v => v.id === chosenId) || prod.versions[0];
  });

  canEdit = computed<boolean>(() => this.activeVersion()?.status === 'draft');

  versionSelectorOptions = computed<DropdownOption[]>(() => {
    const prod = this.product();
    if (!prod || !prod.versions) return [];
    return prod.versions.map(v => ({
      value: String(v.id),
      label: `v${v.version_number} · ${v.status === 'published' ? 'Publicada' : 'Borrador'}`
    }));
  });

  filteredDecisions = computed<ProductDecision[]>(() => {
    const q = this.decisionSearch().trim().toLowerCase();
    const typeFilter = this.decisionTypeFilter();
    return this.decisions().filter(d => {
      if (typeFilter !== 'todos' && d.decision_type !== typeFilter) return false;
      if (!q) return true;
      return d.label.toLowerCase().includes(q) || d.key.toLowerCase().includes(q);
    });
  });

  ngOnInit(): void {
    const idParam = this.route.snapshot.paramMap.get('id');
    const productId = Number(idParam);
    if (!productId || isNaN(productId)) {
      this.router.navigate(['/productos']);
      return;
    }
    this.loadProduct(productId);
  }

  loadProduct(productId: number): void {
    this.isLoadingProduct.set(true);
    this.productService.getProduct(productId).subscribe({
      next: (prod) => {
        this.isLoadingProduct.set(false);
        this.product.set(prod);
        const firstVersion = prod.versions?.[0] || null;
        if (firstVersion) {
          this.selectedVersionId.set(firstVersion.id);
          this.loadDecisions(firstVersion.id);
        }
      },
      error: () => {
        this.isLoadingProduct.set(false);
        this.showToast('error', 'Producto no encontrado', 'No se pudo cargar la configuración del producto.');
        this.router.navigate(['/productos']);
      }
    });
  }

  onSelectVersion(versionIdStr: string): void {
    const id = Number(versionIdStr);
    if (!id) return;
    this.selectedVersionId.set(id);
    this.loadDecisions(id);
  }

  loadDecisions(versionId: number): void {
    this.decisionsLoading.set(true);
    this.productService.getDecisions(versionId).subscribe({
      next: (list) => {
        this.decisionsLoading.set(false);
        this.decisions.set(list || []);
      },
      error: () => {
        this.decisionsLoading.set(false);
        this.decisions.set([]);
      }
    });
  }

  setTab(tab: StudioTab): void {
    this.activeTab.set(tab);
  }

  setPreviewAnswer(key: string, value: string | number): void {
    this.previewAnswers.update(curr => ({ ...curr, [key]: value }));
  }

  openNewDecisionModal(): void {
    if (!this.canEdit()) {
      this.showToast('warning', 'Versión publicada', 'Esta versión es inmutable.');
      return;
    }
    this.editingDecisionId = null;
    this.isEditingDecision.set(false);
    this.decisionKeyManuallyEdited = false;
    this.formDecision = {
      label: '',
      key: '',
      decision_type: 'opciones',
      unit: 'cm',
      required: true,
      options: [
        { clave: '', etiqueta: '', etiquetas: [], newTag: '' },
        { clave: '', etiqueta: '', etiquetas: [], newTag: '' }
      ],
      min: null,
      max: null,
      step: null,
      max_length: null,
      min_lead_days: null
    };
    this.showDecisionModal.set(true);
  }

  openEditDecisionModal(dec: ProductDecision): void {
    if (!this.canEdit()) {
      this.showToast('warning', 'Versión publicada', 'Esta versión es inmutable.');
      return;
    }
    this.editingDecisionId = dec.id;
    this.isEditingDecision.set(true);
    this.decisionKeyManuallyEdited = true;
    const rules = dec.validation_rules || {};
    this.formDecision = {
      label: dec.label,
      key: dec.key,
      decision_type: dec.decision_type,
      unit: dec.unit || 'cm',
      required: dec.required,
      options: (dec.options_json || []).map(o => ({
        clave: o.clave || '',
        etiqueta: o.etiqueta || '',
        etiquetas: [...(o.etiquetas || [])],
        newTag: ''
      })),
      min: rules.min ?? null,
      max: rules.max ?? null,
      step: rules.step ?? null,
      max_length: rules.max_length ?? null,
      min_lead_days: rules.min_lead_days ?? null
    };
    if (this.formDecision.decision_type === 'opciones' && this.formDecision.options.length === 0) {
      this.formDecision.options.push({ clave: '', etiqueta: '', etiquetas: [], newTag: '' });
    }
    this.showDecisionModal.set(true);
  }

  slugifyKey(text: string): string {
    return text
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '_')
      .replace(/^_+|_+$/g, '');
  }

  onDecisionLabelChange(value: string): void {
    this.formDecision.label = value;
    if (!this.decisionKeyManuallyEdited && !this.isEditingDecision()) {
      this.formDecision.key = this.slugifyKey(value);
    }
  }

  onDecisionKeyInput(value: string): void {
    this.decisionKeyManuallyEdited = true;
    this.formDecision.key = value;
  }

  onDecisionTypeChange(type: string): void {
    this.formDecision.decision_type = type as DecisionType;
    if (type === 'opciones' && this.formDecision.options.length === 0) {
      this.formDecision.options.push({ clave: '', etiqueta: '', etiquetas: [], newTag: '' });
    }
  }

  onOptionLabelChange(index: number, value: string): void {
    const opt = this.formDecision.options[index];
    if (!opt) return;
    const prevAuto = this.slugifyKey(opt.etiqueta);
    opt.etiqueta = value;
    if (!opt.clave || opt.clave === prevAuto) {
      opt.clave = this.slugifyKey(value);
    }
  }

  addOptionRow(): void {
    this.formDecision.options.push({ clave: '', etiqueta: '', etiquetas: [], newTag: '' });
  }

  removeOptionRow(index: number): void {
    if (this.formDecision.options.length <= 1) return;
    this.formDecision.options.splice(index, 1);
  }

  addOptionTag(index: number): void {
    const opt = this.formDecision.options[index];
    if (!opt) return;
    const tag = this.slugifyKey(opt.newTag);
    if (!tag) return;
    if (!opt.etiquetas.includes(tag)) {
      opt.etiquetas.push(tag);
    }
    opt.newTag = '';
  }

  removeOptionTag(index: number, tag: string): void {
    const opt = this.formDecision.options[index];
    if (!opt) return;
    opt.etiquetas = opt.etiquetas.filter(t => t !== tag);
  }

  saveDecision(): void {
    const version = this.activeVersion();
    if (!version) return;

    const label = this.formDecision.label.trim();
    const key = this.slugifyKey(this.formDecision.key);
    const dtype = this.formDecision.decision_type;

    if (!label || !key) {
      this.showToast('warning', 'Campos requeridos', 'Ingresa la pregunta y una clave válida.');
      return;
    }

    let optionsJson: DecisionOptionItem[] | null = null;
    let validationRules: DecisionValidationRules | null = null;
    let unit: string | null = null;

    if (dtype === 'opciones') {
      const cleanOpts = this.formDecision.options
        .map(o => ({
          clave: this.slugifyKey(o.clave || o.etiqueta),
          etiqueta: o.etiqueta.trim(),
          etiquetas: o.etiquetas
        }))
        .filter(o => o.etiqueta.length > 0 && o.clave.length > 0);

      if (cleanOpts.length === 0) {
        this.showToast('warning', 'Opciones requeridas', 'Agrega al menos una alternativa con nombre.');
        return;
      }
      optionsJson = cleanOpts;
    } else if (dtype === 'numero') {
      unit = this.formDecision.unit.trim();
      if (!unit) {
        this.showToast('warning', 'Unidad requerida', 'Las decisiones numéricas requieren una unidad.');
        return;
      }
      validationRules = {
        min: this.formDecision.min,
        max: this.formDecision.max,
        step: this.formDecision.step
      };
    } else if (dtype === 'texto' && this.formDecision.max_length) {
      validationRules = { max_length: this.formDecision.max_length };
    } else if (dtype === 'fecha' && this.formDecision.min_lead_days !== null && this.formDecision.min_lead_days !== undefined) {
      validationRules = { min_lead_days: this.formDecision.min_lead_days };
    }

    const payload = {
      key,
      label,
      decision_type: dtype,
      unit,
      required: this.formDecision.required,
      options_json: optionsJson,
      validation_rules: validationRules
    };

    this.decisionSaving.set(true);
    const request$ = this.isEditingDecision() && this.editingDecisionId
      ? this.productService.updateDecision(this.editingDecisionId, payload)
      : this.productService.createDecision(version.id, payload);

    request$.subscribe({
      next: (saved) => {
        this.decisionSaving.set(false);
        if (this.isEditingDecision()) {
          this.decisions.update(list => list.map(d => (d.id === saved.id ? saved : d)));
          this.showToast('success', 'Decisión actualizada', `Se guardaron los cambios de d.${saved.key}.`);
        } else {
          this.decisions.update(list => [...list, saved]);
          this.showToast('success', 'Decisión creada', `Se agregó d.${saved.key} a v${version.version_number}.`);
        }
        this.showDecisionModal.set(false);
      },
      error: (err) => {
        this.decisionSaving.set(false);
        const firstFieldErr = err?.error?.errors ? Object.values(err.error.errors).flat()[0] : null;
        this.showToast('error', 'No se pudo guardar', String(firstFieldErr || err?.error?.message || 'Error al guardar la decisión.'));
      }
    });
  }

  moveDecision(dec: ProductDecision, direction: -1 | 1): void {
    const version = this.activeVersion();
    const list = [...this.decisions()];
    const index = list.findIndex(d => d.id === dec.id);
    const targetIndex = index + direction;
    if (!version || !this.canEdit() || index < 0 || targetIndex < 0 || targetIndex >= list.length) return;

    [list[index], list[targetIndex]] = [list[targetIndex], list[index]];
    this.decisions.set(list);

    this.productService.reorderDecisions(version.id, list.map(d => d.id)).subscribe({
      next: (reordered) => this.decisions.set(reordered),
      error: () => {
        this.loadDecisions(version.id);
        this.showToast('error', 'Error al reordenar', 'No se pudo actualizar el orden.');
      }
    });
  }

  deleteDecision(dec: ProductDecision): void {
    this.confirmModal.set({
      isOpen: true,
      title: `¿Eliminar decisión "d.${dec.key}"?`,
      message: `Se eliminará "${dec.label}" de la versión borrador actual.`,
      confirmText: 'Sí, eliminar',
      cancelText: 'Cancelar',
      isDestructive: true,
      onConfirm: () => {
        this.productService.deleteDecision(dec.id).subscribe({
          next: () => {
            this.decisions.update(list => list.filter(d => d.id !== dec.id));
            this.showToast('success', 'Decisión eliminada', `Se retiró d.${dec.key}.`);
          },
          error: (err) => {
            this.showToast('error', 'No se pudo eliminar', err?.error?.message || 'Error al eliminar.');
          }
        });
      }
    });
  }

  decisionTypeLabel(type: DecisionType): string {
    switch (type) {
      case 'opciones': return 'Opciones';
      case 'numero': return 'Número';
      case 'texto': return 'Texto';
      case 'fecha': return 'Fecha';
      default: return type;
    }
  }

  formatCurrency(cents?: number): string {
    if (cents === undefined || cents === null) return '$0,00';
    return `$${(cents / 100).toFixed(2).replace('.', ',')}`;
  }

  closeConfirm(): void {
    this.confirmModal.update(s => ({ ...s, isOpen: false, onConfirm: null }));
  }

  executeConfirm(): void {
    const cb = this.confirmModal().onConfirm;
    this.closeConfirm();
    if (cb) cb();
  }

  showToast(type: ToastMessage['type'], title: string, message?: string): void {
    const id = ++this.toastCounter;
    this.toasts.update(list => [...list, { id, type, title, message }]);
    setTimeout(() => this.removeToast(id), 4000);
  }

  removeToast(id: number): void {
    this.toasts.update(list => list.filter(t => t.id !== id));
  }
}
