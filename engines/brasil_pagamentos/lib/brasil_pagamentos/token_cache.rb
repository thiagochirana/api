# frozen_string_literal: true

module BrasilPagamentos
  # Cache em memoria (por processo) de tokens OAuth dos gateways.
  module TokenCache
    MARGIN = 30 # segundos: renova antes de expirar

    @tokens = {}
    @mutex = Mutex.new

    class << self
      # O bloco devolve [token, expires_in_segundos].
      def fetch(key)
        @mutex.synchronize do
          cached = @tokens[key]
          return cached[:token] if cached && cached[:expires_at] > Process.clock_gettime(Process::CLOCK_MONOTONIC)

          token, expires_in = yield
          @tokens[key] = { token:, expires_at: Process.clock_gettime(Process::CLOCK_MONOTONIC) + expires_in.to_i - MARGIN }
          token
        end
      end

      def clear
        @mutex.synchronize { @tokens.clear }
      end
    end
  end
end
