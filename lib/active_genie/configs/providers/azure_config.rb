# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for Azure OpenAI Service.
      # Uses deployment-based URLs (`<endpoint>/openai/deployments/<deployment>/chat/completions`),
      # the `api-key` header, and an `api-version` query parameter.
      class AzureConfig < ProviderBase
        API_KEY_ENV = 'AZURE_OPENAI_API_KEY'
        DEFAULT_API_VERSION = '2024-10-21'

        def initialize(api_version: nil, deployment: nil, **args)
          @api_version = api_version
          args[:default_model] ||= deployment if deployment
          super(**args)
        end

        attr_writer :api_version

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def api_url
          @api_url || ENV.fetch('AZURE_OPENAI_ENDPOINT', nil)
        end

        def api_version
          @api_version || ENV.fetch('AZURE_OPENAI_API_VERSION', DEFAULT_API_VERSION)
        end

        def default_model
          @default_model || ENV.fetch('AZURE_OPENAI_DEPLOYMENT', nil)
        end

        alias deployment default_model
        alias deployment= default_model=

        def to_h
          super.merge(api_version: @api_version)
        end
      end
    end
  end
end
