import { ConditionNode, ExpressionNode } from '../models/rule-ast.model';

export const AST_MAX_DEPTH = 10;
export const AST_MAX_NODES = 200;

export interface AstValidationResult {
  valid: boolean;
  maxDepth: number;
  nodeCount: number;
  errors: string[];
}

export function validateConditionAst(root: ConditionNode): AstValidationResult {
  const errors: string[] = [];
  let nodeCount = 0;
  let maxDepth = 0;

  function walkCond(node: ConditionNode, depth: number) {
    nodeCount++;
    if (depth > maxDepth) maxDepth = depth;

    if (node.type === 'group') {
      if (!node.children || node.children.length === 0) {
        errors.push(`Un grupo ${node.operator.toUpperCase()} debe contener al menos una condición.`);
      } else {
        node.children.forEach((c) => walkCond(c, depth + 1));
      }
    } else if (node.type === 'not') {
      walkCond(node.child, depth + 1);
    } else if (node.type === 'comparison') {
      walkExpr(node.left, depth + 1);
      walkExpr(node.right, depth + 1);
    }
  }

  function walkExpr(expr: ExpressionNode, depth: number) {
    nodeCount++;
    if (depth > maxDepth) maxDepth = depth;

    if (expr.type === 'ref') {
      if (!expr.key || !expr.key.trim()) {
        errors.push(`Referencia ${expr.namespace}.* sin clave seleccionada.`);
      }
    } else if (expr.type === 'literal') {
      if (expr.value === '' || expr.value === null || expr.value === undefined) {
        errors.push('Hay un valor literal vacío en una comparación.');
      }
    } else if (expr.type === 'arithmetic') {
      walkExpr(expr.left, depth + 1);
      walkExpr(expr.right, depth + 1);
    } else if (expr.type === 'call') {
      if (!expr.arguments || expr.arguments.length === 0) {
        errors.push(`La función ${expr.function}() requiere al menos un argumento.`);
      } else {
        expr.arguments.forEach((a) => walkExpr(a, depth + 1));
      }
    } else if (expr.type === 'if') {
      walkCond(expr.condition, depth + 1);
      walkExpr(expr.then_expr, depth + 1);
      walkExpr(expr.else_expr, depth + 1);
    }
  }

  walkCond(root, 1);

  if (maxDepth > AST_MAX_DEPTH) {
    errors.push(`Profundidad máxima excedida (${maxDepth}/${AST_MAX_DEPTH}).`);
  }
  if (nodeCount > AST_MAX_NODES) {
    errors.push(`Límite de nodos excedido (${nodeCount}/${AST_MAX_NODES}).`);
  }

  return {
    valid: errors.length === 0,
    maxDepth,
    nodeCount,
    errors,
  };
}
