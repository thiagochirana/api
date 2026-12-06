# frozen_string_literal: true

# https://puma.io/puma/Puma/DSL.html
#
# RAILS_MAX_THREADS: threads por processo (lembre do pool do banco).
# WEB_CONCURRENCY: numero de processos (workers); 1 por padrao.
threads_count = ENV.fetch('RAILS_MAX_THREADS', 3)
threads threads_count, threads_count

port ENV.fetch('PORT', 3000)

workers ENV.fetch('WEB_CONCURRENCY', 1) if ENV['WEB_CONCURRENCY'].to_i > 1

plugin :tmp_restart

pidfile ENV['PIDFILE'] if ENV['PIDFILE']
