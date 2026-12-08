import { Routes } from '@angular/router';
import { Login } from './pages/login/login';
import { Users } from './pages/users/users';
import { MainLayout } from './layout/main-layout/main-layout';
import { authGuard } from './core/guards/auth.guard';
import { adminGuard } from './core/guards/admin.guard';
import { workshopGuard } from './core/guards/workshop.guard';

export const routes: Routes = [
  {
    path: '',
    component: MainLayout,
    canActivate: [authGuard, workshopGuard],
    children: [
      { path: '', redirectTo: 'recursos', pathMatch: 'full' },
      {
        path: 'recursos',
        loadComponent: () => import('./pages/recursos/recursos').then(m => m.Recursos),
        title: 'Recursos del taller - ForgeWorks'
      },
      {
        path: 'inventory',
        redirectTo: 'recursos',
        pathMatch: 'full'
      },
      {
        path: 'productos',
        loadComponent: () => import('./pages/productos/productos').then(m => m.Productos),
        title: 'Productos del taller - ForgeWorks'
      },
      {
        path: 'productos/:id/configurar',
        loadComponent: () => import('./pages/producto-configurador/producto-configurador').then(m => m.ProductoConfigurador),
        title: 'Configurador de producto - ForgeWorks'
      },
      {
        path: 'instancias',
        loadComponent: () => import('./pages/instancias/instancias').then(m => m.Instancias),
        title: 'Instancias y Encargos - ForgeWorks'
      }
    ]
  },

  { path: 'login', component: Login, title: 'Login - ForgeWorks' },
  {
    path: 'cliente',
    canActivate: [authGuard],
    loadComponent: () => import('./pages/client-home/client-home.component').then(m => m.ClientHomeComponent),
    title: 'Portal de Clientes - ForgeWorks'
  },
  {
    path: 'encargos/:id',
    canActivate: [authGuard],
    loadComponent: () => import('./pages/flow-runner/flow-runner.component').then(m => m.FlowRunnerComponent),
    title: 'Configurar encargo - ForgeWorks'
  },
  {
    path: 'onboarding',
    loadComponent: () => import('./pages/onboarding/onboarding').then(m => m.Onboarding),
    title: 'Registro de taller - ForgeWorks'
  },
  {
    path: 'users',
    component: Users,
    canActivate: [authGuard, adminGuard],
    title: 'Gestión de Usuarios'
  },

  { path: '**', redirectTo: 'login' }
];
