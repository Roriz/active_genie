# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for xAI / Grok (https://api.x.ai/v1).
      class XaiConfig < ProviderBase
        API_KEY_ENV = 'XAI_API_KEY'

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://api.x.ai/v1'
        end

        def default_model
          @default_model || 'grok-3-mini'
        end

        def valid_model?(model)
          !namespaced_model?(model) && model.include?('grok')
        end
      end
    end
  end
end
