import { Component, OnInit, signal, computed, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { DatePipe, SlicePipe } from '@angular/common';
import { ProductService, Product, NewProduct } from '../../core/services/product.service';
import { DropdownComponent, DropdownOption } from '../../shared/components/dropdown/dropdown.component';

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
  selector: 'app-productos',
  standalone: true,
  imports: [FormsModule, DatePipe, SlicePipe, DropdownComponent],
  templateUrl: './productos.html',
  styleUrl: './productos.scss'
})
export class Productos implements OnInit {
  private productService = inject(ProductService);

  products = signal<Product[]>([]);
  selectedProductId = signal<number | null>(null);
  isLoading = signal<boolean>(false);
  isSaving = signal<boolean>(false);

  searchTerm = signal<string>('');
  selectedStatusTab = signal<string>('todos');
  selectedCategoryFilter = signal<string>('todas');
  selectedSortOption = signal<string>('recientes');

  showInspectorDrawer = signal<boolean>(false);
  isClosingDrawer = signal<boolean>(false);
  showNewProductModal = signal<boolean>(false);
  showEditProductModal = signal<boolean>(false);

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

  formProduct: NewProduct = {
    name: '',
    code: '',
    category: '',
    description: '',
    base_price_cents: 0
  };
  formPriceDollars = 0;
  newCustomCategoryInput = signal<string>('');
  private editingProductId: number | null = null;

  readonly sortOptions: DropdownOption[] = [
    { value: 'recientes', label: 'Orden: Más recientes' },
    { value: 'nombre_asc', label: 'Nombre (A - Z)' },
    { value: 'nombre_desc', label: 'Nombre (Z - A)' },
    { value: 'precio_asc', label: 'Precio (Menor a Mayor)' },
    { value: 'precio_desc', label: 'Precio (Mayor a Menor)' }
  ];

  existingWorkshopCategories = computed<DropdownOption[]>(() => {
    const categoriesMap = new Map<string, string>();
    this.products().forEach(p => {
      const clean = p.category?.trim();
      if (clean && !categoriesMap.has(clean.toLowerCase())) {
        categoriesMap.set(clean.toLowerCase(), clean);
      }
    });
    const current = this.formProduct.category?.trim();
    if (current && !categoriesMap.has(current.toLowerCase())) {
      categoriesMap.set(current.toLowerCase(), current);
    }
    return Array.from(categoriesMap.values())
      .sort((a, b) => a.localeCompare(b))
      .map(cat => ({ value: cat, label: cat }));
  });

  categoryFilterOptions = computed<DropdownOption[]>(() => {
    const categoriesMap = new Map<string, string>();
    this.products().forEach(p => {
      const clean = p.category?.trim();
      if (clean && !categoriesMap.has(clean.toLowerCase())) {
        categoriesMap.set(clean.toLowerCase(), clean);
      }
    });
    return [
      { value: 'todas', label: 'Categorías: Todas' },
      ...Array.from(categoriesMap.values())
        .sort((a, b) => a.localeCompare(b))
        .map(cat => ({ value: cat, label: cat }))
    ];
  });

  selectedProduct = computed<Product | null>(() => {
    const list = this.products();
    const id = this.selectedProductId();
    if (!id) return list.length > 0 ? list[0] : null;
    return list.find(p => p.id === id) || (list.length > 0 ? list[0] : null);
  });

  activeCount = computed<number>(() => this.products().filter(p => p.is_active).length);
  inactiveCount = computed<number>(() => this.products().filter(p => !p.is_active).length);

  filteredProducts = computed<Product[]>(() => {
    const query = this.searchTerm().trim().toLowerCase();
    const statusTab = this.selectedStatusTab();
    const catFilter = this.selectedCategoryFilter();
    const sort = this.selectedSortOption();

    const list = this.products().filter(item => {
      if (statusTab === 'inactivos') {
        if (item.is_active) return false;
      } else {
        if (!item.is_active) return false;
        if (statusTab !== 'todos' && item.status !== statusTab) return false;
      }
      if (catFilter !== 'todas' && item.category.toLowerCase() !== catFilter.toLowerCase()) return false;
      if (!query) return true;
      return (
        item.name.toLowerCase().includes(query) ||
        item.code.toLowerCase().includes(query) ||
        item.category.toLowerCase().includes(query) ||
        (item.description ? item.description.toLowerCase().includes(query) : false)
      );
    });

    return [...list].sort((a, b) => {
      switch (sort) {
        case 'nombre_asc':
          return a.name.localeCompare(b.name);
        case 'nombre_desc':
          return b.name.localeCompare(a.name);
        case 'precio_asc':
          return a.base_price_cents - b.base_price_cents;
        case 'precio_desc':
          return b.base_price_cents - a.base_price_cents;
        default:
          return b.id - a.id;
      }
    });
  });

