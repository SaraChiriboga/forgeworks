class SaveGraphEdge < GraphEdge::SaveOperation
  permit_columns product_version_id, source_node_id, target_node_id, label, condition_json, priority, is_default

  before_save do
    validate_required product_version_id, source_node_id, target_node_id

    if vid = product_version_id.value
      if version = ProductVersionQuery.new.id(vid).first?
        unless version.draft?
          product_version_id.add_error("no se puede modificar una versión publicada")
        end
      else
        product_version_id.add_error("no existe")
      end
    end

    if cond = condition_json.value
      unless cond.raw.nil?
        begin
          parsed = Core::Language::Condition.from_json(cond.to_json)
          validation = Core::Language::AstValidator.validate(parsed)
          unless validation.valid?
            condition_json.add_error(validation.errors.join("; "))
          end
        rescue ex
          condition_json.add_error("AST inválido: #{ex.message}")
        end
      end
    end
  end
end
