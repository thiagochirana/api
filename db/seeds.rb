# frozen_string_literal: true

# Dados para desenvolvimento local. Idempotente: pode rodar varias vezes.
# bin/rails db:seed
return unless Rails.env.development?

User.find_or_create_by!(email: 'dev@example.com') do |user|
  user.name = 'Dev'
  user.password = 'password123'
  user.email_confirmed_at = Time.current
end
