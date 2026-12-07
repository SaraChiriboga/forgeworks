import {
  ConditionNode,
  ExpressionNode,
  LabelDictionary,
  RuleAction,
} from '../models/rule-ast.model';

const OP_LABELS: Record<string, string> = {
  '=': 'es',
  '!=': 'no es',
  '>': '>',
  '>=': '≥',
  '<': '<',
  '<=': '≤',
  contiene: 'contiene',
  en: 'está en',
};

export function translateConditionToSpanish(
  node: ConditionNode,
  labels: LabelDictionary = { decisions: {}, variables: {}, resources: {} },
  isRoot = true
): string {
  const text = renderCondition(node, labels);
  return isRoot ? `SI ${text}` : text;
}

function renderCondition(node: ConditionNode, labels: LabelDictionary): string {
  switch (node.type) {
    case 'comparison': {
      const left = renderExpression(node.left, labels);
      const op = OP_LABELS[node.operator] ?? node.operator;
      const right = renderExpression(node.right, labels);
      return `${left} ${op} ${right}`;
    }
    case 'not': {
      return `NO (${renderCondition(node.child, labels)})`;
    }
    case 'group': {
      if (!node.children || node.children.length === 0) {
        return `(grupo ${node.operator.toUpperCase()} vacío)`;
      }
      const joiner = node.operator === 'y' ? ' Y ' : ' O ';
      const parts = node.children.map((child) => {
        const inner = renderCondition(child, labels);
        return child.type === 'group' ? `(${inner})` : inner;
      });
      return parts.join(joiner);
    }
  }
}

export function renderExpression(expr: ExpressionNode, labels: LabelDictionary): string {
  switch (expr.type) {
    case 'literal': {
      if (typeof expr.value === 'string') return `"${expr.value}"`;
      if (Array.isArray(expr.value)) return `[${expr.value.join(', ')}]`;
      return String(expr.value);
    }
    case 'ref': {
      if (expr.namespace === 'd') {
        const base = labels.decisions[expr.key] || `d.${expr.key}`;
        return expr.property === 'etiquetas' ? `etiquetas de ${base}` : base;
      }
      if (expr.namespace === 'v') {
        return labels.variables[expr.key] || `v.${expr.key}`;
      }
      if (expr.namespace === 'r') {
        const base = labels.resources[expr.key] || `r.${expr.key}`;
        if (expr.property === 'libre') return `${base} libre`;
        return `${base} disponible`;
      }
      return `c.${expr.key}`;
    }
    case 'arithmetic': {
      return `(${renderExpression(expr.left, labels)} ${expr.operator} ${renderExpression(expr.right, labels)})`;
    }
    case 'call': {
      if (expr.function === 'consumo' && expr.arguments.length === 1) {
        const arg = expr.arguments[0];
        const key =
          arg.type === 'literal' && typeof arg.value === 'string'
            ? arg.value
            : arg.type === 'ref'
            ? arg.key
            : '';
        const rName = labels.resources[key] || key || 'recurso';
        return `consumo de ${rName}`;
      }
      const args = expr.arguments.map((a) => renderExpression(a, labels)).join(', ');
      return `${expr.function}(${args})`;
    }
    case 'if': {
      return `si(${renderCondition(expr.condition, labels)}, entonces ${renderExpression(expr.then_expr, labels)}, si no ${renderExpression(expr.else_expr, labels)})`;
    }
  }
}

export function translateActionToSpanish(
  action: RuleAction,
  labels: LabelDictionary = { decisions: {}, variables: {}, resources: {} }
): string {
  const p = action.params_json || {};
  switch (action.action_type) {
    case 'bloquear_opcion': {
      const dec = labels.decisions[p['decision_key']] || p['decision_key'] || 'decisión';
      const opt = labels.decisionOptions?.[p['decision_key']]?.[p['option_key']] || p['option_key'] || 'opción';
      return `Bloquear opción "${opt}" en "${dec}"`;
    }
    case 'exigir_decision': {
      const dec = labels.decisions[p['decision_key']] || p['decision_key'] || 'decisión';
      return `Exigir completar "${dec}"`;
    }
    case 'ajustar_precio': {
      const amt = Number(p['amount'] ?? 0);
      if (p['mode'] === 'percent_bp') {
        const pct = (amt / 100).toFixed(2);
        return `${amt >= 0 ? 'Recargo' : 'Descuento'} de ${pct}% al precio${p['label'] ? ` (${p['label']})` : ''}`;
      }
      const dollars = (Math.abs(amt) / 100).toFixed(2);
      return `${amt >= 0 ? 'Sumar' : 'Restar'} $${dollars} al precio${p['label'] ? ` (${p['label']})` : ''}`;
    }
    case 'agregar_tiempo': {
      const unit = p['unit'] === 'days' ? 'días' : 'horas';
      return `Agregar ${p['amount'] ?? 0} ${unit}${p['label'] ? ` (${p['label']})` : ''}`;
    }
    case 'aviso': {
      const sev = p['severity'] === 'warning' ? 'Advertencia' : 'Aviso';
      return `${sev}: "${p['message'] || ''}"`;
    }
    case 'forzar_ruta': {
      return `Forzar ruta hacia "${p['target_node_key'] || ''}"`;
    }
    default:
      return action.action_type;
  }
}
