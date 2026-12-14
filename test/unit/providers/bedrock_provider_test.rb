# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/bedrock_provider'

module ActiveGenie
  module Providers
    class BedrockProviderTest < Minitest::Test
      MODEL = 'us.anthropic.claude-haiku-4-5-20251001-v1:0'
      URL = 'https://bedrock-runtime.us-east-1.amazonaws.com/model/us.anthropic.claude-haiku-4-5-20251001-v1%3A0/converse'

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_signs_converse_request_with_sigv4_and_merges_consecutive_user_messages
        stub_fixture('comparator-bedrock.json')

        result = ActiveGenie::Comparator.by_debate(
          'Player A content', 'Player B content', 'Code quality',
          config: base_config(
            providers: {
              bedrock: {
                access_key_id: 'AKIAEXAMPLE',
                secret_access_key: 'SECRET',
                session_token: 'TOKEN',
                region: 'us-east-1'
              }
            }
          )
        )

        assert_requested(:post, URL) do |req|
          assert_match(/\AAWS4-HMAC-SHA256 /, req.headers['Authorization'])
          assert_equal 'TOKEN', req.headers['X-Amz-Security-Token']
          assert req.headers.key?('X-Amz-Date')
          assert req.headers.key?('X-Amz-Content-Sha256')

          body = JSON.parse(req.body)

          assert body['system'].is_a?(Array) && !body['system'].empty?
          # Comparator sends 3 consecutive user messages; Bedrock merges them into one user turn.
          assert_equal 1, body['messages'].length
          assert_equal 'user', body['messages'].first['role']
          assert_equal 3, body['messages'].first['content'].length
          assert_equal 'comparation_through_debate', body.dig('toolConfig', 'toolChoice', 'tool', 'name')
        end

        assert_equal 'Player A content', result.data
      end

      def test_supports_bedrock_bearer_api_key_across_all_modules
        cfg = { providers: { bedrock: { api_key: 'bedrock_bearer_secret', region: 'us-east-1' } } }

        stub_fixture('lister-bedrock.json')
        list = ActiveGenie::Lister.call('Climate impact industries', config: base_config(**cfg))

        assert_requested(:post, URL, headers: { 'Authorization' => 'Bearer bedrock_bearer_secret' })
        assert_includes list.data, 'Agriculture'

        stub_fixture('extractor-bedrock.json')
        ext = ActiveGenie::Extractor.data('John Doe is a 25 year old software engineer',
                                          { name: { type: 'string' }, age: { type: 'integer' } },
                                          config: base_config(**cfg))

        assert_equal 'John Doe', ext.data['name']

        stub_fixture('scorer-bedrock.json')
        score = ActiveGenie::Scorer.by_jury_bench('Uses DI and SOLID', 'Code quality',
                                                  ['Senior Software Engineer', 'Code Architect'],
                                                  config: base_config(**cfg))

        assert_in_delta 72.5, score.data
      end

      def test_falls_back_to_auto_tool_choice_when_forced_tool_choice_is_rejected
        stub_request(:post, URL)
          .with { |req| JSON.parse(req.body).dig('toolConfig', 'toolChoice').key?('tool') }
          .to_return(status: 400, body: { message: 'This model does not support toolChoice tool' }.to_json)

        stub_request(:post, URL)
          .with { |req| JSON.parse(req.body).dig('toolConfig', 'toolChoice').key?('auto') }
          .to_return(status: 200, body: File.read("#{__dir__}/../fixtures/lister-bedrock.json"))

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { bedrock: { api_key: 'k', region: 'us-east-1' } })
        )

        assert_includes result.data, 'Agriculture'
        assert_requested(:post, URL, times: 2)
      end

      def test_raises_refusal_and_truncation_errors_for_stop_reasons
        stub_request(:post, URL).to_return(status: 200, body: { stopReason: 'guardrail_intervened' }.to_json)
        assert_raises(ActiveGenie::RefusalError) do
          ActiveGenie::Lister.call('theme', config: base_config(providers: { bedrock: { api_key: 'k' } }))
        end

        stub_request(:post, URL).to_return(status: 200, body: { stopReason: 'max_tokens' }.to_json)
        assert_raises(ActiveGenie::TruncatedResponseError) do
          ActiveGenie::Lister.call('theme', config: base_config(providers: { bedrock: { api_key: 'k' } }))
        end
      end

      private

      def stub_fixture(name)
        stub_request(:post, URL).to_return(status: 200, body: File.read("#{__dir__}/../fixtures/#{name}"))
      end

      def base_config(**extra)
        {
          log: {
            output: ->(_log) {},
            file_path: File.join(@dir, 'active_genie.log'),
            fine_tune_file_path: File.join(@dir, 'fine_tune.log')
          },
          **extra
        }
      end
    end
  end
end
