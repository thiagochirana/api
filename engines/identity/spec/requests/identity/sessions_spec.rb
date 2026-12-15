# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Sessions' do
  let(:user) { create(:user, password: 'password123') }

  describe 'POST /api/v1/sessions' do
    context 'com credenciais validas' do
      before { post '/api/v1/sessions', params: { session: { email: user.email, password: 'password123' } }, as: :json }

      it 'retorna um token que autentica as proximas requisicoes' do
        expect(response).to have_http_status(:created)
        expect(json[:data]).to include(token: be_present, expires_at: be_present, two_factor_required: false)
        expect(json[:data][:user]).to include(id: user.id)

        get '/api/v1/me', headers: { 'Authorization' => "Bearer #{json[:data][:token]}" }
        expect(response).to have_http_status(:ok)
      end
    end

    context 'com 2FA ativo' do
      before do
        enable_two_factor(user)
        post '/api/v1/sessions', params: { session: { email: user.email, password: 'password123' } }, as: :json
      end

      let(:token_headers) { { 'Authorization' => "Bearer #{json[:data][:token]}" } }

      it 'cria uma sessao pendente, que so acessa a API depois do codigo' do
        expect(json[:data]).to include(two_factor_required: true)
        headers = token_headers

        get '/api/v1/me', headers: headers
        expect(response).to have_http_status(:forbidden)
        expect(json[:code]).to eq('two_factor_required')

        post '/api/v1/two_factor_verification', params: { two_factor_verification: { code: totp_code(user) } },
                                                headers:, as: :json
        get '/api/v1/me', headers: headers
        expect(response).to have_http_status(:ok)
      end

      it 'depois do login, acoes sensiveis pedem o codigo de novo quando o prazo passa' do
        headers = { 'Authorization' => "Bearer #{user.sessions.create!(two_factor_verified_at: 1.hour.ago).token}" }

        get '/api/v1/me', headers: headers
        expect(response).to have_http_status(:ok)

        delete '/api/v1/two_factor', headers: headers
        expect(response).to have_http_status(:forbidden)
      end

      it 'a sessao pendente pode sair, mas nao encerrar outras sessoes' do
        headers = token_headers
        other = user.sessions.create!(two_factor_verified_at: Time.current)

        delete "/api/v1/sessions/#{other.id}", headers: headers
        expect(response).to have_http_status(:forbidden)

        delete '/api/v1/sessions/current', headers: headers
        expect(response).to have_http_status(:no_content)
        expect(user.sessions.pluck(:id)).to eq([other.id])
      end
    end

    context 'com senha errada' do
      before { post '/api/v1/sessions', params: { session: { email: user.email, password: 'errada' } }, as: :json }

      it_behaves_like 'a problem response', :unauthorized

      it 'nao revela se o e-mail existe' do
        expect(json[:detail]).to eq(I18n.t('identity.errors.invalid_credentials'))
      end
    end

    context 'sem senha' do
      before { post '/api/v1/sessions', params: { session: { email: user.email } }, as: :json }

      it_behaves_like 'a problem response', :unauthorized
    end
  end

  describe 'GET /api/v1/sessions' do
    let(:headers) { auth_headers(user) }

    before do
      create_list(:identity_session, 2, user:)
      create(:identity_session, :expired, user:)
      create(:identity_session) # de outro usuario
    end

    it 'lista so as sessoes ativas do usuario, paginadas' do
      get '/api/v1/sessions', headers:, params: { limit: 2 }

      expect(response).to have_http_status(:ok)
      expect(json[:data].size).to eq(2)
      expect(json[:meta][:pagination]).to include(page: 1, limit: 2, count: 3, pages: 2, next: 2)
      expect(response.headers['total-count']).to eq('3')
      expect(response.headers['link']).to include('rel="next"')
    end

    it 'marca a sessao atual' do
      get '/api/v1/sessions', headers: headers

      expect(json[:data].count { |session| session[:current] }).to eq(1)
    end

    it 'limita o tamanho da pagina' do
      get '/api/v1/sessions', headers:, params: { limit: 1_000 }

      expect(json[:meta][:pagination][:limit]).to eq(Pagy::OPTIONS[:client_limit])
    end

    it_behaves_like 'requires authentication' do
      before { get '/api/v1/sessions', headers: }
    end
  end

  describe 'DELETE /api/v1/sessions/:id' do
    let!(:headers) { auth_headers(user) }

    it 'faz logout com "current"' do
      delete '/api/v1/sessions/current', headers: headers

      expect(response).to have_http_status(:no_content)
      get '/api/v1/me', headers: headers
      expect(response).to have_http_status(:unauthorized)
    end

    it 'revoga outra sessao do proprio usuario' do
      other = create(:identity_session, user:)

      expect { delete "/api/v1/sessions/#{other.id}", headers: }.to change(Identity::Session, :count).by(-1)
      expect(response).to have_http_status(:no_content)
    end

    context 'com sessao de outro usuario' do
      before { delete "/api/v1/sessions/#{create(:identity_session).id}", headers: }

      it_behaves_like 'a problem response', :not_found
    end
  end

  describe 'chave do limite de tentativas por e-mail' do
    let(:key) { Identity::SessionsController.email_rate_limit_key(:session) }

    def key_for(params)
      controller = Identity::SessionsController.new
      controller.params = ActionController::Parameters.new(params)
      controller.instance_exec(&key)
    end

    it 'usa o hash do e-mail normalizado (nao guarda o e-mail em claro no cache)' do
      expect(key_for(session: { email: ' Ana@Example.com ' }))
        .to eq(OpenSSL::Digest::SHA256.hexdigest('ana@example.com'))
      expect(key_for({})).to eq('blank')
    end
  end
end
