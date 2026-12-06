# frozen_string_literal: true

module Identity
  # Agende no app (ex.: sidekiq-cron, config/schedule.yml).
  class ExpiredSessionsCleanupJob < ApplicationJob
    def perform
      Session.expired.in_batches(of: 1_000).delete_all
    end
  end
end
