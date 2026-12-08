# frozen_string_literal: true

module Ledger
  # Historico de fechamentos: quem fechou o livro, quando e ate que data.
  # Crie com Ledger.close_period! / Ledger.close_fiscal_year!.
  class Period < ApplicationRecord
    belongs_to :book, inverse_of: :periods
    belongs_to :closed_by, polymorphic: true, optional: true

    validates :closed_until, :closed_at, presence: true
  end
end
