# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 5

  # O registro foi apagado antes do job rodar: nao ha o que fazer.
  discard_on ActiveJob::DeserializationError
end
