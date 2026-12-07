class MakeProductCodeUniqueWhenActive::V20261207202000 < Avram::Migrator::Migration::V1
  def migrate
    execute "DROP INDEX IF EXISTS products_workshop_id_code_index;"
    execute "CREATE UNIQUE INDEX products_workshop_id_code_active_index ON products (workshop_id, code) WHERE is_active = true;"
  end

  def rollback
    execute "DROP INDEX IF EXISTS products_workshop_id_code_active_index;"
    execute "CREATE UNIQUE INDEX products_workshop_id_code_index ON products (workshop_id, code);"
  end
end
