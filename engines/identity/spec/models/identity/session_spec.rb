# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Identity::Session do
  it { is_expected.to belong_to(:user) }

  describe 'criacao' do
    subject(:session) { create(:identity_session) }

    it 'gera um token e guarda so o digest' do
      expect(session.token).to be_present
      expect(session.token_digest).to eq(described_class.digest(session.token))
      expect(session.token_digest).not_to eq(session.token)
    end

    it 'expira em 30 dias' do
      freeze_time do
        expect(session.expires_at).to eq(Identity.session_ttl.from_now)
      end
    end
  end

  describe '.authenticate_by_token' do
    let!(:session) { create(:identity_session) }

    it 'encontra a sessao pelo token' do
      expect(described_class.authenticate_by_token(session.token)).to eq(session)
    end

    it 'registra o ultimo uso' do
      expect { described_class.authenticate_by_token(session.token) }
        .to change { session.reload.last_used_at }.from(nil)
    end

    it 'nao grava de novo dentro da janela de precisao' do
      described_class.authenticate_by_token(session.token)

      expect { described_class.authenticate_by_token(session.token) }
        .not_to(change { session.reload.last_used_at })
    end

    it 'ignora token em branco ou desconhecido' do
      expect(described_class.authenticate_by_token('')).to be_nil
      expect(described_class.authenticate_by_token('desconhecido')).to be_nil
    end

    it 'ignora sessao expirada' do
      expired = create(:identity_session, :expired)
      expect(described_class.authenticate_by_token(expired.token)).to be_nil
    end

    it 'ignora sessao parada alem do prazo de inatividade' do
      idle = create(:identity_session, :idle)
      expect(described_class.authenticate_by_token(idle.token)).to be_nil

      fresh = create(:identity_session)
      travel Identity.session_idle_timeout + 1.minute
      expect(described_class.authenticate_by_token(fresh.token)).to be_nil
    end

    it 'sem prazo de inatividade, vale ate expirar' do
      idle = create(:identity_session, :idle)
      allow(Identity).to receive(:session_idle_timeout).and_return(nil)

      expect(described_class.authenticate_by_token(idle.token)).to eq(idle)
    end
  end

  describe '#two_factor_verified?' do
    it 'vale so dentro da janela configurada' do
      session = create(:identity_session, :two_factor_verified)
      expect(session).to be_two_factor_verified

      travel Identity.two_factor_verification_ttl + 1.second
      expect(session).not_to be_two_factor_verified
    end

    it 'e falso se nunca validou' do
      expect(build(:identity_session)).not_to be_two_factor_verified
    end
  end
end
