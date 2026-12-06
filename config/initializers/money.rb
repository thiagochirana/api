# frozen_string_literal: true

MoneyRails.configure do |config|
  config.default_currency = :brl
  config.rounding_mode = BigDecimal::ROUND_HALF_EVEN
  config.locale_backend = :i18n
end
