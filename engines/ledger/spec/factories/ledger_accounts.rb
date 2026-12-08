# frozen_string_literal: true

FactoryBot.define do
  factory :ledger_account, class: 'Ledger::Account' do
    sequence(:name) { |n| "Conta #{n}" }
    kind { :asset }

    trait(:liability) { kind { :liability } }
    trait(:equity) { kind { :equity } }
    trait(:revenue) { kind { :revenue } }
    trait(:expense) { kind { :expense } }

    # Nao pode ficar negativa (carteira, caixa fisico...).
    trait :guarded do
      allow_negative_balance { false }
    end
  end
end
