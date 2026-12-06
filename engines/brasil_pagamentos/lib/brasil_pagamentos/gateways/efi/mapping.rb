# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Efi < Base
      # https://dev.efipay.com.br/docs/api-cobrancas/status
      CHARGE_STATUSES = {
        'new' => 'pending', 'link' => 'pending', 'waiting' => 'processing', 'identified' => 'processing',
        'approved' => 'processing', # aprovado pela operadora, ainda nao confirmado
        'paid' => 'approved', 'settled' => 'approved', 'unpaid' => 'failed', 'refunded' => 'refunded',
        'contested' => 'charged_back', 'canceled' => 'canceled', 'expired' => 'expired'
      }.freeze

      # status da cob + devolucoes -> status do pagamento.
      module PixStatus
        module_function

        def resolve(cob)
          status = cob['status'].to_s
          return 'canceled' if status.start_with?('REMOVIDA')
          return expired?(cob) ? 'expired' : 'pending' if status == 'ATIVA'
          return 'processing' unless status == 'CONCLUIDA'

          refunded(cob)
        end

        def expired?(cob)
          created = Time.zone.parse(cob.dig('calendario', 'criacao').to_s)
          created.present? && created + cob.dig('calendario', 'expiracao').to_i.seconds < Time.current
        end

        def refunded(cob)
          received = Array(cob['pix']).first || {}
          paid = BrasilPagamentos.to_cents(received['valor'] || cob.dig('valor', 'original') || 0)
          refunded = Array(received['devolucoes']).reject { it['status'] == 'NAO_REALIZADO' }
                                                  .sum { BrasilPagamentos.to_cents(it['valor']) }
          return 'approved' if refunded.zero?

          refunded >= paid ? 'refunded' : 'partially_refunded'
        end
      end

      # Corpo da cobranca de cartao (one-step).
      module Charge
        module_function

        def body(payment, token:, installments:, notification_url:)
          {
            items: [{ name: payment.description.presence || 'Pagamento', value: payment.amount_cents, amount: 1 }],
            metadata: { custom_id: payment.reference, notification_url: }.compact,
            payment: { credit_card: { installments:, payment_token: token, customer: customer(payment.payer),
                                      billing_address: payment.payer.to_h.with_indifferent_access[:address] }.compact }
          }
        end

        def customer(payer)
          payer = payer.to_h.with_indifferent_access
          document = digits(payer[:document])
          {
            name: name(payer), email: payer[:email], phone_number: digits(payer[:phone_number]).presence,
            birth: payer[:birth], cpf: (document if document.length == 11),
            juridical_person: ({ corporate_name: name(payer), cnpj: document } if document.length == 14)
          }.compact_blank
        end

        # Pix: devedor so com CPF/CNPJ e nome.
        def debtor(payer)
          payer = payer.to_h.with_indifferent_access
          document = digits(payer[:document])
          return if document.blank? || name(payer).blank?

          { (document.length == 14 ? :cnpj : :cpf) => document, nome: name(payer) }
        end

        def name(payer)
          payer[:name].presence || [payer[:first_name], payer[:last_name]].compact_blank.join(' ')
        end

        def digits(value)
          value.to_s.gsub(/\D/, '')
        end
      end
    end
  end
end
