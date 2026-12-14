# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/openai_compatible_provider'

module ActiveGenie
  module Providers
    class OpenaiCompatibleProviderTest < Minitest::Test
      URL = 'https://api.groq.com/openai/v1/chat/completions'
      FUNCTION = {
        name: 'score_function',
        description: 'Score content',
        parameters: { type: 'object', properties: { score: { type: 'integer' } } }
      }.freeze
      MESSAGES = [{ role: 'user', content: 'Score this essay' }].freeze

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_falls_back_to_auto_tool_choice_when_forced_tool_choice_is_rejected
        stub_request(:post, URL)
          .with { |req| JSON.parse(req.body)['tool_choice'].is_a?(Hash) }
          .to_return(status: 400, body: { error: { message: 'Model does not support this tool_choice' } }.to_json)

        stub_request(:post, URL)
          .with { |req| JSON.parse(req.body)['tool_choice'] == 'auto' }
          .to_return(status: 200, body: tool_response('{"score": 9}'))

        result = build_provider.function_calling(MESSAGES, FUNCTION)

        assert_equal({ 'score' => 9 }, result)
        assert_requested(:post, URL, times: 2)
      end

      def test_raises_if_auto_tool_choice_retry_also_fails
        stub_request(:post, URL)
          .to_return(status: 400, body: { error: { message: 'tool_choice unsupported' } }.to_json)

        error = assert_raises(ActiveGenie::ProviderUnknownError) { build_provider.function_calling(MESSAGES, FUNCTION) }

        assert_includes error.message, 'groq'
        assert_requested(:post, URL, times: 2)
      end

      def test_strips_markdown_code_fences_from_response_content
        body = { choices: [{ message: { content: "```json\n{\"score\": 7}\n```" } }],
                 usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 } }
        stub_request(:post, URL).to_return(status: 200, body: body.to_json)

        assert_equal({ 'score' => 7 }, build_provider.function_calling(MESSAGES, FUNCTION))
      end

      def test_raises_refusal_error_on_refusal_or_content_filter
        body = { choices: [{ message: { refusal: 'Cannot comply' } }] }
        stub_request(:post, URL).to_return(status: 200, body: body.to_json)

        error = assert_raises(ActiveGenie::RefusalError) { build_provider.function_calling(MESSAGES, FUNCTION) }

        assert_includes error.message, 'Cannot comply'

        filtered = { choices: [{ message: {}, finish_reason: 'content_filter' }] }
        stub_request(:post, URL).to_return(status: 200, body: filtered.to_json)

        assert_raises(ActiveGenie::RefusalError) { build_provider.function_calling(MESSAGES, FUNCTION) }
      end

      def test_raises_truncated_response_error_on_length_finish_reason
        body = { choices: [{ message: { content: '{"score":' }, finish_reason: 'length' }] }
        stub_request(:post, URL).to_return(status: 200, body: body.to_json)

        error = assert_raises(ActiveGenie::TruncatedResponseError) do
          build_provider.function_calling(MESSAGES, FUNCTION)
        end

        assert_includes error.message, 'groq'
      end

      def test_omits_authorization_header_when_api_key_is_blank
        stub_request(:post, URL).to_return(status: 200, body: tool_response('{"score": 5}'))

        build_provider(api_key: nil).function_calling(MESSAGES, FUNCTION)

        assert_requested(:post, URL) { |req| !req.headers.key?('Authorization') }
      end

      private

      def tool_response(arguments)
        {
          choices: [{ message: { tool_calls: [{ function: { arguments: } }] } }],
          usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 }
        }.to_json
      end

      def build_provider(api_key: 'groq_secret')
        config = Configuration.new(
          llm: { model: 'llama-3.3-70b-versatile' },
          log: {
            output: ->(_log) {},
            file_path: File.join(@dir, 'active_genie.log'),
            fine_tune_file_path: File.join(@dir, 'fine_tune.log')
          }
        )
        config.providers.add(:groq, api_key:, api_url: 'https://api.groq.com/openai/v1',
                                    default_model: 'llama-3.3-70b-versatile')
        OpenaiCompatibleProvider.new(config, provider_name: :groq)
      end
    end
  end
end
