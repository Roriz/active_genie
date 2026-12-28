# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/trustedrouter_provider'

module ActiveGenie
  module Providers
    class TrustedrouterProviderTest < Minitest::Test
      URL = 'https://api.trustedrouter.com/v1/chat/completions'

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_sends_its_key_default_model_and_title
        stub_fixture('lister-trustedrouter.json')

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { trustedrouter: { api_key: 'tr_secret' } })
        )

        assert_requested(:post, URL, headers: { 'Authorization' => 'Bearer tr_secret',
                                                'X-Title' => 'ActiveGenie' }) do |req|
          assert_equal 'openai/gpt-5.6-luna', JSON.parse(req.body)['model']
        end
        assert_includes result.data, 'Agriculture'
      end

      def test_sends_the_title_from_config
        stub_fixture('lister-trustedrouter.json')

        ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { trustedrouter: { api_key: 'tr_secret', app_title: 'MyApp' } })
        )

        assert_requested(:post, URL, headers: { 'X-Title' => 'MyApp' })
      end

      def test_works_across_comparator_extractor_and_scorer_with_slash_models
        stub_fixture('comparator-trustedrouter.json')
        comp = ActiveGenie::Comparator.by_debate(
          'Player A content', 'Player B content', 'Code quality',
          config: base_config(llm: { model: 'anthropic/claude-haiku-5.5' },
                              providers: { trustedrouter: { api_key: 'tr_secret' } })
        )

        assert_equal 'Player A content', comp.data

        stub_fixture('extractor-trustedrouter.json')
        ext = ActiveGenie::Extractor.data(
          'John Doe is a 25 year old software engineer',
          { name: { type: 'string' }, age: { type: 'integer' }, profession: { type: 'string' } },
          config: base_config(providers: { trustedrouter: { api_key: 'tr_secret' } })
        )

        assert_equal 'John Doe', ext.data['name']

        stub_fixture('scorer-trustedrouter.json')
        score = ActiveGenie::Scorer.by_jury_bench(
          'Uses DI and SOLID principles', 'Code quality', ['Senior Software Engineer', 'Code Architect'],
          config: base_config(providers: { trustedrouter: { api_key: 'tr_secret' } })
        )

        assert_in_delta 72.5, score.data
      end

      def test_slash_models_go_to_openrouter_when_both_have_a_key_unless_it_is_the_default
        stub_request(:post, 'https://openrouter.ai/api/v1/chat/completions')
          .to_return(status: 200, body: fixture('lister-openrouter.json'))
        stub_fixture('lister-trustedrouter.json')
        keys = { openrouter: { api_key: 'or_secret' }, trustedrouter: { api_key: 'tr_secret' } }
        llm = { model: 'openai/gpt-5.6-luna' }

        ActiveGenie::Lister.call('theme', config: base_config(llm:, providers: keys))

        assert_requested(:post, 'https://openrouter.ai/api/v1/chat/completions',
                         headers: { 'Authorization' => 'Bearer or_secret' })
        assert_not_requested(:post, URL)

        ActiveGenie::Lister.call('theme', config: base_config(llm:, providers: { default: :trustedrouter, **keys }))

        assert_requested(:post, URL, headers: { 'Authorization' => 'Bearer tr_secret' })
      end

      private

      def stub_fixture(name)
        stub_request(:post, URL).to_return(status: 200, body: fixture(name))
      end

      def fixture(name) = File.read("#{__dir__}/../fixtures/#{name}")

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
