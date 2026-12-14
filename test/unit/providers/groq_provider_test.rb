# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/groq_provider'

module ActiveGenie
  module Providers
    class GroqProviderTest < Minitest::Test
      URL = 'https://api.groq.com/openai/v1/chat/completions'

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_calls_groq_endpoint_across_all_modules
        cfg = { providers: { groq: { api_key: 'groq_secret' } } }

        stub_fixture('lister-groq.json')
        list = ActiveGenie::Lister.call('Climate impact industries', config: base_config(**cfg))

        assert_requested(:post, URL, headers: { 'Authorization' => 'Bearer groq_secret' }) do |req|
          assert_equal 'llama-3.3-70b-versatile', JSON.parse(req.body)['model']
        end
        assert_includes list.data, 'Agriculture'

        stub_fixture('comparator-groq.json')
        comp = ActiveGenie::Comparator.by_debate('Player A content', 'Player B content', 'Code quality',
                                                 config: base_config(**cfg))

        assert_equal 'Player A content', comp.data

        stub_fixture('extractor-groq.json')
        ext = ActiveGenie::Extractor.data('John Doe is a 25 year old software engineer',
                                          { name: { type: 'string' }, age: { type: 'integer' } },
                                          config: base_config(**cfg))

        assert_equal 'John Doe', ext.data['name']

        stub_fixture('scorer-groq.json')
        score = ActiveGenie::Scorer.by_jury_bench('Uses DI and SOLID', 'Code quality',
                                                  ['Senior Software Engineer', 'Code Architect'],
                                                  config: base_config(**cfg))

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
