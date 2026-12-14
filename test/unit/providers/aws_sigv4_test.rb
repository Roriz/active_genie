# frozen_string_literal: true

require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/aws_sigv4'

module ActiveGenie
  module Providers
    class AwsSigv4Test < Minitest::Test
      FIXED_TIME = Time.utc(2026, 1, 15, 12, 30, 0).freeze

      def test_produces_deterministic_sigv4_headers_with_double_encoded_bedrock_model_uri
        url = 'https://bedrock-runtime.us-east-1.amazonaws.com/model/us.anthropic.claude-haiku-4-5-20251001-v1%3A0/converse'
        headers = AwsSigv4.sign(
          url:,
          body: '{"messages":[]}',
          region: 'us-east-1',
          service: 'bedrock',
          credentials: {
            access_key_id: 'AKIAEXAMPLE',
            secret_access_key: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY'
          },
          now: FIXED_TIME
        )

        assert_equal '20260115T123000Z', headers['X-Amz-Date']
        assert_equal Digest::SHA256.hexdigest('{"messages":[]}'), headers['X-Amz-Content-Sha256']
        assert_match(
          %r{\AAWS4-HMAC-SHA256 Credential=AKIAEXAMPLE/20260115/us-east-1/bedrock/aws4_request, SignedHeaders=content-type;host;x-amz-content-sha256;x-amz-date, Signature=[0-9a-f]{64}\z},
          headers['Authorization']
        )
        refute headers.key?('X-Amz-Security-Token')

        # Verify canonical URI double-encodes %3A -> %253A per AWS SigV4 spec for non-S3 services.
        assert_equal '/model/us.anthropic.claude-haiku-4-5-20251001-v1%253A0/converse',
                     AwsSigv4.canonical_uri('/model/us.anthropic.claude-haiku-4-5-20251001-v1%3A0/converse')
      end

      def test_includes_security_token_in_signed_headers_when_present
        headers = AwsSigv4.sign(
          url: 'https://bedrock-runtime.eu-west-1.amazonaws.com/model/amazon.nova-pro-v1%3A0/converse',
          body: '{}',
          region: 'eu-west-1',
          service: 'bedrock',
          credentials: {
            access_key_id: 'ASIAEXAMPLE',
            secret_access_key: 'secret',
            session_token: 'FwoGZXIvYXdzEBY'
          },
          now: FIXED_TIME
        )

        assert_equal 'FwoGZXIvYXdzEBY', headers['X-Amz-Security-Token']
        assert_includes headers['Authorization'], 'x-amz-security-token'
      end
    end
  end
end
