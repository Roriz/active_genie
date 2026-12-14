# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for Groq (https://api.groq.com/openai/v1).
      class GroqConfig < ProviderBase
        API_KEY_ENV = 'GROQ_API_KEY'

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://api.groq.com/openai/v1'
        end

        def default_model
          @default_model || 'llama-3.3-70b-versatile'
        end
      end
    end
  end
end
