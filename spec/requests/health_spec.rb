# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'GET /up' do
  it 'responde ok quando o banco esta acessivel' do
    get '/up'

    expect(response).to have_http_status(:ok)
    expect(json).to eq(status: 'ok')
  end

  it 'responde 503 quando o banco esta fora' do
    allow(ActiveRecord::Base).to receive(:connection).and_raise(ActiveRecord::ConnectionNotEstablished)

    get '/up'

    expect(response).to have_http_status(:service_unavailable)
  end
end
