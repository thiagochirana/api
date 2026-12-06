# frozen_string_literal: true

module BrasilPagamentos
  class ApplicationJob < ActiveJob::Base
    queue_as { BrasilPagamentos.queue }
  end
end
