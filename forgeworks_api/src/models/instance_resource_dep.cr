class InstanceResourceDep < BaseModel
  table :instance_resource_deps do
    belongs_to instance : Instance
    belongs_to resource : Resource
  end
end
