class SaveProductVersion < ProductVersion::SaveOperation
  permit_columns version_number, status, schema_snapshot, sha_hash, published_at

  before_save do
    validate_required version_number, status
    validate_inclusion_of status, in: ["draft", "published"]
  end
end