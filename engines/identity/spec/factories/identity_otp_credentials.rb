# frozen_string_literal: true

FactoryBot.define do
  factory :identity_otp_credential, class: 'Identity::OtpCredential' do
    user

    trait :enabled do
      enabled_at { Time.current }
    end
  end
end
