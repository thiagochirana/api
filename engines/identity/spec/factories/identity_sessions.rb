# frozen_string_literal: true

FactoryBot.define do
  factory :identity_session, class: 'Identity::Session' do
    user
    ip_address { Faker::Internet.ip_v4_address }
    user_agent { 'RSpec' }

    trait :expired do
      expires_at { 1.minute.ago }
    end

    # Parada alem do prazo de inatividade (Identity.session_idle_timeout).
    trait :idle do
      last_used_at { Identity.session_idle_timeout.ago - 1.minute }
    end

    trait :two_factor_verified do
      two_factor_verified_at { Time.current }
    end
  end
end
