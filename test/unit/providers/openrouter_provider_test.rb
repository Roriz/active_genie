# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/openrouter_provider'

module ActiveGenie
  module Providers
    class OpenrouterProviderTest < Minitest::Test
      URL = 'https://openrouter.ai/api/v1/chat/completions'

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_sends_optional_referer_and_title_headers_from_config
        stub_fixture('lister-openrouter.json')

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(
            providers: {
              openrouter: {
                api_key: 'or_secret',
                http_referer: 'https://example.com',
                app_title: 'MyApp'
              }
            }
          )
        )

        assert_requested(:post, URL, headers: {
                           'Authorization' => 'Bearer or_secret',
                           'HTTP-Referer' => 'https://example.com',
                           'X-Title' => 'MyApp'
                         }) do |req|
          assert_equal 'openai/gpt-5.6-luna', JSON.parse(req.body)['model']
        end
        assert_includes result.data, 'Agriculture'
      end

      def test_omits_optional_headers_when_not_configured
        stub_fixture('lister-openrouter.json')

        ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { openrouter: { api_key: 'or_secret' } })
        )

        assert_requested(:post, URL) do |req|
          !req.headers.key?('HTTP-Referer') && !req.headers.key?('X-Title')
        end
      end

      def test_works_across_comparator_extractor_and_scorer_with_slash_models
        stub_fixture('comparator-openrouter.json')
        comp = ActiveGenie::Comparator.by_debate(
          'Player A content', 'Player B content', 'Code quality',
          config: base_config(llm: { model: 'anthropic/claude-haiku-5-5' },
                              providers: { openrouter: { api_key: 'or_secret' } })
        )

        assert_equal 'Player A content', comp.data

        stub_fixture('extractor-openrouter.json')
        ext = ActiveGenie::Extractor.data(
          'John Doe is a 25 year old software engineer',
          { name: { type: 'string' }, age: { type: 'integer' }, profession: { type: 'string' } },
          config: base_config(providers: { openrouter: { api_key: 'or_secret' } })
        )

        assert_equal 'John Doe', ext.data['name']

        stub_fixture('scorer-openrouter.json')
        score = ActiveGenie::Scorer.by_jury_bench(
          'Uses DI and SOLID principles', 'Code quality', ['Senior Software Engineer', 'Code Architect'],
          config: base_config(providers: { openrouter: { api_key: 'or_secret' } })
        )

        assert_in_delta 72.5, score.data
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
