# Installation

## Requirements

- Ruby 3.4.0 or newer
- An API key for a supported provider (OpenAI, Anthropic, DeepSeek, Google, OpenRouter, TrustedRouter, Azure OpenAI, or any OpenAI-compatible API), or a local server (Ollama, llama.cpp, LM Studio, vLLM)

ActiveGenie has one runtime dependency, `async`, which it uses to issue provider requests concurrently.

## Install

Add it to your Gemfile:

```ruby
gem 'active_genie'
```

Then:

```shell
bundle install
```

Or install it directly:

```shell
gem install active_genie
```

## Configure

ActiveGenie reads API keys from the environment, so the minimum setup is to export one:

```shell
export OPENAI_API_KEY="sk-..."
```

That's enough to start:

```ruby
require 'active_genie'

ActiveGenie::Extractor.call("Nike Air Max 90 - $199.99", { brand: { type: 'string' } }).data
# => { brand: "Nike" }
```

Each provider has its own environment variable:

| Provider | Environment variable |
| :--- | :--- |
| OpenAI | `OPENAI_API_KEY` |
| Anthropic | `ANTHROPIC_API_KEY` |
| DeepSeek | `DEEPSEEK_API_KEY` |
| Google | `GENERATIVE_LANGUAGE_GOOGLE_API_KEY`, falling back to `GEMINI_API_KEY` |
| OpenRouter | `OPENROUTER_API_KEY` |
| [TrustedRouter](https://trustedrouter.com/console/api-keys?utm_source=activegenie) | `TRUSTEDROUTER_API_KEY` |
| Azure OpenAI | `AZURE_OPENAI_API_KEY`, `AZURE_OPENAI_ENDPOINT`, `AZURE_OPENAI_DEPLOYMENT` |
| Mistral | `MISTRAL_API_KEY` |
| xAI | `XAI_API_KEY` |
| Groq | `GROQ_API_KEY` |
| Cerebras | `CEREBRAS_API_KEY` |
| AWS Bedrock | `AWS_BEARER_TOKEN_BEDROCK` or `AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY` (+ `AWS_REGION`) |
| Google Vertex AI | `GOOGLE_VERTEX_ACCESS_TOKEN` or `GOOGLE_APPLICATION_CREDENTIALS` + `GOOGLE_CLOUD_PROJECT` |
| Local (Ollama, llama.cpp, LM Studio, vLLM) | `LOCAL_API_URL` or `OLLAMA_HOST` (no API key required) |

To set keys explicitly, or to change any other default, use a configuration block somewhere in your boot sequence:

```ruby
require 'active_genie'

ActiveGenie.configure do |config|
  config.providers.openai.api_key = ENV['OPENAI_API_KEY']
  config.providers.default = :openai
end
```

See [Configuration](/reference/config) for the full set of options.

## Rails

The steps above work unchanged in Rails. If you'd like a commented initializer to start from, ActiveGenie ships a Rake task that writes one.

Load the tasks in your `Rakefile`:

```ruby
ActiveGenie.load_tasks
```

Then generate the initializer:

```shell
bundle exec rake active_genie:install
```

This writes `config/initializers/active_genie.rb` if it does not already exist (existing files are skipped). Because the task assumes a Rails app layout, everywhere else you can put your configuration block wherever you boot the application.

## Verify

```ruby
require 'active_genie'

ActiveGenie::Comparator.call("a fresh apple", "a rotten apple", "which is better to eat?").data
# => "a fresh apple"
```

If you have not set a key for any provider, the call raises `ActiveGenie::WithoutAvailableProviderError` ([AG-E001](/reference/errors#ag-e001)). See [Errors](/reference/errors) for every error ActiveGenie raises and how to fix it.

## Next steps

- [Quickstart](/introduction/quickstart) walks through the five modules with working examples.
- [What is ActiveGenie?](/introduction/what-is-active-genie) explains the design and the guarantees behind it.
- [Configuration](/reference/config) documents providers, models, retries, and concurrency.
