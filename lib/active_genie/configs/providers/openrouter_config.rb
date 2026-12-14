# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for OpenRouter (https://openrouter.ai/api/v1).
      # Model names follow `vendor/model` (e.g. `openai/gpt-5.6-luna`, `anthropic/claude-haiku-5-5`).
      class OpenrouterConfig < ProviderBase
        API_KEY_ENV = 'OPENROUTER_API_KEY'

        def initialize(http_referer: nil, app_title: nil, **args)
          @http_referer = http_referer
          @app_title = app_title
          super(**args)
        end

        attr_writer :http_referer, :app_title

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || 'https://openrouter.ai/api/v1'
        end

        def default_model
          @default_model || 'openai/gpt-5.6-luna'
        end

        def http_referer
          @http_referer || ENV.fetch('OPENROUTER_HTTP_REFERER', nil)
        end

        def app_title
          @app_title || ENV.fetch('OPENROUTER_APP_TITLE', nil)
        end

        def valid_model?(model)
          model.include?('/')
        end

        def to_h
          super.merge(http_referer: @http_referer, app_title: @app_title)
        end
      end
    end
  end
end
