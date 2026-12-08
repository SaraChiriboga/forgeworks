class SaveGraphNode < GraphNode::SaveOperation
  permit_columns product_version_id, node_type, title, decision_ids_json, stage_id, config_json, pos_x, pos_y

  before_save do
    validate_required product_version_id, node_type, title
    validate_inclusion_of node_type, in: GraphNode::NODE_TYPES

    if vid = product_version_id.value
      if version = ProductVersionQuery.new.id(vid).first?
        unless version.draft?
          product_version_id.add_error("no se puede modificar una versión publicada")
        end
      else
        product_version_id.add_error("no existe")
      end
    end
  end
end
