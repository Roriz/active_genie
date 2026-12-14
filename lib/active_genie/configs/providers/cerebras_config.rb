# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for Cerebras (https://api.cerebras.ai/v1).
      class CerebrasConfig < ProviderBase
        API_KEY_ENV = 'CEREBRAS_API_KEY'

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://api.cerebras.ai/v1'
        end

        def default_model
          @default_model || 'llama-3.3-70b'
        end
      end
    end
  end
end
