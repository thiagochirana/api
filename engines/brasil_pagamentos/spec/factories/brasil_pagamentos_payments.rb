# frozen_string_literal: true

FactoryBot.define do
  factory :brasil_pagamentos_payment, class: 'BrasilPagamentos::Payment' do
    kind { :pix }
    gateway { 'mercado_pago' }
    amount { 100 }
    payer { { email: 'comprador@example.com' } }

    trait :card do
      kind { :credit_card }
      installments { 1 }
    end

    trait :approved do
      status { :approved }
      sequence(:external_id) { |n| "ORD#{n.to_s.rjust(6, '0')}" }
      sequence(:transaction_id) { |n| "PAY#{n.to_s.rjust(6, '0')}" }
      approved_at { Time.current }
    end
  end
end
