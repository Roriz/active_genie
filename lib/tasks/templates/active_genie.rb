# frozen_string_literal: true

ActiveGenie.configure do |config|
  # Built-in providers: openai, anthropic, google, deepseek, openrouter, local, azure
  # config.providers.openai.api_key = ENV['OPENAI_API_KEY']
  # config.providers.openai.organization = ENV['OPENAI_ORGANIZATION']
  # config.providers.openai.api_url = 'https://api.openai.com/v1'
  # config.providers.openrouter.api_key = ENV['OPENROUTER_API_KEY']
  # config.providers.local.api_url = 'http://localhost:11434/v1'
  # config.providers.local.default_model = 'llama3.2'
  # config.providers.azure.api_key = ENV['AZURE_OPENAI_API_KEY']
  # config.providers.azure.api_url = ENV['AZURE_OPENAI_ENDPOINT']
  # config.providers.azure.deployment = ENV['AZURE_OPENAI_DEPLOYMENT']
  # config.providers.default = 'openai' # skip it to let each module pick

  # Add a custom OpenAI-compatible provider (e.g. Groq, Mistral, xAI), replace a built-in, or drop one
  # config.providers.add(:groq, api_key: ENV['GROQ_API_KEY'], api_url: 'https://api.groq.com/openai/v1',
  #                             default_model: 'llama-3.3-70b-versatile')
  # config.providers.remove(:deepseek)

  # Logs
  # config.log.output = ->(log) { Rails.logger.info(log) } # default prints to stdout
  # config.log.add_observer(observers: [GlobalLogObserver.new])
  # config.log.add_observer(observers: [PersistUsageObserver.new], scope: { code: :llm_usage })
  # config.log.remove_observer(PersistUsageObserver.new)
  # config.log.clear_observers
end
