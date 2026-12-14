# frozen_string_literal: true

require 'json'
require 'net/http'
require 'openssl'
require 'uri'

module ActiveGenie
  module Providers
    # Pure-Ruby Google Service Account OAuth2 JWT bearer token exchanger using stdlib OpenSSL.
    # Caches tokens in memory per service account email until 60s before expiry.
    module GoogleServiceAccountAuth
      DEFAULT_TOKEN_URI = 'https://oauth2.googleapis.com/token'
      CLOUD_PLATFORM_SCOPE = 'https://www.googleapis.com/auth/cloud-platform'
      GRANT_TYPE = 'urn:ietf:params:oauth:grant-type:jwt-bearer'
      REFRESH_MARGIN = 60
      TOKEN_TTL = 3600

      @cache = {}
      @mutex = Mutex.new

      class << self
        def access_token(credentials, now: Time.now)
          email = credentials['client_email']
          cached = cached_token(email, now)
          return cached if cached

          token, expires_in = exchange_jwt(credentials, now)
          store_token(email, token, now + expires_in)
          token
        end

        def reset_cache!
          @mutex.synchronize { @cache.clear }
        end

        def build_assertion(credentials, now: Time.now)
          token_uri = credentials['token_uri'] || DEFAULT_TOKEN_URI
          header = b64url({ alg: 'RS256', typ: 'JWT' }.to_json)
          claims = b64url({
            iss: credentials['client_email'],
            scope: CLOUD_PLATFORM_SCOPE,
            aud: token_uri,
            iat: now.to_i,
            exp: now.to_i + TOKEN_TTL
          }.to_json)
          signing_input = "#{header}.#{claims}"
          signature = OpenSSL::PKey::RSA.new(credentials['private_key']).sign('SHA256', signing_input)
          "#{signing_input}.#{b64url(signature)}"
        end

        private

        def cached_token(email, now)
          @mutex.synchronize do
            entry = @cache[email]
            entry[:token] if entry && entry[:expires_at] > now + REFRESH_MARGIN
          end
        end

        def store_token(email, token, expires_at)
          @mutex.synchronize { @cache[email] = { token:, expires_at: } }
        end

        def exchange_jwt(credentials, now)
          uri = URI(credentials['token_uri'] || DEFAULT_TOKEN_URI)
          response = post_form(uri, grant_type: GRANT_TYPE, assertion: build_assertion(credentials, now:))
          unless response.is_a?(Net::HTTPSuccess)
            raise ProviderUnknownError.new(provider: 'Google Vertex AI', model: 'oauth2',
                                           status: response.code, body: response.body)
          end

          parse_token_response(response.body)
        end

        def parse_token_response(raw_body)
          body = JSON.parse(raw_body)
          token = body['access_token']
          if token.to_s.empty?
            raise InvalidResponseError.new(provider: 'Google Vertex AI', model: 'oauth2',
                                           detail: 'OAuth token response missing access_token')
          end

          [token, body.fetch('expires_in', TOKEN_TTL).to_i]
        end

        def post_form(uri, form_data)
          request = Net::HTTP::Post.new(uri)
          request.set_form_data(form_data)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = (uri.scheme == 'https')
          http.verify_mode = OpenSSL::SSL::VERIFY_PEER
          http.open_timeout = 10
          http.read_timeout = 30
          http.request(request)
        end

        def b64url(data)
          [data].pack('m0').tr('+/', '-_').delete('=')
        end
      end
    end
  end
end
