# frozen_string_literal: true

require 'json'
require 'debug'
require 'minitest/autorun'
require_relative '../../lib/active_genie'

provider_name = ENV.fetch('PROVIDER_NAME', 'openai').to_s.downcase.strip

REQUIRED_ENV_KEYS = {
  'openai' => ['OPENAI_API_KEY'],
  'anthropic' => ['ANTHROPIC_API_KEY'],
  'google' => %w[GENERATIVE_LANGUAGE_GOOGLE_API_KEY GEMINI_API_KEY],
  'deepseek' => ['DEEPSEEK_API_KEY'],
  'openrouter' => ['OPENROUTER_API_KEY'],
  'trustedrouter' => ['TRUSTEDROUTER_API_KEY'],
  'azure' => ['AZURE_OPENAI_API_KEY'],
  'mistral' => ['MISTRAL_API_KEY'],
  'xai' => ['XAI_API_KEY'],
  'groq' => ['GROQ_API_KEY'],
  'cerebras' => ['CEREBRAS_API_KEY'],
  'bedrock' => %w[AWS_BEARER_TOKEN_BEDROCK AWS_ACCESS_KEY_ID],
  'vertex' => %w[GOOGLE_VERTEX_ACCESS_TOKEN GOOGLE_APPLICATION_CREDENTIALS GOOGLE_VERTEX_CREDENTIALS_JSON],
  'local' => []
}.freeze

DEFAULT_E2E_MODELS = {
  'openai' => 'gpt-5.6-luna',
  'anthropic' => 'claude-haiku-5-5',
  'google' => 'gemini-3.8-flash',
  'deepseek' => 'deepseek-flash',
  'openrouter' => 'openai/gpt-5.6-luna',
  'trustedrouter' => 'openai/gpt-5.6-luna',
  'azure' => ENV.fetch('AZURE_OPENAI_DEPLOYMENT', nil),
  'mistral' => 'mistral-small-latest',
  'xai' => 'grok-3-mini',
  'groq' => 'llama-3.3-70b-versatile',
  'cerebras' => 'llama-3.3-70b',
  'bedrock' => ENV.fetch('BEDROCK_MODEL', 'us.anthropic.claude-haiku-4-5-20251001-v1:0'),
  'vertex' => 'gemini-3.8-flash',
  'local' => ENV.fetch('LOCAL_MODEL', 'llama3.2')
}.freeze

keys = REQUIRED_ENV_KEYS[provider_name]
if keys
  unless keys.empty?
    has_key = keys.any? { |key| ENV.fetch(key, nil) && !ENV[key].strip.empty? }
    unless has_key
      raise "E2E Test Failure: Missing API key for provider '#{provider_name}'. " \
            "Please set #{keys.join(' or ')} in your environment."
    end
  end
else
  raise "E2E Test Failure: Unknown provider '#{provider_name}'. " \
        "Supported providers are: #{REQUIRED_ENV_KEYS.keys.join(', ')}"
end

selected_model = ENV['MODEL'] || DEFAULT_E2E_MODELS[provider_name]

ActiveGenie.configure do |config|
  config.providers.default = provider_name
  config.llm.model = selected_model
  config.log.output = ->(_log) {}
end

module E2EFixtureHelper
  def load_fixture(relative_path)
    fixture_path = File.join(__dir__, 'fixtures', relative_path)
    raise "Fixture file not found: #{fixture_path}" unless File.exist?(fixture_path)

    content = File.read(fixture_path)
    if relative_path.end_with?('.json')
      JSON.parse(content, symbolize_names: true)
    else
      content
    end
  end
end

module Minitest
  class Test
    include E2EFixtureHelper
  end
end
