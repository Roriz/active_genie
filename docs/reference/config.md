# Configuration

ActiveGenie reads its settings from a single configuration object. You can set it once globally, or override any part of it for an individual call.

## Two ways to configure

### Global

Set defaults once, at boot:

```ruby
ActiveGenie.configure do |config|
  config.providers.openai.api_key = ENV['OPENAI_API_KEY']
  config.llm.model = 'gpt-5.6-luna'
end
```

### Per call

Every module method accepts a `config:` keyword. ActiveGenie deep-merges it over the global configuration for that call only, and the global settings stay untouched:

```ruby
ActiveGenie::Extractor.call(text, schema, config: { llm: { model: 'deepseek-flash' } })
```

> [!WARNING]
> The `config:` hash is nested by section, matching the structure of the global configuration. ActiveGenie ignores keys placed at the top level. It raises no exception, and the setting never applies.
>
> ```ruby
> # Ignored. Does nothing.
> config: { model: 'deepseek-flash' }
> config: { provider_name: :deepseek }
> config: { number_of_items: 10 }
>
> # Correct.
> config: { llm: { model: 'deepseek-flash' } }
> config: { providers: { default: 'deepseek' } }
> config: { lister: { number_of_items: 10 } }
> ```

The valid top-level sections are `providers`, `llm`, `log`, `ranker`, `extractor`, and `lister`. Each is described below.

## Providers (`config.providers`)

ActiveGenie ships with fourteen built-in providers: OpenAI, Anthropic, DeepSeek, Google, OpenRouter, TrustedRouter, Local, Azure OpenAI, Mistral, xAI, Groq, Cerebras, AWS Bedrock, and Google Vertex AI. Cloud providers read their credentials from the environment automatically; `local` is opt-in so it never hijacks calls on machines without a local server.

| Provider | Key | Environment variables | Default model | Default API URL |
| :--- | :--- | :--- | :--- | :--- |
| OpenAI | `:openai` | `OPENAI_API_KEY` | `gpt-5.6-luna` | `https://api.openai.com/v1` |
| Anthropic | `:anthropic` | `ANTHROPIC_API_KEY` | `claude-haiku-5-5` | `https://api.anthropic.com` |
| DeepSeek | `:deepseek` | `DEEPSEEK_API_KEY` | `deepseek-flash` | `https://api.deepseek.com/v1` |
| Google | `:google` | `GENERATIVE_LANGUAGE_GOOGLE_API_KEY`, falling back to `GEMINI_API_KEY` | `gemini-3.8-flash` | `https://generativelanguage.googleapis.com` |
| OpenRouter | `:openrouter` | `OPENROUTER_API_KEY` (optional: `OPENROUTER_HTTP_REFERER`, `OPENROUTER_APP_TITLE`) | `openai/gpt-5.6-luna` | `https://openrouter.ai/api/v1` |
| TrustedRouter | `:trustedrouter` | `TRUSTEDROUTER_API_KEY` (optional: `TRUSTEDROUTER_APP_TITLE`) | `openai/gpt-5.6-luna` | `https://api.trustedrouter.com/v1` |
| Local | `:local` | `LOCAL_API_URL` or `OLLAMA_HOST` (optional: `LOCAL_MODEL`, `LOCAL_API_KEY`) | `llama3.2` | `http://localhost:11434/v1` |
| Azure OpenAI | `:azure` | `AZURE_OPENAI_API_KEY`, `AZURE_OPENAI_ENDPOINT`, `AZURE_OPENAI_DEPLOYMENT` (optional: `AZURE_OPENAI_API_VERSION`) | `AZURE_OPENAI_DEPLOYMENT` | `AZURE_OPENAI_ENDPOINT` |
| Mistral | `:mistral` | `MISTRAL_API_KEY` | `mistral-small-latest` | `https://api.mistral.ai/v1` |
| xAI | `:xai` | `XAI_API_KEY` | `grok-3-mini` | `https://api.x.ai/v1` |
| Groq | `:groq` | `GROQ_API_KEY` | `llama-3.3-70b-versatile` | `https://api.groq.com/openai/v1` |
| Cerebras | `:cerebras` | `CEREBRAS_API_KEY` | `llama-3.3-70b` | `https://api.cerebras.ai/v1` |
| AWS Bedrock | `:bedrock` | `AWS_BEARER_TOKEN_BEDROCK` or `AWS_ACCESS_KEY_ID` + `AWS_SECRET_ACCESS_KEY` (+ `AWS_REGION`, optional `AWS_SESSION_TOKEN`, `BEDROCK_MODEL`) | `us.anthropic.claude-haiku-4-5-20251001-v1:0` | `https://bedrock-runtime.<region>.amazonaws.com` |
| Google Vertex AI | `:vertex` | `GOOGLE_VERTEX_ACCESS_TOKEN` or `GOOGLE_APPLICATION_CREDENTIALS` / `GOOGLE_VERTEX_CREDENTIALS_JSON`, plus `GOOGLE_CLOUD_PROJECT` and optional `GOOGLE_CLOUD_LOCATION` | `gemini-3.8-flash` | `https://<location>-aiplatform.googleapis.com` |

