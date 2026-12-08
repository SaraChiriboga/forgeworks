import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AuthService } from '../services/auth.service';

export const adminGuard: CanActivateFn = () => {
  const authService = inject(AuthService);
  const router = inject(Router);

  if (!authService.isLoggedIn()) {
    return router.parseUrl('/login');
  }

  // se debe estar logueado y ser admin para acceder a /users
  if (authService.isAdmin()) {
    return true; // acceso permitido
  }

  // usuario autenticado sin rol admin: redirigir a su espacio correspondiente
  return router.parseUrl(authService.hasWorkshop() ? '/recursos' : '/cliente');
};