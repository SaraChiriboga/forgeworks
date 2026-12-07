import { describe, expect, it } from 'vitest';
import { ConditionNode, LabelDictionary, RuleAction } from '../models/rule-ast.model';
import { validateConditionAst } from './rule-ast-validator';
import { translateActionToSpanish, translateConditionToSpanish } from './rule-natural-language';

describe('Rule Natural Language & AST Validator (FW-305)', () => {
  const labels: LabelDictionary = {
    decisions: {
      largo_m: 'Largo (m)',
      acabado: 'Acabado',
      entrega: 'Tipo de entrega',
    },
    decisionOptions: {
      entrega: { expres: 'Entrega exprés' },
    },
    variables: {
      horas_total: 'horas totales',
    },
    resources: {
      roble: 'Roble',
      horas_taller: 'Horas taller',
    },
  };

  it('translates Nivel 1 comparison to natural Spanish', () => {
    const ast: ConditionNode = {
      type: 'comparison',
      left: { type: 'ref', namespace: 'd', key: 'largo_m' },
      operator: '>',
      right: { type: 'literal', value: 2 },
    };
    expect(translateConditionToSpanish(ast, labels)).toBe('SI Largo (m) > 2');
    expect(validateConditionAst(ast).valid).toBe(true);
  });

  it('translates Nivel 3 nested condition (Criterio de Demostración #1)', () => {
    const ast: ConditionNode = {
      type: 'group',
      operator: 'y',
      children: [
        {
          type: 'comparison',
          left: { type: 'ref', namespace: 'd', key: 'largo_m' },
          operator: '>',
          right: { type: 'literal', value: 2 },
        },
        {
          type: 'group',
          operator: 'o',
          children: [
            {
              type: 'comparison',
              left: { type: 'ref', namespace: 'r', key: 'roble', property: 'disponible' },
              operator: '<',
              right: { type: 'call', function: 'consumo', arguments: [{ type: 'literal', value: 'roble' }] },
            },
            {
              type: 'group',
              operator: 'y',
              children: [
                {
                  type: 'comparison',
                  left: { type: 'ref', namespace: 'd', key: 'acabado' },
                  operator: '=',
                  right: { type: 'literal', value: 'Manual' },
                },
                {
                  type: 'comparison',
                  left: { type: 'ref', namespace: 'r', key: 'horas_taller', property: 'libre' },
                  operator: '<',
                  right: { type: 'ref', namespace: 'v', key: 'horas_total' },
                },
              ],
            },
          ],
        },
      ],
    };

    const text = translateConditionToSpanish(ast, labels);
    expect(text).toBe(
      'SI Largo (m) > 2 Y (Roble disponible < consumo de Roble O (Acabado es "Manual" Y Horas taller libre < horas totales))'
    );
    const val = validateConditionAst(ast);
    expect(val.valid).toBe(true);
    expect(val.maxDepth).toBeLessThanOrEqual(10);
  });

  it('translates Nivel 4 if() expression and actions', () => {
    const ast: ConditionNode = {
      type: 'comparison',
      left: { type: 'ref', namespace: 'v', key: 'horas_total' },
      operator: '>',
      right: {
        type: 'if',
        condition: {
          type: 'comparison',
          left: { type: 'ref', namespace: 'd', key: 'acabado' },
          operator: '=',
          right: { type: 'literal', value: 'Manual' },
        },
        then_expr: { type: 'literal', value: 8 },
        else_expr: { type: 'literal', value: 12 },
      },
    };

    expect(translateConditionToSpanish(ast, labels)).toContain('si(Acabado es "Manual", entonces 8, si no 12)');

    const blockAct: RuleAction = {
      action_type: 'bloquear_opcion',
      params_json: { decision_key: 'entrega', option_key: 'expres' },
      sort_order: 0,
    };
    expect(translateActionToSpanish(blockAct, labels)).toBe(
      'Bloquear opción "Entrega exprés" en "Tipo de entrega"'
    );

    const priceAct: RuleAction = {
      action_type: 'ajustar_precio',
      params_json: { mode: 'fixed_cents', amount: 1500 },
      sort_order: 1,
    };
    expect(translateActionToSpanish(priceAct, labels)).toBe('Sumar $15.00 al precio');
  });
});
