import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';
import { provideRouter, Router, UrlTree } from '@angular/router';
import { authGuard } from './auth.guard';
import { adminGuard } from './admin.guard';
import { workshopGuard } from './workshop.guard';
import { routes } from '../../app.routes';

describe('Route Guards & Route Protection', () => {
  let router: Router;

  beforeEach(() => {
    localStorage.clear();
    TestBed.configureTestingModule({
      providers: [provideRouter(routes), provideHttpClient()]
    });
    router = TestBed.inject(Router);
  });

  afterEach(() => {
    localStorage.clear();
  });

  it('authGuard bloquea usuarios sin sesión y redirige a /login', () => {
    const result = TestBed.runInInjectionContext(() => authGuard({} as any, {} as any));
    expect(result instanceof UrlTree).toBe(true);
    expect(router.serializeUrl(result as UrlTree)).toBe('/login');
  });

  it('authGuard permite acceso con token válido', () => {
    localStorage.setItem('jwt_token', 'fake-jwt-token');
    const result = TestBed.runInInjectionContext(() => authGuard({} as any, {} as any));
    expect(result).toBe(true);
  });

  it('workshopGuard redirige a /cliente si el usuario logueado es cliente sin taller', () => {
    localStorage.setItem('jwt_token', 'fake-jwt-token');
    localStorage.setItem('user_role', 'Client');
    localStorage.setItem('user_profile', JSON.stringify({ id: 10, role: 'Client', workshop_id: null }));

    const result = TestBed.runInInjectionContext(() => workshopGuard({} as any, {} as any));
    expect(result instanceof UrlTree).toBe(true);
    expect(router.serializeUrl(result as UrlTree)).toBe('/cliente');
  });

  it('workshopGuard permite acceso a usuarios con workshop_id', () => {
    localStorage.setItem('jwt_token', 'fake-jwt-token');
    localStorage.setItem('user_role', 'Admin');
    localStorage.setItem('user_profile', JSON.stringify({ id: 1, role: 'Admin', workshop_id: 3 }));

    const result = TestBed.runInInjectionContext(() => workshopGuard({} as any, {} as any));
    expect(result).toBe(true);
  });

  it('adminGuard bloquea a clientes y redirige a /cliente', () => {
    localStorage.setItem('jwt_token', 'fake-jwt-token');
    localStorage.setItem('user_role', 'Client');
    localStorage.setItem('user_profile', JSON.stringify({ id: 10, role: 'Client', workshop_id: null }));

    const result = TestBed.runInInjectionContext(() => adminGuard({} as any, {} as any));
    expect(result instanceof UrlTree).toBe(true);
    expect(router.serializeUrl(result as UrlTree)).toBe('/cliente');
  });

  it('adminGuard permite acceso a usuarios con rol Admin', () => {
    localStorage.setItem('jwt_token', 'fake-jwt-token');
    localStorage.setItem('user_role', 'Admin');

    const result = TestBed.runInInjectionContext(() => adminGuard({} as any, {} as any));
    expect(result).toBe(true);
  });

  it('todas las rutas privadas en app.routes.ts tienen guards configurados', () => {
    const mainLayoutRoute = routes.find(r => r.path === '');
    const clienteRoute = routes.find(r => r.path === 'cliente');
    const encargosRoute = routes.find(r => r.path === 'encargos/:id');
    const usersRoute = routes.find(r => r.path === 'users');

    expect(mainLayoutRoute?.canActivate).toEqual([authGuard, workshopGuard]);
    expect(clienteRoute?.canActivate).toEqual([authGuard]);
    expect(encargosRoute?.canActivate).toEqual([authGuard]);
    expect(usersRoute?.canActivate).toEqual([authGuard, adminGuard]);
  });
});
