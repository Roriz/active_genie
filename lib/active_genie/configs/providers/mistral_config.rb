# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for Mistral AI (https://api.mistral.ai/v1).
      class MistralConfig < ProviderBase
        API_KEY_ENV = 'MISTRAL_API_KEY'
        MODEL_PREFIXES = %w[mistral ministral magistral codestral pixtral].freeze

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://api.mistral.ai/v1'
        end

        def default_model
          @default_model || 'mistral-small-latest'
        end

        def valid_model?(model)
          !namespaced_model?(model) && MODEL_PREFIXES.any? { |prefix| model.include?(prefix) }
        end
      end
    end
  end
end
