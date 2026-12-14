# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/local_provider'

module ActiveGenie
  module Providers
    class LocalProviderTest < Minitest::Test
      DEFAULT_URL = 'http://localhost:11434/v1/chat/completions'
      FUNCTION = {
        name: 'extract_item',
        description: 'Extract item',
        parameters: { type: 'object', properties: { title: { type: 'string' } } }
      }.freeze
      MESSAGES = [{ role: 'user', content: 'Extract title from: Ruby 3.4' }].freeze

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_calls_local_endpoint_without_authorization_header
        stub_fixture(DEFAULT_URL, 'lister-local.json')

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { default: :local })
        )

        assert_requested(:post, DEFAULT_URL) do |req|
          !req.headers.key?('Authorization') && JSON.parse(req.body)['model'] == 'llama3.2'
        end
        assert_includes result.data, 'Agriculture'
      end

      def test_falls_back_to_json_object_when_local_server_rejects_tools
        stub_request(:post, DEFAULT_URL)
          .with { |req| JSON.parse(req.body).key?('tools') }
          .to_return(status: 400, body: { error: { message: 'model does not support tools' } }.to_json)

        stub_request(:post, DEFAULT_URL)
          .with { |req| JSON.parse(req.body)['response_format'] == { 'type' => 'json_object' } }
          .to_return(
            status: 200,
            body: {
              choices: [{ message: { content: "```json\n{\"title\": \"Ruby 3.4\"}\n```" } }],
              usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 15 }
            }.to_json
          )

        result = build_provider.function_calling(MESSAGES, FUNCTION)

        assert_equal({ 'title' => 'Ruby 3.4' }, result)
        assert_requested(:post, DEFAULT_URL, times: 2)
      end

      def test_falls_back_to_json_object_when_tool_call_returns_plain_text
        stub_request(:post, DEFAULT_URL)
          .with { |req| JSON.parse(req.body).key?('tools') }
          .to_return(status: 200, body: { choices: [{ message: { content: 'Sure! The title is Ruby 3.4.' } }] }.to_json)

        stub_request(:post, DEFAULT_URL)
          .with { |req| JSON.parse(req.body)['response_format'] == { 'type' => 'json_object' } }
          .to_return(status: 200, body: { choices: [{ message: { content: '{"title": "Ruby 3.4"}' } }] }.to_json)

        result = build_provider.function_calling(MESSAGES, FUNCTION)

        assert_equal({ 'title' => 'Ruby 3.4' }, result)
      end

      def test_ollama_host_env_is_normalized_to_v1_url
        with_env('OLLAMA_HOST', '127.0.0.1:11434') do
          assert_equal 'http://127.0.0.1:11434/v1', Config::Providers::LocalConfig.new.api_url
        end

        with_env('OLLAMA_HOST', 'https://ollama.internal/v1/') do
          assert_equal 'https://ollama.internal/v1', Config::Providers::LocalConfig.new.api_url
        end
      end

      def test_works_across_comparator_extractor_and_scorer_fixtures
        custom_url = 'http://localhost:8080/v1/chat/completions'
        local_cfg = { providers: { local: { api_url: 'http://localhost:8080/v1', default_model: 'qwen2.5' } } }

        stub_fixture(custom_url, 'comparator-local.json')
        comp = ActiveGenie::Comparator.by_debate('Player A content', 'Player B content', 'Code quality',
                                                 config: base_config(**local_cfg))

        assert_equal 'Player A content', comp.data

        stub_fixture(custom_url, 'extractor-local.json')
        ext = ActiveGenie::Extractor.data('John Doe is a 25 year old software engineer',
                                          { name: { type: 'string' }, age: { type: 'integer' } },
                                          config: base_config(**local_cfg))

        assert_equal 'John Doe', ext.data['name']

        stub_fixture(custom_url, 'scorer-local.json')
        score = ActiveGenie::Scorer.by_jury_bench('Uses DI and SOLID', 'Code quality',
                                                  ['Senior Software Engineer', 'Code Architect'],
                                                  config: base_config(**local_cfg))

        assert_in_delta 72.5, score.data
      end

      private

      def stub_fixture(url, name)
        stub_request(:post, url).to_return(status: 200, body: File.read("#{__dir__}/../fixtures/#{name}"))
      end

      def build_provider
        LocalProvider.new(
          Configuration.new(base_config(llm: { model: 'llama3.2' }, providers: { default: :local }))
        )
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

      def with_env(key, value)
        previous = ENV.fetch(key, nil)
        ENV[key] = value
        yield
      ensure
        ENV[key] = previous
      end
    end
  end
end
