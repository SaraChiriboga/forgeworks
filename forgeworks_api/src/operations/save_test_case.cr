class SaveTestCase < TestCase::SaveOperation
  permit_columns product_version_id, name, inputs_json, resource_overrides_json

  before_save do
    validate_required product_version_id, name
  end
end
