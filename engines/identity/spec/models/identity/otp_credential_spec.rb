# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Identity::OtpCredential do
  subject(:credential) { create(:identity_otp_credential) }

  let(:totp) { ROTP::TOTP.new(credential.secret) }

  it { is_expected.to belong_to(:user) }

  it 'gera um segredo e guarda cifrado' do
    expect(credential.secret).to be_present
    expect(credential.ciphertext_for(:secret)).not_to include(credential.secret)
  end

  it 'gera a URI do app autenticador com o e-mail e o emissor' do
    expect(credential.provisioning_uri).to start_with('otpauth://totp/')
      .and include(ERB::Util.url_encode(credential.user.email))
      .and include("issuer=#{Identity.two_factor_issuer}")
  end

  describe '#verify' do
    it 'aceita o codigo atual' do
      expect(credential.verify(code: totp.now)).to be(true)
    end

    it 'aceita o codigo do passo anterior (relogio atrasado)' do
      expect(credential.verify(code: totp.at(30.seconds.ago))).to be(true)
    end

    it 'rejeita codigo errado ou vazio' do
      expect(credential.verify(code: '000000')).to be(false) unless totp.now == '000000'
      expect(credential.verify).to be(false)
    end

    it 'nao aceita o mesmo codigo duas vezes' do
      code = totp.now

      expect(credential.verify(code:)).to be(true)
      expect(credential.verify(code:)).to be(false)
    end
  end

  describe 'codigos de recuperacao' do
    let!(:codes) { credential.enable! }

    it 'ativa o 2FA e devolve codigos unicos' do
      expect(credential).to be_enabled
      expect(codes.size).to eq(described_class::RECOVERY_CODES)
      expect(codes.uniq.size).to eq(codes.size)
    end

    it 'guarda so o digest' do
      expect(credential.reload.recovery_code_digests).not_to include(codes.first)
    end

    it 'cada codigo vale uma vez, ignorando maiusculas e separadores' do
      code = codes.first

      expect(credential.verify(recovery_code: code.upcase.delete('-'))).to be(true)
      expect(credential.verify(recovery_code: code)).to be(false)
      expect(credential.reload.recovery_code_digests.size).to eq(described_class::RECOVERY_CODES - 1)
    end

    it 'rejeita codigo desconhecido' do
      expect(credential.verify(recovery_code: 'nao-existe')).to be(false)
    end
  end
end
