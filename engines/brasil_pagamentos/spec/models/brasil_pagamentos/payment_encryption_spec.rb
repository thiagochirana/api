# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Payment do
  describe 'criptografia em repouso' do
    def stored_value(table, id, column)
      ActiveRecord::Base.connection.select_value("SELECT #{column} FROM #{table} WHERE id = #{id}")
    end

    let(:payment) do
      create(:brasil_pagamentos_payment,
             payer: { email: 'pagador@example.com', first_name: 'Fulana', document: '12345678909' },
             metadata: { pedido: 42 }, gateway_response: { 'payer' => { 'cpf' => '12345678909' } },
             attempts: [{ 'gateway' => 'efi', 'error' => 'cpf 12345678909 invalido' }],
             next_action: { 'redirect_url' => 'https://3ds.example.com/abc' })
    end

    %i[payer metadata gateway_response attempts next_action].each do |column|
      it "#{column}: guarda so o ciphertext" do
        stored = stored_value('brasil_pagamentos_payments', payment.id, column)

        expect(JSON.parse(stored)).to include('p', 'h') # formato do Active Record Encryption
        expect(stored).not_to include('12345678909', 'pagador@example.com', '3ds.example.com')
      end
    end

    it 'le os dados de volta pelo model' do
      payment.reload

      expect(payment.payer).to include('email' => 'pagador@example.com', 'document' => '12345678909')
      expect(payment.attempts).to contain_exactly(include('gateway' => 'efi'))
    end

    it 'mantem os defaults vazios' do
      blank = described_class.new

      expect(blank.payer).to eq({})
      expect(blank.metadata).to eq({})
      expect(blank.attempts).to eq([])
    end

    it 'cifra o payload do webhook, inclusive gravado via insert' do
      notification = BrasilPagamentos::Gateways::Notification.new(
        resource_ids: ['1'], topic: 'pix', action: nil, event_key: 'evt-1',
        payload: { 'pagador' => { 'cpf' => '12345678909' } }
      )
      event = BrasilPagamentos::WebhookEvent.record!(:fake, notification)

      expect(stored_value('brasil_pagamentos_webhook_events', event.id, :payload)).not_to include('12345678909')
      expect(event.reload.payload).to eq('pagador' => { 'cpf' => '12345678909' })
    end
  end
end
