# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for local OpenAI-compatible servers (Ollama, llama.cpp `llama-server`,
      # LM Studio, vLLM). No API key is required; opt-in via `LOCAL_API_URL`, `OLLAMA_HOST`,
      # `LOCAL_MODEL`, explicit `config.providers.local.*`, or `config.providers.default = :local`.
      class LocalConfig < ProviderBase
        API_KEY_ENV = nil
        DEFAULT_API_URL = 'http://localhost:11434/v1'
        DEFAULT_MODEL = 'llama3.2'
        CONFIG_ENV_VARS = %w[LOCAL_API_URL OLLAMA_HOST LOCAL_MODEL].freeze

        def api_key
          @api_key || ENV.fetch('LOCAL_API_KEY', nil)
        end

        def api_url
          @api_url || ENV['LOCAL_API_URL'] || ollama_api_url || DEFAULT_API_URL
        end

        def default_model
          @default_model || ENV['LOCAL_MODEL'] || DEFAULT_MODEL
        end

        def requires_api_key?
          false
        end

        # Opt-in: only considered automatically available when a local endpoint or model was
        # configured, so `local` never silently hijacks calls on machines without a local server.
        def valid?
          configured? && !api_url.to_s.empty?
        end

        def configured?
          [@api_url, @default_model, @api_key].any? { |v| !v.to_s.empty? } ||
            CONFIG_ENV_VARS.any? { |var| !ENV.fetch(var, nil).to_s.empty? }
        end

        private

        def ollama_api_url
          host = ENV.fetch('OLLAMA_HOST', nil).to_s.strip
          return nil if host.empty?

          base = host.match?(%r{\Ahttps?://}) ? host : "http://#{host}"
          base = base.chomp('/')
          base.end_with?('/v1') ? base : "#{base}/v1"
        end
      end
    end
  end
end