  ngOnInit(): void {
    this.loadProducts();
  }

  loadProducts(): void {
    this.isLoading.set(true);
    this.productService.getProducts(undefined, true).subscribe({
      next: (data) => {
        this.isLoading.set(false);
        this.products.set(data || []);
        const currentId = this.selectedProductId();
        if (currentId && !data.some(p => p.id === currentId)) {
          this.selectedProductId.set(data.length > 0 ? data[0].id : null);
          this.showInspectorDrawer.set(false);
        }
      },
      error: (err) => {
        this.isLoading.set(false);
        this.products.set([]);
        this.showToast('error', 'Error al cargar catálogo', err?.error?.message || 'No se pudieron obtener los productos.');
      }
    });
  }

  selectProduct(prod: Product, openDrawer = false): void {
    this.selectedProductId.set(prod.id);
    if (openDrawer) {
      this.isClosingDrawer.set(false);
      this.showInspectorDrawer.set(true);
    }
  }

  closeInspector(): void {
    if (!this.showInspectorDrawer() || this.isClosingDrawer()) return;
    this.isClosingDrawer.set(true);
    setTimeout(() => {
      this.showInspectorDrawer.set(false);
      this.isClosingDrawer.set(false);
    }, 220);
  }

  setStatusTab(tab: string): void {
    this.selectedStatusTab.set(tab);
  }

  openNewProductModal(): void {
    this.editingProductId = null;
    this.newCustomCategoryInput.set('');
    this.formProduct = {
      name: '',
      code: '',
      category: '',
      description: '',
      base_price_cents: 0
    };
    this.formPriceDollars = 0;
    this.showNewProductModal.set(true);
  }

  openEditProductModal(product: Product): void {
    this.editingProductId = product.id;
    this.newCustomCategoryInput.set('');
    this.formProduct = {
      name: product.name,
      code: product.code,
      category: product.category,
      description: product.description || '',
      base_price_cents: product.base_price_cents
    };
    this.formPriceDollars = Number((product.base_price_cents / 100).toFixed(2));
    this.showEditProductModal.set(true);
  }

  selectExistingCategory(category: string): void {
    if (category) {
      this.formProduct.category = category;
    }
  }

  applyCustomCategory(): void {
    const clean = this.newCustomCategoryInput().trim();
    if (!clean) return;
    this.formProduct.category = clean;
    this.newCustomCategoryInput.set('');
  }

  clearCategory(): void {
    this.formProduct.category = '';
  }

  saveProduct(): void {
    const name = this.formProduct.name.trim();
    const code = this.formProduct.code.trim().toUpperCase();
    const category = (this.formProduct.category || this.newCustomCategoryInput()).trim();
    if (!name || !code || !category) {
      this.showToast('warning', 'Campos requeridos', 'Completa el nombre, código y categoría.');
      return;
    }

    const priceCents = Math.round((Number(this.formPriceDollars) || 0) * 100);
    if (priceCents < 0) {
      this.showToast('warning', 'Precio inválido', 'El precio base no puede ser negativo.');
      return;
    }

    this.isSaving.set(true);
    this.productService.createProduct({
      name,
      code,
      category,
      description: this.formProduct.description?.trim() || undefined,
      base_price_cents: priceCents
    }).subscribe({
      next: (created) => {
        this.isSaving.set(false);
        this.products.update(list => [created, ...list]);
        this.selectProduct(created, true);
        this.showNewProductModal.set(false);
        this.showToast('success', 'Producto creado', `"${created.name}" creado con versión v1 en borrador.`);
      },
      error: (err) => {
        this.isSaving.set(false);
        const firstFieldErr = err?.error?.errors ? Object.values(err.error.errors).flat()[0] : null;
        this.showToast('error', 'No se pudo crear', String(firstFieldErr || err?.error?.message || 'Error al registrar el producto.'));
      }
    });
  }

