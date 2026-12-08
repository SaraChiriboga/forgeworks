import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { AuthService } from '../../core/services/auth.service';
import { CatalogProduct, FlowService, FlowSummary } from '../../core/services/flow.service';
import { DropdownComponent, DropdownOption } from '../../shared/components/dropdown/dropdown.component';

@Component({
  selector: 'app-client-home',
  standalone: true,
  imports: [CommonModule, FormsModule, DropdownComponent],
  templateUrl: './client-home.component.html',
  styleUrls: ['./client-home.component.scss']
})
export class ClientHomeComponent implements OnInit {
  private authService = inject(AuthService);
  private flowService = inject(FlowService);
  private router = inject(Router);

  userProfile = this.authService.getUserProfile();
  hasWorkshop = Boolean(this.userProfile?.workshop_id);

  loading = signal(true);
  startingProductId = signal<number | null>(null);
  errorMessage = signal('');
  darkMode = signal(false);

  catalogProducts = signal<CatalogProduct[]>([]);
  myFlows = signal<FlowSummary[]>([]);

  searchQuery = signal('');
  selectedWorkshop = signal('');
  selectedCategory = signal('');

  workshopOptions = computed<DropdownOption[]>(() => {
    const map = new Map<number, string>();
    for (const p of this.catalogProducts()) {
      map.set(p.workshop_id, p.workshop_name);
    }
    const opts: DropdownOption[] = [{ value: '', label: 'Todos los talleres' }];
    map.forEach((name, id) => opts.push({ value: String(id), label: name }));
    return opts;
  });

  categoryOptions = computed<DropdownOption[]>(() => {
    const cats = new Set<string>();
    for (const p of this.catalogProducts()) {
      if (p.category) cats.add(p.category);
    }
    const opts: DropdownOption[] = [{ value: '', label: 'Todas las categorías' }];
    Array.from(cats)
      .sort()
      .forEach(c => opts.push({ value: c, label: c }));
    return opts;
  });

  filteredProducts = computed<CatalogProduct[]>(() => {
    const q = this.searchQuery().trim().toLowerCase();
    const wid = this.selectedWorkshop();
    const cat = this.selectedCategory();

    return this.catalogProducts().filter(p => {
      if (wid && String(p.workshop_id) !== wid) return false;
      if (cat && p.category !== cat) return false;
      if (q) {
        const hay = `${p.name} ${p.description || ''} ${p.category} ${p.workshop_name}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  });

  ngOnInit(): void {
    const savedTheme = localStorage.getItem('fw_client_theme');
    if (savedTheme === 'dark') this.darkMode.set(true);
    this.loadData();
  }

  loadData(): void {
    this.loading.set(true);
    this.errorMessage.set('');

    this.flowService.getCatalogProducts().subscribe({
      next: res => {
        this.catalogProducts.set(res.products || []);
        this.loading.set(false);
      },
      error: err => {
        this.errorMessage.set(err?.error?.message || 'No se pudo cargar el catálogo de productos.');
        this.loading.set(false);
      }
    });

    this.flowService.getMyFlows('client').subscribe({
      next: res => this.myFlows.set(res.flows || []),
      error: () => {}
    });
  }

  startOrder(product: CatalogProduct): void {
    if (this.startingProductId() !== null) return;
    this.startingProductId.set(product.id);
    this.errorMessage.set('');

    this.flowService.startFlow(product.id).subscribe({
      next: step => {
        this.startingProductId.set(null);
        this.router.navigate(['/encargos', step.instance_id]);
      },
      error: err => {
        this.startingProductId.set(null);
        this.errorMessage.set(err?.error?.message || 'No se pudo iniciar el encargo.');
      }
    });
  }

  openFlow(flow: FlowSummary): void {
    this.router.navigate(['/encargos', flow.id]);
  }

  goToWorkshop(): void {
    this.router.navigate(['/productos']);
  }

  toggleTheme(): void {
    const next = !this.darkMode();
    this.darkMode.set(next);
    localStorage.setItem('fw_client_theme', next ? 'dark' : 'light');
  }

  formatCents(cents: number): string {
    return `$${(cents / 100).toFixed(2)}`;
  }

  statusLabel(status: string): string {
    switch (status) {
      case 'en_curso':
        return 'En configuración';
      case 'cotizado':
        return 'Cotizado';
      case 'en_produccion':
        return 'En producción';
      case 'completado':
        return 'Completado';
      case 'cancelado':
        return 'Cancelado';
      default:
        return status;
    }
  }

  logout(): void {
    this.authService.logout();
    this.router.navigate(['/login']);
  }
}
