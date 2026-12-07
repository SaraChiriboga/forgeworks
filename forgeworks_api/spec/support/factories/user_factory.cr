class UserFactory < Avram::Factory
  def initialize
    email "#{sequence("test-email")}@example.com"
    encrypted_password Authentic.generate_encrypted_password("password")
    role User::Role::Client
    name "Test"
    last_name "User"
    phone "0999999999"
  end
end

