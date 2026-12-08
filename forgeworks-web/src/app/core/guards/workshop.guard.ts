import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AuthService } from '../services/auth.service';

export const workshopGuard: CanActivateFn = () => {
  const authService = inject(AuthService);
  const router = inject(Router);

  if (!authService.isLoggedIn()) {
    return router.parseUrl('/login');
  }

  if (authService.hasWorkshop()) {
    return true;
  }

  const profile = authService.getUserProfile();
  const role = (authService.getUserRole() || profile?.role || '').toLowerCase();

  if (role === 'client') {
    return router.parseUrl('/cliente');
  }

  if (role === 'admin') {
    return router.parseUrl('/users');
  }

  return router.parseUrl('/onboarding');
};
