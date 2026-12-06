# frozen_string_literal: true

class CreateBrasilPagamentosPayments < ActiveRecord::Migration[8.1]
  def change
    create_table :brasil_pagamentos_payments do |t|
      t.string :reference, null: false # external_reference enviada ao gateway
      t.string :idempotency_key, null: false
      t.string :gateway, null: false
      t.string :external_id # id no gateway (Mercado Pago: order ORD...)
      t.string :transaction_id # transacao dentro da order (Mercado Pago: PAY...)

      t.string :kind, null: false # pix, credit_card, debit_card
      t.string :status, null: false, default: 'pending'
      t.string :status_detail

      t.bigint :amount_cents, null: false
      t.bigint :refunded_cents, null: false, default: 0
      t.string :currency, null: false, default: 'BRL'
      t.integer :installments
      t.string :description

      t.text :payer, null: false # JSON cifrado (encrypts)
      t.references :payable, polymorphic: true
      t.text :metadata # JSON cifrado

      t.text :pix_qr_code # copia e cola
      t.text :pix_qr_code_image # data URI ou URL, pronto para <img src>
      t.string :pix_ticket_url
      t.text :next_action # JSON cifrado: acao pendente do comprador (3DS...)
      t.datetime :expires_at
      t.datetime :approved_at

      t.text :gateway_response # JSON cifrado
      t.text :attempts # JSON cifrado: tentativas que falharam (fallback)
      t.timestamps
    end

    add_index :brasil_pagamentos_payments, :reference, unique: true
    add_index :brasil_pagamentos_payments, %i[gateway external_id], unique: true
    add_index :brasil_pagamentos_payments, :status
  end
end
