# frozen_string_literal: true

require 'uri'
require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for Azure OpenAI Service using deployment URLs, `api-version`, and the `api-key` header.
    class AzureProvider < OpenaiCompatibleProvider
      LABEL = 'Azure OpenAI'

      private

      def provider_name
        :azure
      end

      def url
        base = provider_config.api_url.chomp('/')
        deployment = URI.encode_uri_component(model.to_s)
        version = URI.encode_uri_component(provider_config.api_version.to_s)
        "#{base}/openai/deployments/#{deployment}/chat/completions?api-version=#{version}"
      end

      def headers
        {
          'api-key' => provider_config.api_key,
          'Content-Type' => 'application/json'
        }.compact
      end
    end
  end
end
