# frozen_string_literal: true

redis = { url: ENV.fetch('REDIS_URL', 'redis://localhost:6379/0') }

Sidekiq.configure_server do |config|
  config.redis = redis

  schedule = Rails.root.join('config/schedule.yml')
  if schedule.exist?
    jobs = YAML.safe_load(ERB.new(schedule.read).result) || {}
    Sidekiq::Cron::Job.load_from_hash!(jobs, source: 'schedule')
  end
end

Sidekiq.configure_client do |config|
  config.redis = redis
end
