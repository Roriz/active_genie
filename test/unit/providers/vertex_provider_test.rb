# frozen_string_literal: true

require 'openssl'
require 'tmpdir'
require_relative '../test_helper'
require_relative '../../../lib/active_genie/providers/vertex_provider'

module ActiveGenie
  module Providers
    class VertexProviderTest < Minitest::Test
      URL = 'https://us-central1-aiplatform.googleapis.com/v1/projects/my-proj/locations/us-central1/publishers/google/models/gemini-3.8-flash:generateContent'

      def setup
        @dir = Dir.mktmpdir
        GoogleServiceAccountAuth.reset_cache!
      end

      def teardown
        super # webmock/minitest resets its request registry here
        GoogleServiceAccountAuth.reset_cache!
        FileUtils.remove_entry(@dir)
      end

      def test_calls_regional_vertex_endpoint_with_access_token_across_all_modules
        cfg = { providers: { vertex: { project_id: 'my-proj', location: 'us-central1', access_token: 'ya29.tok' } } }

        stub_fixture(URL, 'lister-vertex.json')
        list = ActiveGenie::Lister.call('Climate impact industries', config: base_config(**cfg))

        assert_requested(:post, URL, headers: { 'Authorization' => 'Bearer ya29.tok' })
        assert_includes list.data, 'Agriculture/Farming'

        stub_fixture(URL, 'comparator-vertex.json')
        comp = ActiveGenie::Comparator.by_debate('Player A content', 'Player B content', 'Code quality',
                                                 config: base_config(**cfg))

        assert_equal 'Player A content', comp.data

        stub_fixture(URL, 'extractor-vertex.json')
        ext = ActiveGenie::Extractor.data('John Doe is a 25 year old software engineer',
                                          { name: { type: 'string' }, age: { type: 'integer' } },
                                          config: base_config(**cfg))

        assert_equal 'John Doe', ext.data['name']

        stub_fixture(URL, 'scorer-vertex.json')
        score = ActiveGenie::Scorer.by_jury_bench('Uses DI and SOLID', 'Code quality',
                                                  ['Senior Software Engineer', 'Code Architect'],
                                                  config: base_config(**cfg))

        assert_in_delta 80, score.data
      end

      def test_authenticates_with_service_account_json_and_infers_project_id
        rsa = OpenSSL::PKey::RSA.generate(2048)
        sa_path = File.join(@dir, 'service-account.json')
        File.write(sa_path, {
          project_id: 'sa-proj',
          client_email: 'bot@sa-proj.iam.gserviceaccount.com',
          private_key: rsa.to_pem
        }.to_json)

        global_url = 'https://aiplatform.googleapis.com/v1/projects/sa-proj/locations/global/publishers/google/models/gemini-3.8-flash:generateContent'
        stub_request(:post, GoogleServiceAccountAuth::DEFAULT_TOKEN_URI)
          .to_return(status: 200, body: { access_token: 'ya29.exchanged', expires_in: 3600 }.to_json)
        stub_fixture(global_url, 'lister-vertex.json')

        result = ActiveGenie::Lister.call(
          'Climate impact industries',
          config: base_config(providers: { vertex: { credentials_path: sa_path, location: 'global' } })
        )

        assert_requested(:post, global_url, headers: { 'Authorization' => 'Bearer ya29.exchanged' })
        assert_includes result.data, 'Agriculture/Farming'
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
    end
  end
end
