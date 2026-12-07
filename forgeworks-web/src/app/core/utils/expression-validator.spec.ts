import { describe, it, expect } from 'vitest';
import { validateExpressionSyntax } from './expression-validator';

describe('validateExpressionSyntax', () => {
  it('accepts valid arithmetic expressions with d.*, v.* and math functions', () => {
    expect(validateExpressionSyntax('d.largo * d.ancho').valid).toBe(true);
    expect(validateExpressionSyntax('ceil((d.largo * d.ancho) * (1 + v.merma))').valid).toBe(true);
    expect(validateExpressionSyntax('max(1, v.area / 2) + round(d.alto, 2)').valid).toBe(true);
    expect(validateExpressionSyntax('-d.descuento + 10 ^ 2').valid).toBe(true);
  });

  it('rejects empty expressions and unbalanced parentheses', () => {
    expect(validateExpressionSyntax('').valid).toBe(false);
    expect(validateExpressionSyntax('(d.largo + 2').valid).toBe(false);
    expect(validateExpressionSyntax('d.largo + 2)').valid).toBe(false);
  });

  it('rejects malformed operators and forbidden c.precio references', () => {
    expect(validateExpressionSyntax('d.largo + * 2').valid).toBe(false);
    const forbidden = validateExpressionSyntax('v.area + c.precio * 0.1');
    expect(forbidden.valid).toBe(false);
    expect(forbidden.error).toContain('c.precio');
  });

  it('rejects bare identifiers and unsupported functions', () => {
    expect(validateExpressionSyntax('largo * 2').valid).toBe(false);
    expect(validateExpressionSyntax('sin(d.angulo)').valid).toBe(false);
    expect(validateExpressionSyntax('min(5)').valid).toBe(false);
  });
});
