# frozen_string_literal: true

require 'openssl'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/google_service_account_auth'

module ActiveGenie
  module Providers
    class GoogleServiceAccountAuthTest < Minitest::Test
      TOKEN_URL = 'https://oauth2.googleapis.com/token'

      def setup
        @rsa_key = OpenSSL::PKey::RSA.generate(2048)
        @credentials = {
          'client_email' => 'svc@my-proj.iam.gserviceaccount.com',
          'private_key' => @rsa_key.to_pem,
          'token_uri' => TOKEN_URL
        }
        GoogleServiceAccountAuth.reset_cache!
      end

      def teardown
        super # webmock/minitest resets its request registry here
        GoogleServiceAccountAuth.reset_cache!
      end

      def test_builds_valid_rs256_jwt_assertion
        now = Time.utc(2026, 1, 15, 12, 0, 0)
        jwt = GoogleServiceAccountAuth.build_assertion(@credentials, now:)
        header_b64, claims_b64, sig_b64 = jwt.split('.')

        header = JSON.parse(b64url_decode(header_b64))
        claims = JSON.parse(b64url_decode(claims_b64))
        signature = b64url_decode(sig_b64)

        assert_equal({ 'alg' => 'RS256', 'typ' => 'JWT' }, header)
        assert_equal 'svc@my-proj.iam.gserviceaccount.com', claims['iss']
        assert_equal GoogleServiceAccountAuth::CLOUD_PLATFORM_SCOPE, claims['scope']
        assert_equal now.to_i + 3600, claims['exp']
        assert @rsa_key.public_key.verify('SHA256', signature, "#{header_b64}.#{claims_b64}")
      end

      def test_exchanges_jwt_and_caches_access_token
        stub_request(:post, TOKEN_URL).to_return(
          status: 200,
          body: { access_token: 'ya29.test_token', expires_in: 3600 }.to_json
        )

        first = GoogleServiceAccountAuth.access_token(@credentials)
        second = GoogleServiceAccountAuth.access_token(@credentials)

        assert_equal 'ya29.test_token', first
        assert_equal 'ya29.test_token', second
        assert_requested(:post, TOKEN_URL, times: 1)
      end

      def test_raises_provider_unknown_error_when_oauth_fails
        stub_request(:post, TOKEN_URL).to_return(status: 401, body: '{"error":"invalid_grant"}')

        assert_raises(ActiveGenie::ProviderUnknownError) do
          GoogleServiceAccountAuth.access_token(@credentials)
        end
      end

      private

      def b64url_decode(str)
        padded = str.tr('-_', '+/')
        padded += '=' * ((4 - (padded.length % 4)) % 4)
        padded.unpack1('m0')
      end
    end
  end
end
