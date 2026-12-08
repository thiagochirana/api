# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_06_000005) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "brasil_pagamentos_payments", force: :cascade do |t|
    t.string "reference", null: false
    t.string "idempotency_key", null: false
    t.string "gateway", null: false
    t.string "external_id"
    t.string "transaction_id"
    t.string "kind", null: false
    t.string "status", default: "pending", null: false
    t.string "status_detail"
    t.bigint "amount_cents", null: false
    t.bigint "refunded_cents", default: 0, null: false
    t.string "currency", default: "BRL", null: false
    t.integer "installments"
    t.string "description"
    t.text "payer", null: false
    t.string "payable_type"
    t.bigint "payable_id"
    t.text "metadata"
    t.text "pix_qr_code"
    t.text "pix_qr_code_image"
    t.string "pix_ticket_url"
    t.text "next_action"
    t.datetime "expires_at"
    t.datetime "approved_at"
    t.text "gateway_response"
    t.text "attempts"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["gateway", "external_id"], name: "index_brasil_pagamentos_payments_on_gateway_and_external_id", unique: true
    t.index ["payable_type", "payable_id"], name: "index_brasil_pagamentos_payments_on_payable"
    t.index ["reference"], name: "index_brasil_pagamentos_payments_on_reference", unique: true
    t.index ["status"], name: "index_brasil_pagamentos_payments_on_status"
  end

  create_table "brasil_pagamentos_webhook_events", force: :cascade do |t|
    t.string "gateway", null: false
    t.string "event_key", null: false
    t.string "topic"
    t.string "action"
    t.json "resource_ids", default: [], null: false
    t.bigint "payment_id"
    t.text "payload"
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["gateway", "event_key"], name: "index_brasil_pagamentos_webhook_events_uniqueness", unique: true
    t.index ["payment_id"], name: "index_brasil_pagamentos_webhook_events_on_payment_id"
  end

  create_table "identity_otp_credentials", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "secret", null: false
    t.datetime "enabled_at"
    t.datetime "last_used_at"
    t.json "recovery_code_digests", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_identity_otp_credentials_on_user_id", unique: true
  end

  create_table "identity_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token_digest", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "last_used_at"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "two_factor_verified_at"
    t.index ["expires_at"], name: "index_identity_sessions_on_expires_at"
    t.index ["token_digest"], name: "index_identity_sessions_on_token_digest", unique: true
    t.index ["user_id"], name: "index_identity_sessions_on_user_id"
  end

  create_table "ledger_accounts", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.bigint "parent_id"
    t.string "name", null: false
    t.string "code"
    t.string "kind", null: false
    t.string "currency", default: "BRL", null: false
    t.string "dre_line"
    t.integer "position", default: 0, null: false
    t.boolean "allow_negative_balance", default: true, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id", "code"], name: "index_ledger_accounts_codes", unique: true, where: "(code IS NOT NULL)", nulls_not_distinct: true
    t.index ["owner_type", "owner_id", "parent_id", "name"], name: "index_ledger_accounts_sibling_names", unique: true, nulls_not_distinct: true
    t.index ["parent_id"], name: "index_ledger_accounts_on_parent_id"
  end

  create_table "ledger_balance_snapshots", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.datetime "as_of", null: false
    t.bigint "balance_cents", null: false
    t.string "currency", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "as_of"], name: "index_ledger_balance_snapshots_on_account_id_and_as_of", unique: true
  end

  create_table "ledger_books", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.datetime "closed_until"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_ledger_books_on_owner_type_and_owner_id", unique: true, nulls_not_distinct: true
  end

  create_table "ledger_entries", force: :cascade do |t|
    t.bigint "transaction_id", null: false
    t.bigint "account_id", null: false
    t.bigint "amount_cents", null: false
    t.string "currency", null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "occurred_at", "id"], name: "index_ledger_entries_on_account_id_and_occurred_at_and_id"
    t.index ["transaction_id"], name: "index_ledger_entries_on_transaction_id"
  end

  create_table "ledger_periods", force: :cascade do |t|
    t.bigint "book_id", null: false
    t.datetime "closed_until", null: false
    t.datetime "closed_at", null: false
    t.string "closed_by_type"
    t.bigint "closed_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "closed_until"], name: "index_ledger_periods_on_book_id_and_closed_until", unique: true
    t.index ["closed_by_type", "closed_by_id"], name: "index_ledger_periods_on_closed_by"
  end

  create_table "ledger_tags", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "dimension", null: false
    t.string "value", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id", "dimension", "value"], name: "index_ledger_tags_uniqueness", unique: true, nulls_not_distinct: true
  end

  create_table "ledger_transaction_tags", force: :cascade do |t|
    t.bigint "transaction_id", null: false
    t.bigint "tag_id", null: false
    t.index ["tag_id"], name: "index_ledger_transaction_tags_on_tag_id"
    t.index ["transaction_id", "tag_id"], name: "index_ledger_transaction_tags_on_transaction_id_and_tag_id", unique: true
  end

  create_table "ledger_transactions", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "status", default: "posted", null: false
    t.boolean "closing", default: false, null: false
    t.datetime "occurred_at", null: false
    t.datetime "posted_at"
    t.datetime "voided_at"
    t.text "description"
    t.text "metadata"
    t.string "source_type"
    t.bigint "source_id"
    t.string "created_by_type"
    t.bigint "created_by_id"
    t.bigint "reversal_of_id"
    t.string "idempotency_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_type", "created_by_id"], name: "index_ledger_transactions_on_created_by"
    t.index ["owner_type", "owner_id", "idempotency_key"], name: "index_ledger_transactions_idempotency", unique: true, where: "(idempotency_key IS NOT NULL)", nulls_not_distinct: true
    t.index ["owner_type", "owner_id", "occurred_at"], name: "idx_on_owner_type_owner_id_occurred_at_307346796b"
    t.index ["owner_type", "owner_id"], name: "index_ledger_transactions_pending", where: "((status)::text = 'pending'::text)"
    t.index ["reversal_of_id"], name: "index_ledger_transactions_on_reversal_of_id", unique: true
    t.index ["source_type", "source_id"], name: "index_ledger_transactions_on_source"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "email_confirmed_at"
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "brasil_pagamentos_webhook_events", "brasil_pagamentos_payments", column: "payment_id", on_delete: :nullify
  add_foreign_key "identity_otp_credentials", "users", on_delete: :cascade
  add_foreign_key "identity_sessions", "users", on_delete: :cascade
  add_foreign_key "ledger_accounts", "ledger_accounts", column: "parent_id"
  add_foreign_key "ledger_balance_snapshots", "ledger_accounts", column: "account_id"
  add_foreign_key "ledger_entries", "ledger_accounts", column: "account_id"
  add_foreign_key "ledger_entries", "ledger_transactions", column: "transaction_id"
  add_foreign_key "ledger_periods", "ledger_books", column: "book_id"
  add_foreign_key "ledger_transaction_tags", "ledger_tags", column: "tag_id"
  add_foreign_key "ledger_transaction_tags", "ledger_transactions", column: "transaction_id"
  add_foreign_key "ledger_transactions", "ledger_transactions", column: "reversal_of_id"
end
