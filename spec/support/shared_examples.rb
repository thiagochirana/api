# frozen_string_literal: true

# Garante o contrato de erro (RFC 9457) em qualquer endpoint.
RSpec.shared_examples 'a problem response' do |status|
  it "responde #{status} em application/problem+json" do
    expect(response).to have_http_status(status)
    expect(response.media_type).to eq('application/problem+json')
    expect(json).to include(type: 'about:blank', status: Rack::Utils.status_code(status), title: be_present)
  end
end

RSpec.shared_examples 'requires authentication' do
  context 'sem token' do
    let(:headers) { {} }

    it_behaves_like 'a problem response', :unauthorized

    it 'informa o esquema de autenticacao' do
      expect(response.headers['WWW-Authenticate']).to start_with('Bearer')
    end
  end

  context 'com token invalido' do
    let(:headers) { { 'Authorization' => 'Bearer invalido' } }

    it_behaves_like 'a problem response', :unauthorized
  end
end
