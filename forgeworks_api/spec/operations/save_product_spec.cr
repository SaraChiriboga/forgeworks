require "../spec_helper" # Carga la configuración de pruebas, BD de test y factories

describe SaveProduct do # Agrupa las pruebas unitarias de la operación SaveProduct
  it "crea un producto y genera automaticamente su version 1 en estado draft" do # Caso 1: creación exitosa + v1 draft
    workshop = SaveWorkshop.create!( # Crea un taller de prueba en la BD de test
      name: "Taller Carpinteria",
      id_gov: "1710034065001",
      category: "Carpintería",
      location: "Quito"
    )

    product = SaveProduct.create!( # Ejecuta SaveProduct para crear un producto válido
      workshop_id: workshop.id,
      name: "Mesa de Roble",
      code: "mesa-01", # Se pasa en minúsculas para comprobar que lo normaliza a MAYÚSCULAS
      category: "Mobiliario",
      base_price_cents: 25000_i64
    )

    product.code.should eq("MESA-01") # Verifica que el código se normalizó a mayúsculas
    product.is_active.should be_true # Verifica que el producto nace activo

    versions = ProductVersionQuery.new.product_id(product.id).results # Consulta las versiones creadas para este producto
    versions.size.should eq(1) # Debe haberse creado exactamente 1 versión automática
    versions.first.version_number.should eq(1) # La versión inicial debe ser la número 1
    versions.first.status.should eq("draft") # El estado inicial debe ser borrador (draft)
    versions.first.sha_hash.should be_nil # El hash debe iniciar vacío (nil)
    versions.first.schema_snapshot.should be_nil # El snapshot debe iniciar vacío (nil)
  end

  it "impide duplicar codigo dentro del mismo taller pero lo permite en otro taller" do # Caso 2: unicidad por taller
    w1 = SaveWorkshop.create!(name: "Taller Uno", id_gov: "1710034065001", category: "Carpintería", location: "Quito") # Taller 1
    w2 = SaveWorkshop.create!(name: "Taller Dos", id_gov: "1710034065001", category: "Floristería", location: "Guayaquil") # Taller 2

    SaveProduct.create!( # Crea el primer producto con código PRD-01 en Taller 1
      workshop_id: w1.id,
      name: "Silla Roble",
      code: "PRD-01",
      category: "Mobiliario",
      base_price_cents: 12000_i64
    )

    SaveProduct.create( # Intenta crear otro producto con el MISMO código en Taller 1
      workshop_id: w1.id,
      name: "Silla Pino",
      code: "PRD-01",
      category: "Mobiliario",
      base_price_cents: 9000_i64
    ) do |operation, product|
      product.should be_nil # Debe fallar y no guardarse
      operation.errors[:code].should contain("ya existe un producto activo con este código en tu taller") # Verifica el mensaje de error
    end

    other_product = SaveProduct.create!( # Crea un producto con el mismo código PRD-01 pero en Taller 2
      workshop_id: w2.id,
      name: "Ramo Rosas",
      code: "PRD-01",
      category: "Floristería",
      base_price_cents: 4500_i64
    )
    other_product.code.should eq("PRD-01") # Debe permitirse porque pertenece a otro taller
  end

  it "permite reutilizar un codigo si el producto anterior esta inactivo" do
    workshop = SaveWorkshop.create!(name: "Taller Reuso", id_gov: "1710034065001", category: "Carpintería", location: "Quito")
    first_prod = SaveProduct.create!(
      workshop_id: workshop.id,
      name: "Mesa Vieja",
      code: "MESA-REUSO",
      category: "Mobiliario",
      base_price_cents: 10000_i64
    )
    SaveProduct.update!(first_prod, is_active: false)

    second_prod = SaveProduct.create!(
      workshop_id: workshop.id,
      name: "Mesa Nueva",
      code: "MESA-REUSO",
      category: "Mobiliario",
      base_price_cents: 15000_i64
    )
    second_prod.code.should eq("MESA-REUSO")
    second_prod.active?.should be_true
  end

  it "rechaza un precio base negativo" do # Caso 3: validación de precio >= 0
    workshop = SaveWorkshop.create!(name: "Taller C", id_gov: "1710034065001", category: "Cerámica", location: "Cuenca") # Crea taller

    SaveProduct.create( # Intenta crear producto con precio negativo
      workshop_id: workshop.id,
      name: "Jarrón",
      code: "JAR-01",
      category: "Cerámica",
      base_price_cents: -100_i64
    ) do |operation, product|
      product.should be_nil # No debe guardarse
      operation.errors[:base_price_cents].should contain("el precio base no puede ser negativo") # Verifica el error
    end
  end

  it "al actualizar un producto no duplica la version 1" do # Caso 4: update no debe disparar creación de v1
    workshop = SaveWorkshop.create!(name: "Taller D", id_gov: "1710034065001", category: "Forja", location: "Quito") # Crea taller
    product = SaveProduct.create!( # Crea el producto (esto genera v1)
      workshop_id: workshop.id,
      name: "Candelabro",
      code: "CAN-01",
      category: "Forja",
      base_price_cents: 5500_i64
    )

    updated = SaveProduct.update!(product, name: "Candelabro Forjado") # Actualiza el nombre del producto
    updated.name.should eq("Candelabro Forjado") # Verifica el nuevo nombre
    ProductVersionQuery.new.product_id(product.id).select_count.should eq(1) # Debe seguir habiendo solo 1 versión
  end
end
