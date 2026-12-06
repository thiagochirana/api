# frozen_string_literal: true

FactoryBot.define do
  factory :identity_session, class: 'Identity::Session' do
    user
    ip_address { Faker::Internet.ip_v4_address }
    user_agent { 'RSpec' }

    trait :expired do
      expires_at { 1.minute.ago }
    end

    trait :two_factor_verified do
      two_factor_verified_at { Time.current }
    end
  end
end
