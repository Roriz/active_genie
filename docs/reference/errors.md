# Errors

Every error ActiveGenie raises inherits `ActiveGenie::Error`, which inherits `StandardError`, and has
a stable code. Codes are never reused, so you can log, alert and group failures by them. Each
message says what went wrong, with the values involved, then how to fix it, then links its entry on
this page:

```text
No provider has an API key, so ActiveGenie has no model to call.

How to fix:
  Set the API key of at least one provider, ...

Docs: https://activegenie.ai/reference/errors#ag-e001
```

```ruby
begin
  ActiveGenie::Scorer.call(text, criteria)
rescue ActiveGenie::ProviderTransientError => e
  RetryLaterJob.perform_later(text, criteria) # rate limits and outages, after every retry
rescue ActiveGenie::Error => e
  Rails.logger.error(code: e.code, error: e.message)
  raise
end
```

`e.code` (and `ActiveGenie::ProviderTransientError.code`) returns the code, for example `"AG-E102"`.
The codes come in three groups: `AG-E0xx` for configuration, `AG-E1xx` for provider calls and
`AG-E2xx` for the eval engine (`ActiveGenie::Eval`). Every eval error also inherits
`ActiveGenie::Eval::Error`.

| Code | Class | Raised when |
| :--- | :--- | :--- |
| [AG-E001](#ag-e001) | `WithoutAvailableProviderError` | No provider has an API key. |
| [AG-E002](#ag-e002) | `InvalidProviderError` | A provider name ActiveGenie can't call. |
| [AG-E003](#ag-e003) | `InvalidModelError` | `config.llm.model` names a model no credentialed provider runs. |
| [AG-E004](#ag-e004) | `InvalidLogOutputError` | `config.log.output` doesn't respond to `call`. |
| [AG-E005](#ag-e005) | `InvalidLogScopeError` | `add_observer` got a scope that isn't a Hash. |
| [AG-E006](#ag-e006) | `CallNotImplementedError` | A `BaseModule` subclass doesn't define `call`. |
| [AG-E007](#ag-e007) | `ProviderWithoutApiKeyError` | `config.providers.default` names a provider with no API key. |
| [AG-E008](#ag-e008) | `DefaultProviderRemovedError` | `config.providers.default` names a provider `config.providers.remove` took out. |
| [AG-E101](#ag-e101) | `ProviderUnknownError` | The provider answered with an HTTP error a retry won't fix. |
| [AG-E102](#ag-e102) | `ProviderTransientError` | A 408, 429 or 5xx still failing after every retry. |
| [AG-E103](#ag-e103) | `ProviderConnectionError` | The network failed on every attempt. |
| [AG-E104](#ag-e104) | `RefusalError` | The provider declined the request or blocked the answer. |
| [AG-E105](#ag-e105) | `InvalidResponseError` | The answer has no usable tool call, text or JSON. |
| [AG-E106](#ag-e106) | `TruncatedResponseError` | The answer was cut off at the token limit. |
| [AG-E201](#ag-e201) | `Eval::ConfigMissingError` | `evals/config.yml` doesn't exist. |
| [AG-E202](#ag-e202) | `Eval::ConfigSyntaxError` | `evals/config.yml` isn't valid YAML. |
| [AG-E203](#ag-e203) | `Eval::DefineOutsideLoadError` | `Eval.define` ran outside an `evals/<name>/<checkpoint>/eval.rb`. |
| [AG-E204](#ag-e204) | `Eval::EvalNameMismatchError` | An `eval.rb` defines an eval not named after its folder. |
| [AG-E205](#ag-e205) | `Eval::UnknownEvalError` | `EVAL=` names an eval that doesn't exist. |
| [AG-E206](#ag-e206) | `Eval::InvalidEvalNameError` | A new eval's name isn't snake_case. |
| [AG-E207](#ag-e207) | `Eval::InvalidVariantNameError` | A variant's name isn't snake_case. |
| [AG-E208](#ag-e208) | `Eval::VariantWithoutBlockError` | A variant has no block. |
| [AG-E209](#ag-e209) | `Eval::MissingCallBlockError` | An `eval.rb` has no `call` block. |
| [AG-E210](#ag-e210) | `Eval::UnknownGraderError` | An `eval.rb` names a grader that doesn't exist. |
| [AG-E211](#ag-e211) | `Eval::UnknownCheckError` | A `fields` gold uses a check that doesn't exist. |
| [AG-E212](#ag-e212) | `Eval::UnknownListCheckError` | A `list` gold uses a check type that doesn't exist. |
| [AG-E213](#ag-e213) | `Eval::UnknownModeError` | `MODE=` is not `quick` or `full`. |
| [AG-E214](#ag-e214) | `Eval::MissingGoldError` | Saving a baseline while some cases have no gold. |
| [AG-E215](#ag-e215) | `Eval::InvalidJsonlError` | A `.jsonl` line isn't valid JSON. |
| [AG-E216](#ag-e216) | `Eval::JudgeConfigMissingError` | A case needs the judge and `evals/config.yml` pins none. |
| [AG-E217](#ag-e217) | `Eval::MalformedJudgeAnswerError` | The judge answered in the wrong shape. |
| [AG-E218](#ag-e218) | `Eval::InvalidLabelPassError` | A label's pass is not `a` or `b`. |
| [AG-E219](#ag-e219) | `Eval::CustomGraderLabelingError` | `eval:blind` or `eval:accept` on an eval with a custom grader. |
| [AG-E220](#ag-e220) | `Eval::InvalidWinnerLabelError` | A winner label is not `a`, `b` or `either`. |
| [AG-E221](#ag-e221) | `Eval::InvalidListLabelError` | A list label is not an array. |
| [AG-E222](#ag-e222) | `Eval::NoRunToBaselineError` | Saving a baseline with no run for the current code. |
| [AG-E223](#ag-e223) | `Eval::IncompleteRunError` | Saving a baseline from a run with missing or errored cases. |
| [AG-E224](#ag-e224) | `Eval::UnjudgedRunError` | Saving a baseline with cases waiting for the judge. |
| [AG-E225](#ag-e225) | `Eval::DirtyWorktreeError` | Saving a baseline with uncommitted changes to watched files. |
| [AG-E226](#ag-e226) | `Eval::JudgeProviderWithoutApiKeyError` | A case needs the judge and the judge's provider has no API key. |
| [AG-E227](#ag-e227) | `Eval::FrozenCheckpointChangedError` | A checkpoint with a baseline was edited. |
| [AG-E228](#ag-e228) | `Eval::InvalidCheckpointSlugError` | A new checkpoint has no slug, or one that isn't snake_case. |
| [AG-E229](#ag-e229) | `Eval::UnknownCheckpointError` | `EVAL=<name>/<checkpoint>` pins a checkpoint that doesn't exist. |
| [AG-E230](#ag-e230) | `Eval::UnknownGoldShapeError` | A gold has no key that says how to grade it. |
| [AG-E231](#ag-e231) | `Eval::MixedGoldShapesError` | The golds of one eval have different shapes. |

## Configuration

### AG-E001 WithoutAvailableProviderError {#ag-e001}

`ActiveGenie::WithoutAvailableProviderError`

**Raised when** a module is called and no provider has an API key.

**How to fix:** set the key of at least one provider from its environment variable
(`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `DEEPSEEK_API_KEY`, `OPENROUTER_API_KEY`,
`TRUSTEDROUTER_API_KEY`, or `AZURE_OPENAI_API_KEY` with `AZURE_OPENAI_ENDPOINT`), point to a local
server (`LOCAL_API_URL` or `OLLAMA_HOST`), or configure a provider in Ruby. See
[choosing a provider](/reference/config#choosing-a-provider).

```ruby
ActiveGenie.configure do |config|
  config.providers.openai.api_key = ENV.fetch('OPENAI_API_KEY')
end
```

### AG-E002 InvalidProviderError {#ag-e002}

`ActiveGenie::InvalidProviderError`

**Raised when** `config.providers.default` or the `PROVIDER_NAME` environment variable names a
provider ActiveGenie doesn't know. Built-in providers are `openai`, `google`, `anthropic`,
`deepseek`, `openrouter`, `trustedrouter`, `local`, `azure`, `mistral`, `xai`, `groq`, `cerebras`,
`bedrock` and `vertex`.

**How to fix:** use one of the built-in names, or register a custom OpenAI-compatible provider first
with `config.providers.add(:my_provider, api_key: ..., api_url: ..., default_model: ...)`.

### AG-E003 InvalidModelError {#ag-e003}

`ActiveGenie::InvalidModelError`

**Raised when** `config.llm.model` is set, no provider is named next to it, and no valid provider
recognises the model. ActiveGenie picks the provider from the model name: `vendor/model` names
containing `/` route to OpenRouter, or to TrustedRouter when only TrustedRouter has a key; Bedrock IDs
(`anthropic.*`, `amazon.*`, `meta.*`, etc.) route to Bedrock; otherwise `gpt` maps to OpenAI,
`claude` to Anthropic, `gemini` to Google, `deepseek` to DeepSeek, `mistral`/`codestral` to Mistral
and `grok` to xAI.

**How to fix:** set the provider next to the model, for any other name (`o3`, a fine-tune, a gateway
model):

```ruby
ActiveGenie.configure do |config|
  config.providers.default = 'openai'
  config.llm.model = 'o3'
end
```

### AG-E004 InvalidLogOutputError {#ag-e004}

`ActiveGenie::InvalidLogOutputError`

**Raised when** `config.log.output` is set to something that doesn't respond to `call`.

**How to fix:** set it to a lambda, a Proc or any object with a `call(log)` method, for example
`config.log.output = ->(log) { Rails.logger.info(log) }`.

### AG-E005 InvalidLogScopeError {#ag-e005}

`ActiveGenie::InvalidLogScopeError`

**Raised when** `config.log.add_observer` gets a `scope:` that isn't a Hash.

**How to fix:** pass the log fields an entry must match, such as `scope: { code: :llm_usage }`, or
leave `scope:` out to observe every entry. See [observers](/reference/observability).

### AG-E006 CallNotImplementedError {#ag-e006}

`ActiveGenie::CallNotImplementedError`

**Raised when** a subclass of `ActiveGenie::BaseModule` is called but doesn't define `call`.

**How to fix:** define `call`. It sends its messages through
`ActiveGenie::Providers::UnifiedProvider.function_calling` and returns an `ActiveGenie::Result`;
`lib/active_genie/comparator/debate.rb` is a complete example.

### AG-E007 ProviderWithoutApiKeyError {#ag-e007}

`ActiveGenie::ProviderWithoutApiKeyError`

**Raised when** `config.providers.default`, the `PROVIDER_NAME` environment variable or a call's
`config: { providers: { default: ... } }` names a provider that has no API key. ActiveGenie doesn't
switch to another provider that has one, so a missing key never sends your data somewhere you didn't
choose. With no default set, it still uses the first provider with a key.

**How to fix:** set that provider's key, from its environment variable (`OPENAI_API_KEY`,
`ANTHROPIC_API_KEY`, `GEMINI_API_KEY` or `DEEPSEEK_API_KEY`) or in the config. Or set the default to
a provider that has a key, or leave it unset.

```ruby
ActiveGenie.configure do |config|
  config.providers.default = 'anthropic'
  config.providers.anthropic.api_key = ENV.fetch('ANTHROPIC_API_KEY')
end
```

`rake active_genie:eval` raises it once, before it asks to spend, when the provider a run is pinned
to (`dev: { provider }` in `evals/config.yml` or `PROVIDER=`) has no key. Otherwise every case would
fail with it on its own call. A judge's provider without a key raises
[AG-E226](#ag-e226) instead.

### AG-E008 DefaultProviderRemovedError {#ag-e008}

`ActiveGenie::DefaultProviderRemovedError`

**Raised when** `config.providers.default`, the `PROVIDER_NAME` environment variable or a call's
`config: { providers: { default: ... } }` names a provider that `config.providers.remove` took out
(or a call's config set to `nil`). ActiveGenie doesn't switch to another provider. The eval runner
raises it before it asks to spend, like [AG-E007](#ag-e007).

**How to fix:** don't remove the provider you set as the default. Or set the default to a provider
that is still configured with a key, or leave it unset to use the first provider with a key.

```ruby
ActiveGenie.configure do |config|
  config.providers.remove(:deepseek)
  config.providers.default = 'openai' # not 'deepseek'
end
```

## Provider calls

`ProviderTransientError` subclasses `ProviderUnknownError`, and `TruncatedResponseError` subclasses
`InvalidResponseError`, so a rescue of the parent also catches the child.

### AG-E101 ProviderUnknownError {#ag-e101}

`ActiveGenie::ProviderUnknownError`

**Raised when** the provider answers with an HTTP error that a retry won't fix: any non-2xx status
but 408, 429 and 5xx. It is not retried. The message carries the status and the provider's own body,
for example `OpenAI answered HTTP 401 for model "gpt-5": {"error": ...}`.

**How to fix:** the message has a hint for the status:

- **401:** the provider refused the API key. Check `config.providers.<name>.api_key` or its
  environment variable.
- **402:** the account is out of credits.
- **403:** the key has no access to this model or endpoint.
- **404:** the provider doesn't know the model or URL. Check `config.llm.model` and, for a gateway,
  `config.providers.<name>.api_url`.
- **400 and others:** the provider's body names the problem.

### AG-E102 ProviderTransientError {#ag-e102}

`ActiveGenie::ProviderTransientError`

**Raised when** a rate limit (429), request timeout (408) or server error (5xx) is still failing
after every retry.

**How to fix:** wait longer between retries with `config.llm.max_retries` and
`config.llm.retry_delay` (see [retries](/reference/observability#retries)), or retry the call later
from a background job.

### AG-E103 ProviderConnectionError {#ag-e103}

`ActiveGenie::ProviderConnectionError`

**Raised when** the network fails on every attempt: the connection is refused, or opening it
(`Net::OpenTimeout`) or reading the answer (`Net::ReadTimeout`) times out. `e.cause` is the last
network error.

**How to fix:** check that the host can reach the provider (proxy, firewall, DNS) and, for a gateway,
its `api_url`. A model that answers slowly needs a longer `config.llm.read_timeout` (default 60
seconds); `config.llm.open_timeout` covers opening the connection (default 10 seconds).

### AG-E104 RefusalError {#ag-e104}

`ActiveGenie::RefusalError`

**Raised when** the provider declines the request or blocks the answer: an OpenAI `refusal` or
`content_filter`, an Anthropic `refusal` stop reason, or a Google prompt or answer blocked by its
safety filters. The message names the category or block reason. It is not retried.

**How to fix:** a retry of the same input gets the same refusal. Check the input for content the
provider won't process, reword the criteria, or send these inputs to another provider with
`config.providers.default`.

### AG-E105 InvalidResponseError {#ag-e105}

`ActiveGenie::InvalidResponseError`

**Raised when** the provider answers, but not with a usable result: no tool call or text, tool
arguments that aren't JSON, or a body that isn't JSON. It is not retried.

**How to fix:** this is usually a one-off from the model, so retry the call, ideally from a
background job. If it keeps happening, the model doesn't follow function calling reliably; pick
another one with `config.llm.model`.

### AG-E106 TruncatedResponseError {#ag-e106}

`ActiveGenie::TruncatedResponseError`

**Raised when** the answer was cut off at the token limit (Anthropic `max_tokens`, OpenAI `length`,
Google `MAX_TOKENS`), so it is incomplete.

**How to fix:** for Anthropic, raise `config.llm.max_tokens` (default 16000). OpenAI, Google and
DeepSeek get no token limit from ActiveGenie, so the model hit its own output limit: send a shorter
input, or pick a model with a larger output limit.

## Evals

These come from `ActiveGenie::Eval` and the `active_genie:eval` rake tasks, which print the message
without a backtrace. See the [evals guide](/guides/evals).

### AG-E201 ConfigMissingError {#ag-e201}

`ActiveGenie::Eval::ConfigMissingError`

**Raised when** `evals/config.yml` doesn't exist under the app root.

**How to fix:** start an eval from the app root with `rake active_genie:eval:new EVAL=ticket_router`.
It writes `evals/config.yml` (every setting in it is optional), `evals/README.md`,
`evals/LABELING.md`, `evals/.gitignore` and the eval's first checkpoint, and never overwrites a file.

### AG-E202 ConfigSyntaxError {#ag-e202}

`ActiveGenie::Eval::ConfigSyntaxError`

**Raised when** `evals/config.yml` isn't valid YAML.

**How to fix:** fix the line the YAML error names. Every key is optional; the file
`rake active_genie:eval:new` writes is the reference.

### AG-E203 DefineOutsideLoadError {#ag-e203}

`ActiveGenie::Eval::DefineOutsideLoadError`

**Raised when** `ActiveGenie::Eval.define` runs anywhere but in an `evals/<name>/<checkpoint>/eval.rb`
that `ActiveGenie::Eval.load!` reads.

**How to fix:** put the `define` block in a checkpoint's `eval.rb` (`rake active_genie:eval:new EVAL=name`
writes the first one), and don't require or load that file yourself. The rake tasks load the
`eval.rb` of each eval's newest checkpoint (or the one `EVAL=` pins), never an older one.

### AG-E204 EvalNameMismatchError {#ag-e204}

`ActiveGenie::Eval::EvalNameMismatchError`

**Raised when** `evals/<folder>/<checkpoint>/eval.rb` defines an eval with another name.

**How to fix:** name the eval after its folder, or move the checkpoint to the folder of its name.

### AG-E205 UnknownEvalError {#ag-e205}

`ActiveGenie::Eval::UnknownEvalError`

**Raised when** `EVAL=` (or `ActiveGenie::Eval.fetch`) names an eval that has no
`evals/<name>/<checkpoint>/eval.rb`. The message lists the evals there are.

**How to fix:** pass one of those names, or start the eval with `rake active_genie:eval:new EVAL=name`.

### AG-E206 InvalidEvalNameError {#ag-e206}

`ActiveGenie::Eval::InvalidEvalNameError`

**Raised when** a new eval gets a name that isn't snake_case, such as `Ticket Router`.

**How to fix:** use lowercase letters, digits and underscores, starting with a letter:
`rake active_genie:eval:new EVAL=ticket_router`.

### AG-E207 InvalidVariantNameError {#ag-e207}

`ActiveGenie::Eval::InvalidVariantNameError`

**Raised when** a `variant` in `eval.rb` gets a name that isn't snake_case.

**How to fix:** use lowercase letters, digits and underscores, starting with a letter:
`variant :fast_path do |input, context| ... end`.

### AG-E208 VariantWithoutBlockError {#ag-e208}

`ActiveGenie::Eval::VariantWithoutBlockError`

**Raised when** a `variant` in `eval.rb` has no block.

**How to fix:** give it the code to run, as you would `call`: `variant :fast do |input, context| ... end`.

### AG-E209 MissingCallBlockError {#ag-e209}

`ActiveGenie::Eval::MissingCallBlockError`

**Raised when** an eval runs and its `eval.rb` has no `call` block.

**How to fix:** add one that calls your feature and returns what it returns:
`call { |input, context| TicketRouter.new(model: context.model).call(input['text']) }`.

### AG-E210 UnknownGraderError {#ag-e210}

`ActiveGenie::Eval::UnknownGraderError`

**Raised when** `eval.rb` names a grader the engine doesn't have.

**How to fix:** remove `grader`: the gold's shape picks it. Or use `:fields`, `:band`, `:list`,
`:rubric` or `:winner`, or a block `{ |output, gold, row| ... }` that returns true, false or a Hash
with `"pass"`.

### AG-E211 UnknownCheckError {#ag-e211}

`ActiveGenie::Eval::UnknownCheckError`

**Raised when** a `fields` gold uses a check the engine doesn't have.

**How to fix:** use one of `eq`, `one_of`, `regex`, `contains_any`, `contains_all`, `gte`, `lte`,
`between`, `near`, `nonempty` or `date`. `rake active_genie:eval:check` names every field that uses
another.

### AG-E212 UnknownListCheckError {#ag-e212}

`ActiveGenie::Eval::UnknownListCheckError`

**Raised when** a `list` gold uses a check type the engine doesn't have.

**How to fix:** use one of the types the message lists. `rake active_genie:eval:check` names every row
that uses another.

### AG-E213 UnknownModeError {#ag-e213}

`ActiveGenie::Eval::UnknownModeError`

**Raised when** `MODE=` is not `quick` or `full`.

**How to fix:** use `MODE=quick` (the dev pool, the default) or `MODE=full` (every case).

### AG-E214 MissingGoldError {#ag-e214}

`ActiveGenie::Eval::MissingGoldError`

**Raised when** `active_genie:eval:save` runs while some cases that run have no gold yet, written in
`cases.jsonl` or made from a label in `labels.jsonl`. Nothing is run or saved. The message names the
cases.

**How to fix:** a baseline only counts cases with a gold. Have two coding agents label them by
following `evals/LABELING.md` (`rake active_genie:eval:blind EVAL=<name>` prints what they label), or
read the outputs and accept the right ones with `rake active_genie:eval:accept EVAL=<name>`, or set
`"status": "excluded"` on a row to leave it out. `rake active_genie:eval:check` lists them too.

### AG-E215 InvalidJsonlError {#ag-e215}

`ActiveGenie::Eval::InvalidJsonlError`

**Raised when** a line of a `.jsonl` file (`cases.jsonl`, `labels.jsonl`, judge verdicts) isn't valid
JSON.
The message names the file and line.

**How to fix:** each line is one JSON object. Fix that line (a trailing comma, an unescaped quote or
a line break inside a string is the usual cause), then run `rake active_genie:eval:check`.

### AG-E216 JudgeConfigMissingError {#ag-e216}

`ActiveGenie::Eval::JudgeConfigMissingError`

**Raised when** a case needs the LLM judge (a `rubric` gold, or a `fields` gold with a field marked
`judge: true`) and `evals/config.yml` has no `judge:`, or a judge without `provider` or `model`.
`rake active_genie:eval:check` reports it, with the first case that needs it. An eval with neither
needs no judge.

**How to fix:** pin the judge in `evals/config.yml`, and keep it fixed: its verdicts are cached in
`evals/judge/<model>.jsonl`, and a new judge means a new baseline.

```yaml
judge:
  provider: anthropic
  model: claude-sonnet-5-5
```

### AG-E217 MalformedJudgeAnswerError {#ag-e217}

`ActiveGenie::Eval::MalformedJudgeAnswerError`

**Raised when** the LLM judge answers, but not in the shape its question asks for. Nothing is cached,
so the case stays unjudged.

**How to fix:** run the eval again to ask once more. If it keeps happening, pin a judge model that
follows function calling better.

### AG-E218 InvalidLabelPassError {#ag-e218}

`ActiveGenie::Eval::InvalidLabelPassError`

**Raised when** a label in `labels.jsonl` names a pass other than `a` or `b`.

**How to fix:** set `"pass"` to `"a"` (the first blind labeler) or `"b"` (the second).

### AG-E219 CustomGraderLabelingError {#ag-e219}

`ActiveGenie::Eval::CustomGraderLabelingError`

**Raised when** `active_genie:eval:blind` or `active_genie:eval:accept` runs on an eval whose grader is
a block. Labels can't make the gold a custom block reads.

**How to fix:** write each row's `"gold"` in `cases.jsonl` by hand, in the shape your block reads. Or
remove the `grader` block, and the gold's shape picks a built-in grader that labels can fill.

### AG-E220 InvalidWinnerLabelError {#ag-e220}

`ActiveGenie::Eval::InvalidWinnerLabelError`

**Raised when** a labeling pass of a `winner` eval gives a winner other than `a`, `b` or `either`.

**How to fix:** fix that label's `"winner"` in `labels.jsonl`, in the row's own terms (`a` is
`player_a`, `b` is `player_b`).

### AG-E221 InvalidListLabelError {#ag-e221}

`ActiveGenie::Eval::InvalidListLabelError`

**Raised when** a labeling pass of a `list` eval gives something other than an array of answers.

**How to fix:** write it as a JSON array, for example `"list": ["first answer", "second answer"]`.

### AG-E222 NoRunToBaselineError {#ag-e222}

`ActiveGenie::Eval::NoRunToBaselineError`

**Raised when** `active_genie:eval:save` finds no run for the current code. Runs are keyed by a hash
of the watched files, so a code change needs a new run.

**How to fix:** run `rake active_genie:eval:save EVAL=<name>` again and answer yes: it runs what the
baseline is missing first.

### AG-E223 IncompleteRunError {#ag-e223}

`ActiveGenie::Eval::IncompleteRunError`

**Raised when** `active_genie:eval:save` finds cases of the run missing or errored.

**How to fix:** run `rake active_genie:eval:save EVAL=<name>` again. It reruns only the missing and
errored cases, then saves. A baseline needs every case.

### AG-E224 UnjudgedRunError {#ag-e224}

`ActiveGenie::Eval::UnjudgedRunError`

**Raised when** `active_genie:eval:save` finds cases still waiting for the LLM judge.

**How to fix:** run `rake active_genie:eval:save EVAL=<name>` again to judge them, or pass `FORCE=1` to
save them unjudged.

### AG-E225 DirtyWorktreeError {#ag-e225}

`ActiveGenie::Eval::DirtyWorktreeError`

**Raised when** `active_genie:eval:save` runs while the eval's watched files have uncommitted
changes, so the baseline would not match a commit.

**How to fix:** commit the changes and save again, or pass `FORCE=1` to save anyway.

### AG-E226 JudgeProviderWithoutApiKeyError {#ag-e226}

`ActiveGenie::Eval::JudgeProviderWithoutApiKeyError`

**Raised when** a case needs the LLM judge and the provider `evals/config.yml` pins it to
(`judge: { provider }`) has no API key. `rake active_genie:eval` raises it once, before it asks to
spend, so no case runs.

**How to fix:** set that provider's key, from its environment variable or in the config. Or pin a
judge whose provider has a key, and keep it fixed: a new judge means a new baseline.

```yaml
judge:
  provider: anthropic
  model: claude-sonnet-5-5
```

### AG-E227 FrozenCheckpointChangedError {#ag-e227}

`ActiveGenie::Eval::FrozenCheckpointChangedError`

**Raised when** a checkpoint with a saved baseline (a frozen one) has an `eval.rb`, `cases.jsonl` or
`labels.jsonl` that no longer matches the hash its `BASE.json` recorded. `active_genie:eval:check`
reports it as an error, so a run stops before it spends, and `active_genie:eval:save` refuses to save.
The message names the files that changed.

**How to fix:** a baseline is only compared on the cases it ran on, so undo the change
(`git checkout -- evals/<name>/<checkpoint>`), then make a new checkpoint and edit that one:

```shell
rake active_genie:eval:checkpoint EVAL=ticket_router SLUG=more_refund_cases
```

It copies `eval.rb`, `cases.jsonl`, `labels.jsonl` and `NOTICE.md` into a new draft, and the next run
reuses the cached outputs of every case that didn't change.

### AG-E228 InvalidCheckpointSlugError {#ag-e228}

`ActiveGenie::Eval::InvalidCheckpointSlugError`

**Raised when** `active_genie:eval:checkpoint` (or `active_genie:eval:new` with a `SLUG=`) gets no
slug, or one that isn't snake_case.

**How to fix:** name the change in lowercase letters, digits and underscores, starting with a letter,
for example `rake active_genie:eval:checkpoint EVAL=ticket_router SLUG=more_refund_cases`.

### AG-E229 UnknownCheckpointError {#ag-e229}

`ActiveGenie::Eval::UnknownCheckpointError`

**Raised when** `EVAL=<name>/<checkpoint>` pins a checkpoint the eval doesn't have. The message lists
its checkpoints.

**How to fix:** pin one of those folders by its full name or by its timestamp
(`EVAL=ticket_router/20260101120000`), or pass `EVAL=ticket_router` to run the newest one.

### AG-E230 UnknownGoldShapeError {#ag-e230}

`ActiveGenie::Eval::UnknownGoldShapeError`

**Raised when** a gold has none of the keys that pick a grader: `fields`, `band`, `checks`, `winner` or
`rubric`. `rake active_genie:eval:check` reports it, and a run raises it if it grades such a gold.

**How to fix:** give the gold one of these shapes, or grade with your own block in `eval.rb`
(`grader { |output, gold, row| ... }`):

```json
{"fields": {"intent": {"present": true, "check": "eq", "value": "refund"}}}
{"band": [60, 100]}
{"checks": [{"type": "any_item", "any_of": ["apple"]}]}
{"winner": "a"}
{"rubric": "Polite and answers the question.", "band": [70, 100]}
```

### AG-E231 MixedGoldShapesError {#ag-e231}

`ActiveGenie::Eval::MixedGoldShapesError`

**Raised when** the golds of one eval have different shapes (some `fields`, some `band`), or a shape
other than the `grader` its `eval.rb` names. A gold written in `cases.jsonl` and one made from
`labels.jsonl` count the same. `rake active_genie:eval:check` reports it with example cases of each.

**How to fix:** one eval grades every case the same way, so give every gold the same shape. For a
different kind of answer, make a second eval with `rake active_genie:eval:new EVAL=other_name`.
