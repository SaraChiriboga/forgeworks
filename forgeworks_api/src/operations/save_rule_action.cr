class SaveRuleAction < RuleAction::SaveOperation
  permit_columns action_type, sort_order
end
