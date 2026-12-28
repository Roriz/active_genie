# frozen_string_literal: true

ActiveGenie.configure do |config|
  # Built-in providers: openai, anthropic, google, deepseek, openrouter, trustedrouter,
  #                     local, azure, mistral, xai, groq, cerebras, bedrock, vertex
  # config.providers.openai.api_key = ENV['OPENAI_API_KEY']
  # config.providers.openai.organization = ENV['OPENAI_ORGANIZATION']
  # config.providers.openai.api_url = 'https://api.openai.com/v1'
  # config.providers.openrouter.api_key = ENV['OPENROUTER_API_KEY']
  # config.providers.trustedrouter.api_key = ENV['TRUSTEDROUTER_API_KEY']
  # config.providers.local.api_url = 'http://localhost:11434/v1'
  # config.providers.local.default_model = 'llama3.2'
  # config.providers.azure.api_key = ENV['AZURE_OPENAI_API_KEY']
  # config.providers.azure.api_url = ENV['AZURE_OPENAI_ENDPOINT']
  # config.providers.azure.deployment = ENV['AZURE_OPENAI_DEPLOYMENT']
  # config.providers.bedrock.region = ENV['AWS_REGION']
  # config.providers.vertex.project_id = ENV['GOOGLE_CLOUD_PROJECT']
  # config.providers.default = 'openai' # skip it to let each module pick

  # Add a custom OpenAI-compatible provider (e.g. Together, Fireworks, proxy), replace a built-in, or drop one
  # config.providers.add(:together, api_key: ENV['TOGETHER_API_KEY'], api_url: 'https://api.together.xyz/v1',
  #                                 default_model: 'meta-llama/Llama-3.3-70B-Instruct-Turbo')
  # config.providers.remove(:deepseek)

  # Logs
  # config.log.output = ->(log) { Rails.logger.info(log) } # default prints to stdout
  # config.log.add_observer(observers: [GlobalLogObserver.new])
  # config.log.add_observer(observers: [PersistUsageObserver.new], scope: { code: :llm_usage })
  # config.log.remove_observer(PersistUsageObserver.new)
  # config.log.clear_observers
end
