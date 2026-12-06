# frozen_string_literal: true

# Escolhe o idioma da resposta pelo header Accept-Language
# (ex.: "en-US,en;q=0.9"). Sem correspondencia, usa o idioma padrao.
module Localization
  extend ActiveSupport::Concern

  included do
    around_action :switch_locale
  end

  private

  def switch_locale(&)
    locale = locale_from_accept_language
    response.headers['Content-Language'] = locale.to_s
    I18n.with_locale(locale, &)
  end

  def locale_from_accept_language
    requested_locales.each do |tag|
      locale = match_locale(tag)
      return locale if locale
    end

    I18n.default_locale
  end

  # "en-US,en;q=0.9" -> ["en-US", "en"] (na ordem enviada pelo cliente)
  def requested_locales
    request.headers['Accept-Language'].to_s.split(',').map { |entry| entry.split(';').first.to_s.strip }
  end

  # Correspondencia exata ("pt-BR") ou so pelo idioma ("pt" -> "pt-BR").
  def match_locale(tag)
    available = I18n.available_locales.map(&:to_s)
    language = tag.split('-').first

    available.find { |locale| locale.casecmp?(tag) } ||
      available.find { |locale| locale.split('-').first.casecmp?(language) }
  end
end
