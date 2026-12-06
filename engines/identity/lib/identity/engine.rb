# frozen_string_literal: true

module Identity
  class Engine < ::Rails::Engine
    isolate_namespace Identity

    config.generators do |g|
      g.test_framework :rspec
      g.orm :active_record
    end

    # As migracoes da engine rodam junto com as do app (bin/rails db:migrate),
    # sem copia-las para db/migrate.
    initializer 'identity.append_migrations' do |app|
      unless app.root.to_s == root.to_s
        config.paths['db/migrate'].expanded.each { |path| app.config.paths['db/migrate'] << path }
      end
    end

    # Factories da engine disponiveis nos specs do app.
    initializer 'identity.factories', after: 'factory_bot.set_factory_paths' do
      FactoryBot.definition_file_paths << root.join('spec/factories') if defined?(FactoryBotRails)
    end
  end
end
