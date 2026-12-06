# frozen_string_literal: true

# Tabela do model configurado em Identity.user_class.
class AddEmailConfirmedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :email_confirmed_at, :datetime
  end
end
