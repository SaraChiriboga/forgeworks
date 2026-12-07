require "../spec_helper"

describe SaveResourceSubstitute do
  it "valida que el factor sea estrictamente mayor a cero" do
    workshop = SaveWorkshop.create!(
      name: "Taller A",
      id_gov: "1710034065001",
      category: "Carpintería",
      location: "Quito"
    )

    r1 = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Madera Roble",
      internal_name: "roble_test_1",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 1500_i64
    )

    r2 = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Madera Pino",
      internal_name: "pino_test_1",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 800_i64
    )

    SaveResourceSubstitute.create(
      resource_id: r1.id,
      substitute_id: r2.id,
      factor: 0.0
    ) do |operation, substitute|
      substitute.should be_nil
      operation.errors[:factor].should contain("el factor de conversion debe ser mayor a cero")
    end
  end

  it "impide que un recurso sea sustituto de si mismo" do
    workshop = SaveWorkshop.create!(
      name: "Taller B",
      id_gov: "1710034065001",
      category: "Floristería",
      location: "Quito"
    )

    r1 = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Rosas Rojas",
      internal_name: "rosas_test_1",
      resource_type: "perecedero",
      unit: "tallos",
      cost_cents: 50_i64
    )

    SaveResourceSubstitute.create(
      resource_id: r1.id,
      substitute_id: r1.id,
      factor: 1.0
    ) do |operation, substitute|
      substitute.should be_nil
      operation.errors[:substitute_id].should contain("el recurso alternativo no puede ser el mismo que el recurso principal")
    end
  end

  it "impide vincular sustitutos de distintos talleres" do
    w1 = SaveWorkshop.create!(
      name: "Taller Uno",
      id_gov: "1710034065001",
      category: "Carpintería",
      location: "Quito"
    )
    w2 = SaveWorkshop.create!(
      name: "Taller Dos",
      id_gov: "1710034065001",
      category: "Carpintería",
      location: "Guayaquil"
    )

    r1 = SaveResource.create!(
      workshop_id: w1.id,
      name: "Cedro 1",
      internal_name: "cedro_test_w1",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 2000_i64
    )

    r2 = SaveResource.create!(
      workshop_id: w2.id,
      name: "Cedro 2",
      internal_name: "cedro_test_w2",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 1800_i64
    )

    SaveResourceSubstitute.create(
      resource_id: r1.id,
      substitute_id: r2.id,
      factor: 1.2
    ) do |operation, substitute|
      substitute.should be_nil
      operation.errors[:substitute_id].should contain("el recurso alternativo debe pertenecer al mismo taller que el recurso principal")
    end
  end

  it "crea el recurso sustituto con exito cuando cumple todas las reglas" do
    workshop = SaveWorkshop.create!(
      name: "Taller Exitoso",
      id_gov: "1710034065001",
      category: "Carpintería",
      location: "Cuenca"
    )

    r1 = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Laurel",
      internal_name: "laurel_test",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 1200_i64
    )

    r2 = SaveResource.create!(
      workshop_id: workshop.id,
      name: "Eucalipto",
      internal_name: "eucalipto_test",
      resource_type: "consumible",
      unit: "m",
      cost_cents: 600_i64
    )

    SaveResourceSubstitute.create(
      resource_id: r1.id,
      substitute_id: r2.id,
      factor: 1.5
    ) do |operation, substitute|
      operation.errors.empty?.should be_true
      substitute.should_not be_nil
      substitute.not_nil!.factor.should eq(1.5)
      substitute.not_nil!.resource_id.should eq(r1.id)
      substitute.not_nil!.substitute_id.should eq(r2.id)
    end
  end
end
