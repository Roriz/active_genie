# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  # A provider name ActiveGenie can't call, in `config.providers.default` or PROVIDER_NAME.
  class InvalidProviderError < Error
    CODE = 'AG-E002'
    MESSAGE = 'Unknown provider %<provider>s. ActiveGenie can call: %<known>s.'
    FIX = <<~FIX
      Set config.providers.default (or the PROVIDER_NAME environment variable) to one of those names:

        ActiveGenie.configure do |config|
          config.providers.default = 'openai'
        end

      To call another OpenAI-compatible API, register it with:
      config.providers.add(:my_provider, api_key: ..., api_url: ..., default_model: ...).
    FIX

    def initialize(provider)
      super(provider: provider.to_s.inspect, known: Config::ProvidersConfig::BUILT_IN.keys.join(', '))
    end
  end
end
