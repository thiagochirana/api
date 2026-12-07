# frozen_string_literal: true

FactoryBot.define do
  factory :ledger_account, class: 'Ledger::Account' do
    sequence(:name) { |n| "Conta #{n}" }

    trait :overdraft do
      allow_negative_balance { true }
    end
  end
end
