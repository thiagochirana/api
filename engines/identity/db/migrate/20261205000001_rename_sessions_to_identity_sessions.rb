# frozen_string_literal: true

class RenameSessionsToIdentitySessions < ActiveRecord::Migration[8.1]
  def change
    rename_table :sessions, :identity_sessions
    add_column :identity_sessions, :two_factor_verified_at, :datetime
  end
end
