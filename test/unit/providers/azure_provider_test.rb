# frozen_string_literal: true

require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/azure_provider'

module ActiveGenie
  module Providers
    class AzureProviderTest < Minitest::Test
      ENDPOINT = 'https://my-resource.openai.azure.com'
      DEPLOYMENT = 'my-gpt4o'
      DEFAULT_URL = "#{ENDPOINT}/openai/deployments/#{DEPLOYMENT}/chat/completions?api-version=2024-10-21".freeze

      def setup
        @dir = Dir.mktmpdir
      end

      def teardown
        super # webmock/minitest resets its request registry here
        FileUtils.remove_entry(@dir)
      end

      def test_uses_deployment_url_api_version_and_api_key_header
        stub_fixture(DEFAULT_URL, 'lister-azure.json')

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(
            providers: {
              azure: {
                api_key: 'azure_secret',
                api_url: "#{ENDPOINT}/",
                deployment: DEPLOYMENT
              }
            }
          )
        )

        assert_requested(:post, DEFAULT_URL, headers: { 'api-key' => 'azure_secret' }) do |req|
          !req.headers.key?('Authorization')
        end
        assert_includes result.data, 'Agriculture'
      end

      def test_supports_custom_api_version_and_environment_variables
        custom_url = "#{ENDPOINT}/openai/deployments/deploy-2/chat/completions?api-version=2025-01-01-preview"
        stub_fixture(custom_url, 'lister-azure.json')

        with_env(
          'AZURE_OPENAI_API_KEY' => 'env_secret',
          'AZURE_OPENAI_ENDPOINT' => ENDPOINT,
          'AZURE_OPENAI_DEPLOYMENT' => 'deploy-2',
          'AZURE_OPENAI_API_VERSION' => '2025-01-01-preview'
        ) do
          result = ActiveGenie::Lister.call('Climate impact industries', config: base_config)

          assert_requested(:post, custom_url, headers: { 'api-key' => 'env_secret' })
          assert_includes result.data, 'Agriculture'
        end
      end

      def test_works_across_comparator_extractor_and_scorer_fixtures
        azure_cfg = {
          providers: {
            azure: {
              api_key: 'azure_secret',
              api_url: ENDPOINT,
              default_model: DEPLOYMENT
            }
          }
        }

        stub_fixture(DEFAULT_URL, 'comparator-azure.json')
        comp = ActiveGenie::Comparator.by_debate('Player A content', 'Player B content', 'Code quality',
                                                 config: base_config(**azure_cfg))

        assert_equal 'Player A content', comp.data

        stub_fixture(DEFAULT_URL, 'extractor-azure.json')
        ext = ActiveGenie::Extractor.data('John Doe is a 25 year old software engineer',
                                          { name: { type: 'string' }, age: { type: 'integer' } },
                                          config: base_config(**azure_cfg))

        assert_equal 'John Doe', ext.data['name']

        stub_fixture(DEFAULT_URL, 'scorer-azure.json')
        score = ActiveGenie::Scorer.by_jury_bench('Uses DI and SOLID', 'Code quality',
                                                  ['Senior Software Engineer', 'Code Architect'],
                                                  config: base_config(**azure_cfg))

        assert_in_delta 72.5, score.data
      end

      private

      def stub_fixture(url, name)
        stub_request(:post, url).to_return(status: 200, body: File.read("#{__dir__}/../fixtures/#{name}"))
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

      def with_env(vars)
        previous = vars.keys.to_h { |k| [k, ENV.fetch(k, nil)] }
        vars.each { |k, v| ENV[k] = v }
        yield
      ensure
        previous.each { |k, v| ENV[k] = v }
      end
    end
  end
end
