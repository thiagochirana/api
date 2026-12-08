# frozen_string_literal: true

module LedgerHelpers
  def brl(amount)
    Money.from_amount(amount, 'BRL')
  end

  # Executa num savepoint: um erro do banco desfaz so o bloco, nao o teste.
  def in_savepoint(&)
    ActiveRecord::Base.transaction(requires_new: true, &)
  end

  def sql(statement)
    ActiveRecord::Base.connection.execute(statement)
  end
end

RSpec.configure do |config|
  config.include LedgerHelpers, file_path: %r{engines/ledger/spec}
end
