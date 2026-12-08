class Api::Users::Delete < ApiAction
  before require_admin

  delete "/api/users/:user_id" do
    UserQuery.find(user_id).delete
    json({ message: "Usuario eliminado correctamente" })
  end
end