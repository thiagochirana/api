# frozen_string_literal: true

# Estado da requisicao atual (resetado automaticamente ao fim de cada request/job).
# Sessao e usuario vem da engine de autenticacao (Identity::Current).
class Current < ActiveSupport::CurrentAttributes
  delegate :session, :user, to: 'Identity::Current'
end
