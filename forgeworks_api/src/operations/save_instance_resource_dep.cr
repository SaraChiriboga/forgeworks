class SaveInstanceResourceDep < InstanceResourceDep::SaveOperation
  permit_columns :instance_id, :resource_id

  before_save do
    validate_required instance_id, resource_id
  end
end