### Choosing a provider

`config.providers.default` selects which provider to use when a call doesn't specify one. If you never set it, ActiveGenie uses the first provider that is valid (has credentials, or is configured for `:local`). If you set it to a provider without required credentials, ActiveGenie raises [`ProviderWithoutApiKeyError`](/reference/errors#ag-e007) instead of switching to another provider.

```ruby
ActiveGenie.configure do |config|
  config.providers.default = :anthropic
end
```

You usually don't need to set it. ActiveGenie resolves the provider from the model name: names containing `/` (`vendor/model`, such as `openai/gpt-5.6-luna`) route to OpenRouter, or to TrustedRouter when only TrustedRouter has a key; Bedrock IDs (`anthropic.*`, `us.anthropic.*`, `amazon.*`, `meta.*`, `mistral.*`, `deepseek.*` with `:`) route to AWS Bedrock; otherwise `gpt-*` maps to OpenAI, `claude-*` to Anthropic, `deepseek-*` to DeepSeek, `gemini-*` to Google, `mistral*`/`codestral*` to Mistral, and `grok*` to xAI. Setting a model is enough:

```ruby
# Resolves to DeepSeek automatically.
ActiveGenie::Scorer.call(text, criteria, config: { llm: { model: 'deepseek-flash' } })

# Resolves to OpenRouter automatically (never to OpenAI directly).
ActiveGenie::Scorer.call(text, criteria, config: { llm: { model: 'openai/gpt-5.6-luna' } })
```

#### TrustedRouter

