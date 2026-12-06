# frozen_string_literal: true

class CreateIdentityOtpCredentials < ActiveRecord::Migration[8.1]
  def change
    create_table :identity_otp_credentials do |t|
      t.references :user, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.string :secret, null: false # cifrado (Active Record Encryption)
      t.datetime :enabled_at
      t.datetime :last_used_at
      t.json :recovery_code_digests, null: false, default: []

      t.timestamps
    end
  end
end