  updateProduct(): void {
    if (!this.editingProductId) return;
    const name = this.formProduct.name.trim();
    const code = this.formProduct.code.trim().toUpperCase();
    const category = (this.formProduct.category || this.newCustomCategoryInput()).trim();
    if (!name || !code || !category) {
      this.showToast('warning', 'Campos requeridos', 'Completa el nombre, código y categoría.');
      return;
    }

    const priceCents = Math.round((Number(this.formPriceDollars) || 0) * 100);
    if (priceCents < 0) {
      this.showToast('warning', 'Precio inválido', 'El precio base no puede ser negativo.');
      return;
    }

    this.isSaving.set(true);
    this.productService.updateProduct(this.editingProductId, {
      name,
      code,
      category,
      description: this.formProduct.description?.trim() || undefined,
      base_price_cents: priceCents
    }).subscribe({
      next: (updated) => {
        this.isSaving.set(false);
        this.products.update(list => list.map(p => (p.id === updated.id ? updated : p)));
        this.showEditProductModal.set(false);
        this.showToast('success', 'Producto actualizado', `Se guardaron los cambios de "${updated.name}".`);
      },
      error: (err) => {
        this.isSaving.set(false);
        const firstFieldErr = err?.error?.errors ? Object.values(err.error.errors).flat()[0] : null;
        this.showToast('error', 'No se pudo actualizar', String(firstFieldErr || err?.error?.message || 'Error al actualizar el producto.'));
      }
    });
  }

  deleteProduct(product: Product): void {
    this.confirmModal.set({
      isOpen: true,
      title: `¿Desactivar "${product.name}"?`,
      message: 'El producto pasará a la pestaña Inactivos (oculto del catálogo). Desde ahí podrás reactivarlo o eliminarlo definitivamente.',
      confirmText: 'Sí, desactivar',
      cancelText: 'Cancelar',
      isDestructive: true,
      onConfirm: () => {
        this.productService.deleteProduct(product.id, false).subscribe({
          next: () => {
            this.products.update(list =>
              list.map(p => (p.id === product.id ? { ...p, is_active: false } : p))
            );
            this.showToast('success', 'Producto desactivado', `"${product.name}" se movió a la pestaña Inactivos.`);
          },
          error: (err) => {
            this.showToast('error', 'Error al desactivar', err?.error?.message || 'No se pudo desactivar el producto.');
          }
        });
      }
    });
  }

  reactivateProduct(product: Product): void {
    this.productService.updateProduct(product.id, { is_active: true }).subscribe({
      next: (updated) => {
        this.products.update(list => list.map(p => (p.id === updated.id ? updated : p)));
        this.showToast('success', 'Producto reactivado', `"${updated.name}" vuelve a estar activo en el catálogo.`);
      },
      error: (err) => {
        const firstFieldErr = err?.error?.errors ? Object.values(err.error.errors).flat()[0] : null;
        this.showToast('error', 'No se pudo reactivar', String(firstFieldErr || err?.error?.message || 'Ya existe un producto activo con ese código.'));
      }
    });
  }

  hardDeleteProduct(product: Product): void {
    this.confirmModal.set({
      isOpen: true,
      title: `¿Eliminar definitivamente "${product.name}"?`,
      message: 'Esta acción borra el producto y sus borradores de la base de datos de forma permanente y no se puede deshacer.',
      confirmText: 'Eliminar para siempre',
      cancelText: 'Cancelar',
      isDestructive: true,
      onConfirm: () => {
        this.productService.deleteProduct(product.id, true).subscribe({
          next: () => {
            this.products.update(list => list.filter(p => p.id !== product.id));
            if (this.selectedProductId() === product.id) {
              this.closeInspector();
              this.selectedProductId.set(null);
            }
            this.showToast('success', 'Producto eliminado', `"${product.name}" fue eliminado definitivamente.`);
          },
          error: (err) => {
            this.showToast('error', 'No se pudo eliminar', err?.error?.message || 'Error al eliminar el producto.');
          }
        });
      }
    });
  }

  closeConfirm(): void {
    this.confirmModal.update(state => ({ ...state, isOpen: false, onConfirm: null }));
  }

  executeConfirm(): void {
    const callback = this.confirmModal().onConfirm;
    this.closeConfirm();
    if (callback) callback();
  }

  showToast(type: ToastMessage['type'], title: string, message?: string): void {
    const id = ++this.toastCounter;
    this.toasts.update(list => [...list, { id, type, title, message }]);
    setTimeout(() => this.removeToast(id), 4000);
  }

  removeToast(id: number): void {
    this.toasts.update(list => list.filter(t => t.id !== id));
  }

  formatCurrency(cents?: number): string {
    if (cents === undefined || cents === null) return '$0,00';
    const dollars = (cents / 100).toFixed(2).replace('.', ',');
    return `$${dollars}`;
  }
}
