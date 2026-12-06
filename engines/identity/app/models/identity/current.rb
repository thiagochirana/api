# frozen_string_literal: true

module Identity
  # Sessao autenticada da requisicao atual (resetada ao fim de cada request/job).
  class Current < ActiveSupport::CurrentAttributes
    attribute :session

    delegate :user, to: :session, allow_nil: true
  end
end
