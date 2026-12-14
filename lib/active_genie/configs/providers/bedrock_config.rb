# frozen_string_literal: true

require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for AWS Bedrock Converse API.
      # Supports either a Bedrock API Key (`AWS_BEARER_TOKEN_BEDROCK` / `api_key`) or IAM SigV4
      # credentials (`AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY`, optional `AWS_SESSION_TOKEN`).
      class BedrockConfig < ProviderBase
        API_KEY_ENV = 'AWS_BEARER_TOKEN_BEDROCK'
        DEFAULT_REGION = 'us-east-1'
        DEFAULT_MODEL = 'us.anthropic.claude-haiku-4-5-20251001-v1:0'
        MODEL_PATTERN = /\A(?:(?:us|eu|ap|global)\.)?(?:anthropic|amazon|meta|mistral|cohere|ai21|deepseek)\./

        def initialize(region: nil, access_key_id: nil, secret_access_key: nil, session_token: nil, **args)
          @region = region
          @access_key_id = access_key_id
          @secret_access_key = secret_access_key
          @session_token = session_token
          super(**args)
        end

        attr_writer :region, :access_key_id, :secret_access_key, :session_token

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        def access_key_id
          @access_key_id || ENV.fetch('AWS_ACCESS_KEY_ID', nil)
        end

        def secret_access_key
          @secret_access_key || ENV.fetch('AWS_SECRET_ACCESS_KEY', nil)
        end

        def session_token
          @session_token || ENV.fetch('AWS_SESSION_TOKEN', nil)
        end

        def region
          @region || ENV['AWS_REGION'] || ENV['AWS_DEFAULT_REGION'] || DEFAULT_REGION
        end

        def api_url
          @api_url || "https://bedrock-runtime.#{region}.amazonaws.com"
        end

        def default_model
          @default_model || ENV['BEDROCK_MODEL'] || DEFAULT_MODEL
        end

        def sigv4_credentials?
          !access_key_id.to_s.empty? && !secret_access_key.to_s.empty?
        end

        def valid?
          !api_url.to_s.empty? && (!api_key.to_s.empty? || sigv4_credentials?)
        end

        def valid_model?(model)
          !model.include?('/') && model.match?(MODEL_PATTERN)
        end

        def to_h
          super.merge(
            region: @region,
            access_key_id: @access_key_id,
            secret_access_key: @secret_access_key,
            session_token: @session_token
          )
        end
      end
    end
  end
end
