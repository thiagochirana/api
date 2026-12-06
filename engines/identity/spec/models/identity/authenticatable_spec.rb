# frozen_string_literal: true

require 'rails_helper'

# Comportamento que Identity::Authenticatable adiciona ao model de usuario.
RSpec.describe Identity::Authenticatable do
  subject(:user) { create(:user) }

  describe 'validacoes' do
    subject(:user) { build(:user) }

    it { is_expected.to validate_presence_of(:email) }
    it { is_expected.to validate_uniqueness_of(:email).ignoring_case_sensitivity }
    it { is_expected.to validate_length_of(:password).is_at_least(8) }
    it { is_expected.to have_many(:sessions).dependent(:delete_all) }
    it { is_expected.to have_one(:otp_credential).dependent(:delete) }

    it 'rejeita e-mail malformado' do
      user.email = 'nao-e-email'
      expect(user).not_to be_valid
    end

    it 'exige a senha na troca de senha' do
      persisted = User.find(create(:user).id)
      persisted.password = ''
      expect(persisted.valid?(:password_change)).to be(false)
    end
  end

  it 'normaliza o e-mail' do
    expect(User.new(email: '  Fulano@Example.COM ').email).to eq('fulano@example.com')
  end

  describe 'confirmacao de e-mail' do
    it 'envia o e-mail de confirmacao ao criar' do
      expect { create(:user) }.to have_enqueued_mail(Identity::Mailer, :email_confirmation)
    end

    it 'confirma' do
      expect { user.confirm_email! }.to change(user, :email_confirmed?).from(false).to(true)
    end

    it 'volta a exigir confirmacao e reenvia quando o e-mail muda' do
      user.confirm_email!

      expect { user.update!(email: 'novo@example.com') }
        .to have_enqueued_mail(Identity::Mailer, :email_confirmation)
      expect(user).not_to be_email_confirmed
    end

    it 'invalida o token quando o e-mail muda' do
      token = user.generate_token_for(:email_confirmation)
      user.update!(email: 'novo@example.com')

      expect(User.find_by_token_for(:email_confirmation, token)).to be_nil
    end

    it 'expira o token' do
      token = user.generate_token_for(:email_confirmation)

      travel Identity.email_confirmation_ttl + 1.second
      expect(User.find_by_token_for(:email_confirmation, token)).to be_nil
    end
  end

  describe 'troca de senha' do
    it 'encerra todas as sessoes fora de uma requisicao' do
      create_list(:identity_session, 2, user:)

      expect { user.update!(password: 'nova-senha-123') }.to change { user.sessions.count }.from(2).to(0)
    end

    it 'mantem a sessao da requisicao atual' do
      current = create(:identity_session, user:)
      create(:identity_session, user:)
      Identity::Current.session = current

      user.update!(password: 'nova-senha-123')

      expect(user.sessions.reload).to contain_exactly(current)
    ensure
      Identity::Current.reset
    end

    it 'nao mexe nas sessoes se a senha nao mudou' do
      create(:identity_session, user:)

      expect { user.update!(name: 'Outro Nome') }.not_to(change { user.sessions.count })
    end

    it 'invalida o token de redefinicao de senha' do
      token = user.password_reset_token
      user.update!(password: 'nova-senha-123')

      expect(User.find_by_password_reset_token(token)).to be_nil
    end
  end

  describe '#two_factor_enabled?' do
    it 'so com o 2FA ativado (nao pendente)' do
      expect(user.two_factor_enabled?).to be(false)

      credential = create(:identity_otp_credential, user:)
      expect(user.reload.two_factor_enabled?).to be(false)

      credential.enable!
      expect(user.reload.two_factor_enabled?).to be(true)
    end
  end
end
