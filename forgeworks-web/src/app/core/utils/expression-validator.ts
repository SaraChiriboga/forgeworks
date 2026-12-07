export interface ExpressionValidationResult {
  valid: boolean;
  error: string | null;
}

type TokenKind =
  | 'number'
  | 'variable'
  | 'ident'
  | 'plus'
  | 'minus'
  | 'star'
  | 'slash'
  | 'caret'
  | 'lparen'
  | 'rparen'
  | 'comma'
  | 'eof';

interface Token {
  kind: TokenKind;
  value: string;
  pos: number;
}

const SUPPORTED_FUNCTIONS: Record<string, [number, number]> = {
  abs: [1, 1],
  ceil: [1, 1],
  floor: [1, 1],
  sqrt: [1, 1],
  round: [1, 2],
  min: [2, Number.MAX_SAFE_INTEGER],
  max: [2, Number.MAX_SAFE_INTEGER]
};

export function validateExpressionSyntax(rawExpression: string): ExpressionValidationResult {
  const input = (rawExpression || '').trim();
  if (!input) {
    return { valid: false, error: 'La fórmula no puede estar vacía.' };
  }

  try {
    const tokens = tokenize(input);
    let idx = 0;

    const current = (): Token => tokens[idx];
    const advance = (): Token => {
      const tok = tokens[idx];
      if (idx < tokens.length - 1) idx++;
      return tok;
    };

    const parseExpression = (): void => {
      parseTerm();
      while (current().kind === 'plus' || current().kind === 'minus') {
        advance();
        parseTerm();
      }
    };

    const parseTerm = (): void => {
      parseUnary();
      while (current().kind === 'star' || current().kind === 'slash') {
        advance();
        parseUnary();
      }
    };

    const parseUnary = (): void => {
      if (current().kind === 'plus' || current().kind === 'minus') {
        advance();
        parseUnary();
        return;
      }
      parsePower();
    };

    const parsePower = (): void => {
      parsePrimary();
      if (current().kind === 'caret') {
        advance();
        parseUnary();
      }
    };

    const parsePrimary = (): void => {
      const tok = current();
      if (tok.kind === 'number' || tok.kind === 'variable') {
        advance();
        return;
      }
      if (tok.kind === 'ident') {
        const fnName = advance().value.toLowerCase();
        if (current().kind !== 'lparen') {
          throw new Error(`Identificador "${tok.value}" inválido. Usa prefijo d. o v. (ej. d.${tok.value}).`);
        }
        const arity = SUPPORTED_FUNCTIONS[fnName];
        if (!arity) {
          throw new Error(`Función "${tok.value}" no soportada. Permitidas: abs, ceil, floor, round, sqrt, min, max.`);
        }
        advance();
        let argCount = 0;
        if (current().kind !== 'rparen') {
          parseExpression();
          argCount++;
          while (current().kind === 'comma') {
            advance();
            parseExpression();
            argCount++;
          }
        }
        if (current().kind !== 'rparen') {
          throw new Error(`Falta paréntesis de cierre ")" en ${fnName}(...).`);
        }
        advance();
        if (argCount < arity[0] || argCount > arity[1]) {
          throw new Error(`La función "${fnName}" recibió ${argCount} argumentos inválidos.`);
        }
        return;
      }
      if (tok.kind === 'lparen') {
        advance();
        parseExpression();
        if (current().kind !== 'rparen') {
          throw new Error('Falta paréntesis de cierre ")".');
        }
        advance();
        return;
      }
      throw new Error(`Se esperaba un número, variable o "(" cerca de "${tok.value || 'el final'}".`);
    };

    parseExpression();

    if (current().kind !== 'eof') {
      return { valid: false, error: `Símbolo inesperado "${current().value}" en posición ${current().pos + 1}.` };
    }

    return { valid: true, error: null };
  } catch (err) {
    return { valid: false, error: err instanceof Error ? err.message : 'Sintaxis de expresión inválida.' };
  }
}

function tokenize(input: string): Token[] {
  const tokens: Token[] = [];
  let pos = 0;

  while (pos < input.length) {
    const ch = input[pos];

    if (/\s/.test(ch)) {
      pos++;
      continue;
    }

    if (/[0-9]/.test(ch) || (ch === '.' && pos + 1 < input.length && /[0-9]/.test(input[pos + 1]))) {
      const start = pos;
      let dots = 0;
      while (pos < input.length && (/[0-9]/.test(input[pos]) || input[pos] === '.')) {
        if (input[pos] === '.') {
          dots++;
          if (dots > 1) throw new Error(`Número decimal inválido en posición ${start + 1}.`);
        }
        pos++;
      }
      const raw = input.slice(start, pos);
      if (raw === '.' || raw.endsWith('.')) {
        throw new Error(`Número inválido "${raw}" en posición ${start + 1}.`);
      }
      tokens.push({ kind: 'number', value: raw, pos: start });
      continue;
    }

    if (/[a-zA-Z_]/.test(ch)) {
      const start = pos;
      while (pos < input.length && /[a-zA-Z0-9_]/.test(input[pos])) {
        pos++;
      }
      const prefix = input.slice(start, pos);

      if (pos < input.length && input[pos] === '.') {
        pos++;
        const keyStart = pos;
        while (pos < input.length && /[a-zA-Z0-9_]/.test(input[pos])) {
          pos++;
        }
        const key = input.slice(keyStart, pos);
        if (!key) {
          throw new Error(`Referencia incompleta "${prefix}." en posición ${start + 1}.`);
        }
        if (prefix.toLowerCase() === 'c') {
          throw new Error(`No se puede referenciar "c.${key.toLowerCase()}" para evitar circularidad con costos.`);
        }
        if (prefix !== 'd' && prefix !== 'v') {
          throw new Error(`Prefijo "${prefix}." no permitido. Usa d.* (decisiones) o v.* (variables).`);
        }
        tokens.push({ kind: 'variable', value: `${prefix}.${key}`, pos: start });
        continue;
      }

      tokens.push({ kind: 'ident', value: prefix, pos: start });
      continue;
    }

    const start = pos;
    pos++;
    switch (ch) {
      case '+': tokens.push({ kind: 'plus', value: '+', pos: start }); break;
      case '-': tokens.push({ kind: 'minus', value: '-', pos: start }); break;
      case '*': tokens.push({ kind: 'star', value: '*', pos: start }); break;
      case '/': tokens.push({ kind: 'slash', value: '/', pos: start }); break;
      case '^': tokens.push({ kind: 'caret', value: '^', pos: start }); break;
      case '(': tokens.push({ kind: 'lparen', value: '(', pos: start }); break;
      case ')': tokens.push({ kind: 'rparen', value: ')', pos: start }); break;
      case ',': tokens.push({ kind: 'comma', value: ',', pos: start }); break;
      default:
        throw new Error(`Carácter no permitido "${ch}" en posición ${start + 1}.`);
    }
  }

  tokens.push({ kind: 'eof', value: '', pos });
  return tokens;
}
