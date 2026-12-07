module DependencyGraphResolver
  class Error < Exception
  end

  class ForbiddenReferenceError < Error
  end

  class UnknownVariableError < Error
  end

  class CyclicDependencyError < Error
  end

  struct TokenExtraction
    getter decisions : Array(String)
    getter variables : Array(String)
    getter forbidden : Array(String)

    def initialize(@decisions, @variables, @forbidden)
    end
  end

  struct Resolution
    getter order : Array(String)
    getter eval_orders : Hash(String, Int32)
    getter dependencies : Hash(String, Array(String))
    getter decision_refs : Hash(String, Array(String))

    def initialize(@order, @eval_orders, @dependencies, @decision_refs)
    end
  end

  DECISION_REGEX  = /(?<![a-zA-Z0-9_])d\.([a-z0-9_]+)\b/
  VARIABLE_REGEX  = /(?<![a-zA-Z0-9_])v\.([a-z0-9_]+)\b/
  FORBIDDEN_REGEX = /(?<![a-zA-Z0-9_])[cC]\.([a-zA-Z0-9_]+)\b/

  def self.extract_tokens(expression : String) : TokenExtraction
    decisions = expression.scan(DECISION_REGEX).map { |m| m[1] }.uniq
    variables = expression.scan(VARIABLE_REGEX).map { |m| m[1] }.uniq
    forbidden = expression.scan(FORBIDDEN_REGEX).map { |m| "c.#{m[1].downcase}" }.uniq

    TokenExtraction.new(decisions, variables, forbidden)
  end

  def self.resolve(
    variables : Hash(String, String),
    strict_variables : Bool = true
  ) : Resolution
    dependents = Hash(String, Array(String)).new
    dependencies = Hash(String, Array(String)).new
    decision_refs = Hash(String, Array(String)).new
    in_degree = Hash(String, Int32).new

    variables.each_key do |key|
      dependents[key] = [] of String
      in_degree[key] = 0
    end

    variables.each do |key, expression|
      tokens = extract_tokens(expression)

      unless tokens.forbidden.empty?
        raise ForbiddenReferenceError.new(
          "La variable 'v.#{key}' no puede referenciar #{tokens.forbidden.join(", ")} para evitar circularidad con costos"
        )
      end

      decision_refs[key] = tokens.decisions
      dependencies[key] = tokens.variables

      tokens.variables.each do |dep|
        if strict_variables && !variables.has_key?(dep)
          raise UnknownVariableError.new(
            "La variable 'v.#{key}' referencia 'v.#{dep}', que no existe en esta versión"
          )
        end

        if variables.has_key?(dep)
          dependents[dep] << key
          in_degree[key] += 1
        end
      end
    end

    queue = in_degree.select { |_, deg| deg == 0 }.keys.sort
    order = [] of String

    until queue.empty?
      current = queue.shift
      order << current

      dependents[current].sort.each do |dependent|
        in_degree[dependent] -= 1
        if in_degree[dependent] == 0
          queue << dependent
          queue.sort!
        end
      end
    end

    if order.size < variables.size
      remaining = in_degree.select { |_, deg| deg > 0 }.keys.sort
      cycle = find_cycle(dependencies, remaining)
      chain = cycle.map { |node| "v.#{node}" }.join(" -> ")
      raise CyclicDependencyError.new("Dependencia circular detectada: #{chain}")
    end

    eval_orders = Hash(String, Int32).new
    order.each_with_index do |key, index|
      eval_orders[key] = index
    end

    Resolution.new(order, eval_orders, dependencies, decision_refs)
  end

  private def self.find_cycle(
    dependencies : Hash(String, Array(String)),
    nodes : Array(String)
  ) : Array(String)
    node_set = nodes.to_set
    state = Hash(String, Int32).new(0)
    stack = [] of String

    nodes.each do |start|
      next if state[start] != 0
      if cycle = dfs_cycle(start, dependencies, node_set, state, stack)
        return cycle
      end
    end

    nodes
  end

  private def self.dfs_cycle(
    node : String,
    dependencies : Hash(String, Array(String)),
    node_set : Set(String),
    state : Hash(String, Int32),
    stack : Array(String)
  ) : Array(String)?
    state[node] = 1
    stack.push(node)

    dependencies[node].sort.each do |dep|
      next unless node_set.includes?(dep)

      if state[dep] == 1
        cycle_start = stack.index(dep).not_nil!
        return stack[cycle_start..] + [dep]
      elsif state[dep] == 0
        if found = dfs_cycle(dep, dependencies, node_set, state, stack)
          return found
        end
      end
    end

    stack.pop
    state[node] = 2
    nil
  end
end
