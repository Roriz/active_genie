# frozen_string_literal: true

require 'json'
require_relative 'provider_base'

module ActiveGenie
  module Config
    module Providers
      # Configuration class for Google Vertex AI (Gemini generateContent on regional Vertex endpoints).
      # Authenticates via an OAuth access token (`GOOGLE_VERTEX_ACCESS_TOKEN` / `api_key`) or a
      # Google Cloud Service Account JSON (`GOOGLE_APPLICATION_CREDENTIALS` or `GOOGLE_VERTEX_CREDENTIALS_JSON`).
      class VertexConfig < ProviderBase
        API_KEY_ENV = 'GOOGLE_VERTEX_ACCESS_TOKEN'
        DEFAULT_LOCATION = 'us-central1'
        DEFAULT_MODEL = 'gemini-3.8-flash'

        def initialize(project_id: nil, location: nil, credentials_path: nil, credentials_json: nil, **args)
          @project_id = project_id
          @location = location
          @credentials_path = credentials_path
          @credentials_json = credentials_json
          access_token = args.delete(:access_token)
          args[:api_key] ||= access_token if access_token
          super(**args)
        end

        attr_writer :project_id, :location, :credentials_path, :credentials_json

        def api_key
          @api_key || ENV.fetch(API_KEY_ENV, nil)
        end

        alias access_token api_key
        alias access_token= api_key=

        def project_id
          @project_id || ENV['GOOGLE_CLOUD_PROJECT'] || ENV['VERTEX_PROJECT_ID'] ||
            service_account_credentials&.dig('project_id')
        end

        def location
          @location || ENV['GOOGLE_CLOUD_LOCATION'] || ENV['VERTEX_LOCATION'] || DEFAULT_LOCATION
        end

        def credentials_path
          @credentials_path || ENV.fetch('GOOGLE_APPLICATION_CREDENTIALS', nil)
        end

        def credentials_json
          @credentials_json || ENV.fetch('GOOGLE_VERTEX_CREDENTIALS_JSON', nil)
        end

        def api_url
          return @api_url if @api_url

          location == 'global' ? 'https://aiplatform.googleapis.com' : "https://#{location}-aiplatform.googleapis.com"
        end

        def default_model
          @default_model || DEFAULT_MODEL
        end

        def service_account_credentials
          raw = credentials_json
          return raw.transform_keys(&:to_s) if raw.is_a?(Hash)
          return JSON.parse(raw) unless raw.to_s.empty?

          path = credentials_path
          return nil if path.to_s.empty? || !File.exist?(path)

          JSON.parse(File.read(path))
        rescue JSON::ParserError
          nil
        end

        def service_account_configured?
          creds = service_account_credentials
          creds.is_a?(Hash) && !creds['client_email'].to_s.empty? && !creds['private_key'].to_s.empty?
        end

        def valid?
          [project_id, location, api_url].none? { |v| v.to_s.empty? } &&
            (!api_key.to_s.empty? || service_account_configured?)
        end

        def to_h
          super.merge(
            project_id: @project_id,
            location: @location,
            credentials_path: @credentials_path,
            credentials_json: @credentials_json
          )
        end
      end
    end
  end
end
