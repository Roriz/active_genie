# frozen_string_literal: true

require 'uri'
require_relative 'google_provider'
require_relative 'google_service_account_auth'

module ActiveGenie
  module Providers
    # Provider for Google Vertex AI (Gemini models via regional Vertex endpoints).
    # Reuses GoogleProvider's Gemini generateContent payload and response parser, swapping the
    # endpoint URL and authenticating via OAuth access token or Service Account JWT exchange.
    class VertexProvider < GoogleProvider
      LABEL = 'Google Vertex AI'

      private

      def url
        base = provider_config.api_url.chomp('/')
        project = URI.encode_uri_component(provider_config.project_id.to_s)
        location = URI.encode_uri_component(provider_config.location.to_s)
        model_id = URI.encode_uri_component(model.to_s)
        "#{base}/v1/projects/#{project}/locations/#{location}/publishers/google/models/#{model_id}:generateContent"
      end

      def headers
        { 'Authorization' => "Bearer #{bearer_token}" }
      end

      def bearer_token
        return provider_config.api_key unless provider_config.api_key.to_s.empty?

        GoogleServiceAccountAuth.access_token(provider_config.service_account_credentials)
      end

      def provider_config
        @config.providers.vertex
      end
    end
  end
end
