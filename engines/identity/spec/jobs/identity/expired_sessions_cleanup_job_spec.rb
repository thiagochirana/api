# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Identity::ExpiredSessionsCleanupJob do
  it 'apaga so as sessoes expiradas' do
    active = create(:identity_session)
    create(:identity_session, :expired)
    create(:identity_session, :idle)

    described_class.perform_now

    expect(Identity::Session.all).to contain_exactly(active)
  end
end
