export type ComparisonOperator = '=' | '!=' | '>' | '>=' | '<' | '<=' | 'contiene' | 'en';
export type GroupOperator = 'y' | 'o';
export type ArithmeticOperator = '+' | '-' | '*' | '/';
export type RefNamespace = 'd' | 'v' | 'r' | 'c';

export interface ComparisonNode {
  type: 'comparison';
  id?: string;
  left: ExpressionNode;
  operator: ComparisonOperator;
  right: ExpressionNode;
}

export interface GroupNode {
  type: 'group';
  id?: string;
  operator: GroupOperator;
  children: ConditionNode[];
}

export interface NegationNode {
  type: 'not';
  id?: string;
  child: ConditionNode;
}

export type ConditionNode = ComparisonNode | GroupNode | NegationNode;

export interface LiteralExpr {
  type: 'literal';
  id?: string;
  value: string | number | boolean | (string | number)[];
}

export interface RefExpr {
  type: 'ref';
  id?: string;
  namespace: RefNamespace;
  key: string;
  property?: string | null;
}

export interface ArithmeticExpr {
  type: 'arithmetic';
  id?: string;
  left: ExpressionNode;
  operator: ArithmeticOperator;
  right: ExpressionNode;
}

export interface CallExpr {
  type: 'call';
  id?: string;
  function: string;
  arguments: ExpressionNode[];
}

export interface IfExpr {
  type: 'if';
  id?: string;
  condition: ConditionNode;
  then_expr: ExpressionNode;
  else_expr: ExpressionNode;
}

export type ExpressionNode = LiteralExpr | RefExpr | ArithmeticExpr | CallExpr | IfExpr;

export type RuleActionType =
  | 'bloquear_opcion'
  | 'exigir_decision'
  | 'ajustar_precio'
  | 'agregar_tiempo'
  | 'aviso'
  | 'forzar_ruta';

export interface RuleAction {
  id?: number;
  action_type: RuleActionType;
  params_json: Record<string, any>;
  sort_order: number;
}

export interface ProductRule {
  id: number;
  product_version_id: number;
  name: string;
  priority: number;
  condition_json: ConditionNode;
  is_active: boolean;
  actions: RuleAction[];
  created_at?: string;
  updated_at?: string;
}

export interface EvaluationTrace {
  node_type: string;
  depth: number;
  description: string;
  result: any;
  branch_taken?: string | null;
  error?: string | null;
  children: EvaluationTrace[];
}

export interface LabelDictionary {
  decisions: Record<string, string>;
  decisionOptions?: Record<string, Record<string, string>>;
  variables: Record<string, string>;
  resources: Record<string, string>;
}
