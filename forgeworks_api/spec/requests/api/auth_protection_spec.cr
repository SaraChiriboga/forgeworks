require "../../spec_helper"

describe "Protección de rutas y autorización API" do
  it "bloquea endpoints protegidos sin token con 401" do
    ApiClient.exec(Api::Me::Show).status_code.should eq(401)
    ApiClient.exec(Api::Users::Index).status_code.should eq(401)
    ApiClient.exec(Api::Resources::Index).status_code.should eq(401)
    ApiClient.exec(Api::Products::Index).status_code.should eq(401)
    ApiClient.exec(Api::Catalog::Index).status_code.should eq(401)
    ApiClient.exec(Api::Flows::Index).status_code.should eq(401)
    ApiClient.exec(Api::Instances::Index).status_code.should eq(401)
  end

  it "impide que un cliente elimine usuarios o acceda a endpoints de taller/admin" do
    w1 = SaveWorkshop.create!(name: "Taller Protegido", id_gov: "1710034065", category: "Carpintería", location: "Quito")
    admin = UserFactory.create &.email("admin_prot@test.com").role(User::Role::Admin).workshop_id(w1.id)
    client = UserFactory.create &.email("client_prot@test.com").role(User::Role::Client).workshop_id(nil)
    target = UserFactory.create &.email("target_prot@test.com").role(User::Role::Client).workshop_id(nil)

    # Cliente recibe 403 en endpoints de usuarios y taller
    ApiClient.auth(client).exec(Api::Users::Index).status_code.should eq(403)
    ApiClient.auth(client).exec(Api::Users::Delete.with(target.id)).status_code.should eq(403)
    ApiClient.auth(client).exec(Api::Resources::Index).status_code.should eq(403)
    ApiClient.auth(client).exec(Api::Products::Index).status_code.should eq(403)
    ApiClient.auth(client).exec(Api::Instances::Index).status_code.should eq(403)

    # El usuario objetivo sigue existiendo
    UserQuery.new.id(target.id).any?.should be_true

    # Admin sí puede eliminar al usuario objetivo
    del_res = ApiClient.auth(admin).exec(Api::Users::Delete.with(target.id))
    del_res.status_code.should eq(200)
    UserQuery.new.id(target.id).any?.should be_false
  end

  it "permite al admin editar su propio taller y bloquea editar talleres ajenos" do
    w1 = SaveWorkshop.create!(name: "Taller Propio", id_gov: "1710034065", category: "Carpintería", location: "Quito")
    w2 = SaveWorkshop.create!(name: "Taller Ajeno", id_gov: "1710034065001", category: "Flores", location: "Cuenca")

    admin1 = UserFactory.create &.email("admin_w1@test.com").role(User::Role::Admin).workshop_id(w1.id)
    staff1 = UserFactory.create &.email("staff_w1@test.com").role(User::Role::Staff).workshop_id(w1.id)

    # Admin edita su propio taller -> 200
    ok_res = ApiClient.auth(admin1).exec(
      Api::Workshops::Update.with(w1.id),
      workshop: {name: "Taller Propio Renombrado"}
    )
    ok_res.status_code.should eq(200)
    JSON.parse(ok_res.body)["name"].as_s.should eq("Taller Propio Renombrado")

    # Admin intenta editar taller ajeno -> 403
    forbidden_other = ApiClient.auth(admin1).exec(
      Api::Workshops::Update.with(w2.id),
      workshop: {name: "Hackeado"}
    )
    forbidden_other.status_code.should eq(403)

    # Staff del mismo taller intenta editar -> 403
    forbidden_staff = ApiClient.auth(staff1).exec(
      Api::Workshops::Update.with(w1.id),
      workshop: {name: "Sin Permiso"}
    )
    forbidden_staff.status_code.should eq(403)
  end

  it "evalúa predicados de rol sin recursión infinita" do
    client = UserFactory.create &.email("pred_client@test.com").role(User::Role::Client).workshop_id(nil)
    staff = UserFactory.create &.email("pred_staff@test.com").role(User::Role::Staff).workshop_id(nil)
    vendor = UserFactory.create &.email("pred_vendor@test.com").role(User::Role::Vendor).workshop_id(nil)
    admin = UserFactory.create &.email("pred_admin@test.com").role(User::Role::Admin).workshop_id(nil)

    client.client?.should be_true
    client.vendor?.should be_false
    client.staff?.should be_false

    staff.staff?.should be_true
    staff.vendor?.should be_true
    staff.admin?.should be_false

    vendor.vendor?.should be_true
    vendor.staff?.should be_true
    vendor.admin?.should be_false

    admin.admin?.should be_true
    admin.vendor?.should be_true
  end
end
