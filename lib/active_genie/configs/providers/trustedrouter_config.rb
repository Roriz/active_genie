# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for TrustedRouter (https://api.trustedrouter.com/v1).
      # Model names follow `vendor/model` (e.g. `openai/gpt-5.6-luna`, `anthropic/claude-haiku-5.5`).
      class TrustedrouterConfig < ProviderBase
        API_KEY_ENV = 'TRUSTEDROUTER_API_KEY'

        def initialize(app_title: nil, **args)
          @app_title = app_title
          super(**args)
        end

        attr_writer :app_title

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://api.trustedrouter.com/v1'
        end

        def default_model
          @default_model || 'openai/gpt-5.6-luna'
        end

        def app_title
          @app_title || ENV.fetch('TRUSTEDROUTER_APP_TITLE', 'ActiveGenie')
        end

        def valid_model?(model)
          model.include?('/')
        end

        def to_h
          super.merge(app_title: @app_title)
        end
      end
    end
  end
end
