# frozen_string_literal: true

module Identity
  class ApplicationJob < ActiveJob::Base
    queue_as { Identity.queue }
  end
end
