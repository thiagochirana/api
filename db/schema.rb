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

ActiveRecord::Schema[8.1].define(version: 2026_12_05_100002) do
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

  create_table "payments_payments", force: :cascade do |t|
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
    t.json "payer", default: {}, null: false
    t.string "payable_type"
    t.bigint "payable_id"
    t.json "metadata", default: {}, null: false
    t.text "pix_qr_code"
    t.text "pix_qr_code_image"
    t.string "pix_ticket_url"
    t.json "next_action"
    t.datetime "expires_at"
    t.datetime "approved_at"
    t.json "gateway_response"
    t.json "attempts", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["gateway", "external_id"], name: "index_payments_payments_on_gateway_and_external_id", unique: true
    t.index ["payable_type", "payable_id"], name: "index_payments_payments_on_payable"
    t.index ["reference"], name: "index_payments_payments_on_reference", unique: true
    t.index ["status"], name: "index_payments_payments_on_status"
  end

  create_table "payments_webhook_events", force: :cascade do |t|
    t.string "gateway", null: false
    t.string "event_key", null: false
    t.string "topic"
    t.string "action"
    t.json "resource_ids", default: [], null: false
    t.bigint "payment_id"
    t.json "payload", default: {}, null: false
    t.datetime "processed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["gateway", "event_key"], name: "index_payments_webhook_events_on_gateway_and_event_key", unique: true
    t.index ["payment_id"], name: "index_payments_webhook_events_on_payment_id"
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
  add_foreign_key "identity_otp_credentials", "users", on_delete: :cascade
  add_foreign_key "identity_sessions", "users", on_delete: :cascade
  add_foreign_key "payments_webhook_events", "payments_payments", column: "payment_id", on_delete: :nullify
end