TrustedRouter takes `vendor/model` names too; its models are listed at [api.trustedrouter.com/v1/models](https://api.trustedrouter.com/v1/models). When OpenRouter has a key as well, name the provider:

```ruby
ActiveGenie.configure do |config|
  config.providers.default = :trustedrouter
  config.providers.trustedrouter.api_key = ENV['TRUSTEDROUTER_API_KEY']
  config.providers.trustedrouter.default_model = 'anthropic/claude-haiku-5.5'
end
```

#### Local servers (Ollama, llama.cpp, LM Studio, vLLM)

The `:local` provider talks to any local OpenAI-compatible `/chat/completions` server without requiring an API key. It is **opt-in**: it only becomes automatically available when you set `LOCAL_API_URL`, `OLLAMA_HOST`, `LOCAL_MODEL`, any `config.providers.local.*` setting, or `config.providers.default = :local`.

```ruby
ActiveGenie.configure do |config|
  config.providers.default = :local
  config.providers.local.api_url = 'http://localhost:11434/v1' # Ollama default; llama.cpp is http://localhost:8080/v1
  config.providers.local.default_model = 'llama3.2'
end
```

If a local model rejects tool calling or replies with plain text instead of a tool call, `LocalProvider` automatically retries once with `response_format: { type: 'json_object' }` and the JSON schema attached.

#### Azure OpenAI

Azure OpenAI uses deployment-based URLs (`<endpoint>/openai/deployments/<deployment>/chat/completions?api-version=...`) and the `api-key` header. Set `api_key`, `api_url` (your resource endpoint), and `deployment` (alias for `default_model`), or the matching `AZURE_OPENAI_*` environment variables:

```ruby
ActiveGenie.configure do |config|
  config.providers.azure.api_key = ENV['AZURE_OPENAI_API_KEY']
  config.providers.azure.api_url = ENV['AZURE_OPENAI_ENDPOINT']
  config.providers.azure.deployment = 'my-gpt4o'
  config.providers.azure.api_version = '2024-10-21'
end
```

#### AWS Bedrock

AWS Bedrock uses the Converse API (`/model/<modelId>/converse`) with zero extra gems. Authenticate with either a Bedrock API key (`AWS_BEARER_TOKEN_BEDROCK`) or IAM SigV4 credentials (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, optional `AWS_SESSION_TOKEN`, and `AWS_REGION`):

```ruby
ActiveGenie.configure do |config|
  config.providers.bedrock.region = ENV.fetch('AWS_REGION', 'us-east-1')
  config.providers.bedrock.access_key_id = ENV['AWS_ACCESS_KEY_ID']
  config.providers.bedrock.secret_access_key = ENV['AWS_SECRET_ACCESS_KEY']
  # Or use a Bedrock API key instead of SigV4:
  # config.providers.bedrock.api_key = ENV['AWS_BEARER_TOKEN_BEDROCK']
end
```

#### Google Vertex AI

Google Vertex AI runs Gemini models against regional Vertex endpoints (`<location>-aiplatform.googleapis.com` or `aiplatform.googleapis.com` when `location = 'global'`) with zero extra gems. Authenticate with either a Service Account JSON (`GOOGLE_APPLICATION_CREDENTIALS` file path or `GOOGLE_VERTEX_CREDENTIALS_JSON` raw JSON, exchanged via RS256 JWT and cached in memory) or an OAuth access token (`GOOGLE_VERTEX_ACCESS_TOKEN`):

```ruby
ActiveGenie.configure do |config|
  config.providers.vertex.project_id = ENV['GOOGLE_CLOUD_PROJECT']
  config.providers.vertex.location = 'us-central1'
  config.providers.vertex.credentials_path = ENV['GOOGLE_APPLICATION_CREDENTIALS']
  # Or pass a short-lived OAuth token:
  # config.providers.vertex.access_token = ENV['GOOGLE_VERTEX_ACCESS_TOKEN']
end
```

### Provider capabilities

| Provider | Forced `tool_choice` | Auto `tool_choice` fallback | JSON-object fallback | API key required |
| :--- | :--- | :--- | :--- | :--- |
| OpenAI | Yes (`strict: true`) | Reasoning-model fallback | No | Yes |
| Anthropic | Yes (`type: 'tool'`) | No | No | Yes |
| Google | JSON schema (`response_mime_type`) | N/A | Native JSON mode | Yes |
| DeepSeek | Yes | Yes (`'auto'`) | No | Yes |
| OpenRouter | Yes | Yes (`'auto'`) | No | Yes |
| TrustedRouter | Yes | Yes (`'auto'`) | No | Yes |
| Local | Yes | Yes (`'auto'`) | Yes (`json_object`) | No |
| Azure OpenAI | Yes | Yes (`'auto'`) | No | Yes (`api-key` header) |
| Mistral | Yes | Yes (`'auto'`) | No | Yes |
| xAI | Yes | Yes (`'auto'`) | No | Yes |
| Groq | Yes | Yes (`'auto'`) | No | Yes |
| Cerebras | Yes | Yes (`'auto'`) | No | Yes |
| AWS Bedrock | Yes (`toolChoice: { tool }`) | Yes (`{ auto: {} }`) | Text JSON parse fallback | Bearer key or IAM SigV4 |
| Google Vertex AI | JSON schema (`response_mime_type`) | N/A | Native JSON mode | OAuth token or Service Account JSON |
| Custom (`providers.add`) | Yes | Yes (`'auto'`) | No | Yes (unless overridden) |

### Per-provider settings

| Setting | Type | Description |
| :--- | :--- | :--- |
| `api_key` | String | The provider's API key. Falls back to the environment variable in the table above. |
| `api_url` | String | Base URL for the API. Override to point at a proxy or compatible endpoint. |
| `default_model` | String | Model used when this provider is selected and no model is set. |
| `organization` | String | Organization identifier, where the provider supports one. |

Provider-specific settings:

| Provider | Setting | Default | Description |
| :--- | :--- | :--- | :--- |
| Anthropic | `anthropic_version` | `'2023-06-01'` | Value sent in the `anthropic-version` header. |
| OpenRouter | `http_referer` | `ENV['OPENROUTER_HTTP_REFERER']` | Optional `HTTP-Referer` attribution header. |
| OpenRouter | `app_title` | `ENV['OPENROUTER_APP_TITLE']` | Optional `X-Title` attribution header. |
| TrustedRouter | `app_title` | `ENV['TRUSTEDROUTER_APP_TITLE']` or `'ActiveGenie'` | Value sent in the `X-Title` attribution header. |
| Azure OpenAI | `api_version` | `ENV['AZURE_OPENAI_API_VERSION']` or `'2024-10-21'` | Value sent in the `api-version` query parameter. |
| Azure OpenAI | `deployment` | `ENV['AZURE_OPENAI_DEPLOYMENT']` | Alias for `default_model` (deployment name in the URL path). |
| AWS Bedrock | `region` | `ENV['AWS_REGION']`, `ENV['AWS_DEFAULT_REGION']`, or `'us-east-1'` | AWS region for endpoint URL and SigV4 credential scope. |
| AWS Bedrock | `access_key_id`, `secret_access_key`, `session_token` | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | IAM credentials for SigV4 signing (alternative to `api_key`). |
| Google Vertex AI | `project_id`, `location` | `GOOGLE_CLOUD_PROJECT` / service account JSON; `GOOGLE_CLOUD_LOCATION` or `'us-central1'` | GCP project and region (`'global'` uses `aiplatform.googleapis.com`). |
| Google Vertex AI | `credentials_path`, `credentials_json`, `access_token` | `GOOGLE_APPLICATION_CREDENTIALS`, `GOOGLE_VERTEX_CREDENTIALS_JSON`, `GOOGLE_VERTEX_ACCESS_TOKEN` | Service Account JSON (file or string/Hash) or OAuth Bearer token. |

```ruby
ActiveGenie.configure do |config|
  config.providers.openai.api_key = ENV['OPENAI_API_KEY']
  config.providers.anthropic.api_key = ENV['ANTHROPIC_API_KEY']
  config.providers.anthropic.anthropic_version = '2023-06-01'
  config.providers.deepseek.default_model = 'deepseek-v4-pro'
end
```

### Methods

- `config.providers.add(name, provider_config = nil, **options)` replaces a built-in provider's configuration or registers a custom named OpenAI-compatible provider (such as Groq, Mistral, xAI, Cerebras, Together, or an internal gateway). Pass a `ProviderBase` subclass, an instance, or keyword options (`api_key:`, `api_url:`, `default_model:`). Custom named providers are routed through `ActiveGenie::Providers::OpenaiCompatibleProvider`.
- `config.providers.remove(names)` removes providers by name (a symbol, a string, or a list), so they are never chosen for a call. Removing the provider `config.providers.default` names raises [`DefaultProviderRemovedError`](/reference/errors#ag-e008) on the next call.
- `config.providers.valid` returns the providers that currently have a usable configuration.
- `config.providers.provider_name_by_model(model)` returns the provider a given model name resolves to.

Register a custom OpenAI-compatible provider directly with keyword options:

```ruby
ActiveGenie.configure do |config|
  config.providers.add(
    :groq,
    api_key: ENV['GROQ_API_KEY'],
    api_url: 'https://api.groq.com/openai/v1',
    default_model: 'llama-3.3-70b-versatile'
  )
  config.providers.default = :groq
end
```

Or replace a built-in provider's config with a subclass (for example, to route OpenAI through a gateway and drop DeepSeek):

```ruby
class GatewayConfig < ActiveGenie::Config::Providers::OpenaiConfig
  def api_url
    @api_url || 'https://gateway.example.com/v1'
  end
end

ActiveGenie.configure do |config|
  config.providers.add(:openai, GatewayConfig)
  config.providers.openai.api_key = ENV['GATEWAY_API_KEY']
  config.providers.remove(:deepseek)
end
```

Both changes carry over to every module call. A per-call `config:` can still pass settings for a removed provider, which brings it back for that call only.

## Recommended models

Each module declares a fallback model. ActiveGenie uses it when no model and no default provider are configured, and that model's provider has credentials available.

| Module | Fallback model |
| :--- | :--- |
| `Extractor` (all strategies) | `deepseek-flash` |
| `Scorer` | `deepseek-flash` |
| `Comparator` | `claude-haiku-5-5` |
| `Lister.with_feud` | `claude-haiku-5-5` |
| `Lister.with_juries` | `deepseek-flash` |
| `Ranker` | inherits from `Scorer` and `Comparator`, which it composes |

These are defaults, not restrictions. Any model from any configured provider works. The [benchmark](/benchmark/latest) has measured pass rates per model. It was last run against the previous generation (`claude-haiku-4-5`, `gemini-3.5-flash-lite`, `deepseek-v4-flash`, `gpt-5.6-luna`).

## LLM (`config.llm`)

| Setting | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `model` | String | `nil` | Model to use. When `nil`, resolution falls through the chain below. |
| `recommended_model` | String | set per module | The model a module was tuned against. Rarely set by hand. |
| `temperature` | Numeric | `0` | Sampling randomness. ActiveGenie defaults to `0` for reproducibility. Not sent to Anthropic: current Claude models reject any value other than the default. |
| `max_tokens` | Integer | `16000` | Maximum tokens in the response (used by Anthropic). |
| `max_fibers` | Integer | `10` | Maximum concurrent in-flight requests. See [Concurrency](#concurrency). |
| `max_retries` | Integer | `nil` | Retry attempts for a failed request. |
| `retry_delay` | Numeric | `nil` | Seconds between retries. |
| `read_timeout` | Numeric | `nil` | Seconds to wait for a response body. |
| `open_timeout` | Numeric | `nil` | Seconds to wait for a connection. |

`provider_name` is readable but not writable. ActiveGenie derives it from the model name or from `config.providers.default`, so setting it has no effect.

### How a model is chosen

ActiveGenie resolves the model and provider in this order, stopping at the first that yields both:

1. Explicit configuration: `config.llm.model` together with `config.providers.default`.
2. Global default: `config.providers.default`, when no model is set.
3. Module recommendation: the module's `recommended_model`, with the provider inferred from the model name.
4. Partial inference: whichever of the two is still missing gets filled in, either the provider from the model name (or the provider whose `default_model` it is) or the provider's `default_model`.
5. Any available provider: the first one holding a valid API key, plus that provider's `default_model`.

If no provider has an API key, ActiveGenie raises [`WithoutAvailableProviderError`](/reference/errors#ag-e001). If `config.llm.model` is set but no provider is, and no credentialed provider recognises the model, it raises [`InvalidModelError`](/reference/errors#ag-e003) rather than swapping in another model: set `config.providers.default` next to a model such as `o3`. A `config.providers.default` ActiveGenie can't call raises [`InvalidProviderError`](/reference/errors#ag-e002), one without an API key raises [`ProviderWithoutApiKeyError`](/reference/errors#ag-e007), and one that was removed raises [`DefaultProviderRemovedError`](/reference/errors#ag-e008). A module's recommended model whose provider has no key is skipped, not an error.

```ruby
ActiveGenie.configure do |config|
  config.llm.model = 'deepseek-flash'
  config.llm.temperature = 0.1
  config.llm.max_tokens = 8000
  config.llm.max_retries = 3
  config.llm.retry_delay = 5
end
```

Retries and timeouts are covered in more detail on the [Observability & errors](/reference/observability) page.

## Concurrency

ActiveGenie issues LLM requests concurrently with fibers, using the `async` gem. It batches work in groups of `config.llm.max_fibers` (default `10`), and each batch finishes before the next one starts.

This applies wherever a module has independent work to parallelize. `Ranker` uses it for its scoring pass, its ELO rounds, and its free-for-all matches. Single-request modules like `Extractor` are unaffected.

```ruby
ActiveGenie.configure do |config|
  config.llm.max_fibers = 4 # lower this if you are hitting provider rate limits
end
```

Fibers are cooperative and run on one thread, so this is safe inside a background job or a request cycle. If you run several jobs in parallel, each one opens up to `max_fibers` connections of its own, so the number the provider sees is the product rather than `max_fibers` alone.

## Extractor (`config.extractor`)

| Setting | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `min_accuracy` | Integer | `70` | Confidence floor for an extracted field, on a scale of 0 to 100. |

```ruby
ActiveGenie.configure do |config|
  config.extractor.min_accuracy = 85
end
```

`Extractor.with_explanation` asks the model for a per-field `*_accuracy` confidence score (0 to 100). Any extracted field with confidence below `min_accuracy` (default `70`) is automatically omitted from `result.data`. The full confidence scores remain available in `result.metadata`.

## Lister (`config.lister`)

| Setting | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `number_of_items` | Integer | `5` | How many items to generate. |

```ruby
ActiveGenie::Lister.call(theme, config: { lister: { number_of_items: 10 } })
```

## Ranker (`config.ranker`)

| Setting | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `score_variation_threshold` | Integer | `30` | Coefficient of variation, as a percentage, that the field of players must fall below. After the scoring pass, ActiveGenie repeatedly eliminates the lowest-scoring player until the spread drops under this value. Lower it to eliminate more aggressively and run fewer head-to-head matches. |

```ruby
ActiveGenie.configure do |config|
  config.ranker.score_variation_threshold = 25
end
```

## Log (`config.log`)

| Setting | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `file_path` | String | `'log/active_genie.log'` | Main log file. |
| `fine_tune_file_path` | String | `'log/active_genie_fine_tune.log'` | Log file for fine-tuning data. |
| `output` | Proc | `->(log) { $stdout.puts log }` | Handler for each log entry. It must respond to `call`, otherwise ActiveGenie raises [`InvalidLogOutputError`](/reference/errors#ag-e004). |
| `additional_context` | Hash | `{}` | Extra key-value pairs merged into every log entry. |

Methods: `add_observer(observers: [], scope: {}, &block)`, `remove_observer(observers)`, `clear_observers`. A `scope` that isn't a Hash raises [`InvalidLogScopeError`](/reference/errors#ag-e005).

```ruby
ActiveGenie.configure do |config|
  config.log.file_path = 'log/genie.log'
  config.log.output = ->(log) { MyLogger.info(log) }
end
```

Observers and the events they receive are documented on the [Observability & errors](/reference/observability) page.
