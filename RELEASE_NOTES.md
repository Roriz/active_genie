# ActiveGenie Unreleased

## New features

- **More built-in providers and custom OpenAI-compatible providers (#120).**
  - **Shared `OpenaiCompatibleProvider` base:** extracts `/chat/completions` request building, forced
    `tool_choice` with automatic `'auto'` fallback, refusal/truncation checks, markdown-fence
    stripping, unquoted bare-value JSON repair, and optional `Authorization` headers. `DeepseekProvider`
    now inherits from it.
  - **OpenRouter (`:openrouter`):** built-in support via `OPENROUTER_API_KEY` with optional
    `HTTP-Referer` (`OPENROUTER_HTTP_REFERER`) and `X-Title` (`OPENROUTER_APP_TITLE`) headers.
    Model names containing `/` (`vendor/model`) route directly to OpenRouter without colliding with
    OpenAI, Anthropic, Google, or DeepSeek substring matching.
  - **TrustedRouter (`:trustedrouter`):** built-in support via `TRUSTEDROUTER_API_KEY`, with an `X-Title`
    header (`TRUSTEDROUTER_APP_TITLE`, `ActiveGenie` by default). It takes `vendor/model` names when
    OpenRouter has no key, or when it is `config.providers.default`.
  - **Local servers (`:local`):** built-in keyless support for Ollama, llama.cpp `llama-server`,
    LM Studio, and vLLM with automatic `response_format: { type: 'json_object' }` fallback when a
    local model does not support tool calling. Opt-in via `LOCAL_API_URL`, `OLLAMA_HOST`,
    `LOCAL_MODEL`, explicit `config.providers.local.*`, or `config.providers.default = :local` so it
    never silently hijacks calls on machines without a local server.
  - **Azure OpenAI (`:azure`):** built-in support using deployment URLs
    (`<endpoint>/openai/deployments/<deployment>/chat/completions?api-version=...`) and the
    `api-key` header (`AZURE_OPENAI_API_KEY`, `AZURE_OPENAI_ENDPOINT`, `AZURE_OPENAI_DEPLOYMENT`,
    `AZURE_OPENAI_API_VERSION`).
  - **Mistral (`:mistral`), xAI (`:xai`), Groq (`:groq`), and Cerebras (`:cerebras`):** built-in
    OpenAI-compatible providers (`MISTRAL_API_KEY`, `XAI_API_KEY`, `GROQ_API_KEY`, `CEREBRAS_API_KEY`)
    with automatic model routing for Mistral (`mistral*`/`codestral*`) and xAI (`grok*`).
  - **AWS Bedrock (`:bedrock`):** zero-dependency Converse API client (`/model/{id}/converse`) with
    stdlib AWS SigV4 signing (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` / `AWS_SESSION_TOKEN` /
    `AWS_REGION`) or Bedrock API key (`AWS_BEARER_TOKEN_BEDROCK`), automatic merging of consecutive
    same-role turns, forced `toolChoice` fallback to `auto`, and Bedrock model ID routing.
  - **Google Vertex AI (`:vertex`):** zero-dependency regional/global Vertex Gemini client reusing
    `GoogleProvider` with stdlib RS256 Service Account JWT exchange + in-memory token caching
    (`GOOGLE_APPLICATION_CREDENTIALS` / `GOOGLE_VERTEX_CREDENTIALS_JSON`) or OAuth access token
    (`GOOGLE_VERTEX_ACCESS_TOKEN`).
  - **Custom named providers via `config.providers.add`:** register any OpenAI-compatible provider
    (Together, Fireworks, or internal gateways) with keyword options
    (`config.providers.add(:together, api_key: ..., api_url: ..., default_model: ...)`) or a
    `ProviderBase` subclass.

## Behavior changes to check before upgrading

- **`Ranker::Values::Player` and `Players` moved to `Ranker::Player` and `Ranker::Players` (#121).**
  Because they track mutable scoring, Elo and elimination state, they now live directly in
  `lib/active_genie/ranker/{player,players}.rb` instead of `ranker/values/` (no aliases).
  - **`Player#[]` is now an explicit whitelisted lookup** over `Player::ATTRIBUTES` instead of
    `method_missing` forwarding to `send`; unknown or mutating keys return `nil`.
  - **`Players` includes `Enumerable` with explicit methods** (`each`, `size`, `length`, `empty?`,
    `[]`, `last`) instead of forwarding every unknown method to the inner Array via `method_missing`.
  - **Duplicate items in `Players` stay distinct.** When two entries have the same content/id,
    subsequent occurrences get a deterministic `_2`, `_3`, … suffix so Elo and Free-for-All no
    longer collapse identical items into one key.
  - **`Player#name` fallback** safely stringifies any content and truncates to 30 characters
    (`Player::NAME_PREVIEW_LENGTH`, was `content[0..10]`).
- **`ActiveGenie::Result` cleanup (#121).**
  - **`Result#explanation` is removed.** Use `#reasoning`.
  - **`Result#to_s` now returns `data.to_s`** instead of `to_h.to_s`. Use `#to_h` or `#to_json` for
    the full hash/JSON representation.
  - **`Result#==`** compares `data`, `reasoning`, and `metadata` by value.
- **`ActiveGenie::BaseModule` moved from `lib/active_genie/utils/base_module.rb` to
  `lib/active_genie/base_module.rb` (#121).** The constant name `ActiveGenie::BaseModule` is
  unchanged.

---

# ActiveGenie v1.0.0.rc2 Release Notes

The second release candidate for 1.0. This release ships the `ActiveGenie::Eval` checkpoint engine
for Rails apps, unifies every error under `ActiveGenie::Error` with stable `AG-Exxx` codes, drops
deprecated logprobs scoring, renames `Ranker::Entities` to `Ranker::Values`, updates the OpenAI
default model to `gpt-5.6-luna`, and expands the gem's own eval suite to 563 active cases backed by
openly licensed human datasets.

## Breaking changes since v1.0.0.rc1

- **One error tree with stable codes (#119, #123).** Every error ActiveGenie raises now inherits
  `ActiveGenie::Error < StandardError`, carries a stable code (`e.code`, e.g. `"AG-E104"`), and
  prints three parts: what went wrong with the values involved, `How to fix:`, and a link to its
  entry in the [errors reference](https://activegenie.ai/reference/errors). Each class lives in
  `lib/active_genie/errors/`. Rescue `ActiveGenie::Error` to catch them all.
  - **Provider errors moved (no aliases).** `ActiveGenie::Providers::BaseProvider::ProviderUnknownError`,
    `ProviderTransientError`, `InvalidResponseError` and `RefusalError` (also reachable via
    `OpenaiProvider::...`, etc.) are now `ActiveGenie::ProviderUnknownError`,
    `ActiveGenie::ProviderTransientError`, `ActiveGenie::InvalidResponseError` and
    `ActiveGenie::RefusalError`. Update your `rescue` clauses.
  - **New provider errors.** Token-limit cutoffs raise `ActiveGenie::TruncatedResponseError`
    (subclass of `InvalidResponseError`). Network failures (`Net::OpenTimeout`, `Net::ReadTimeout`,
    `Errno::ECONNREFUSED`) that survive retries raise `ActiveGenie::ProviderConnectionError` (with
    the original exception as `cause`). Non-JSON 2xx responses raise `InvalidResponseError` instead
    of `ProviderUnknownError`. Retry behavior is unchanged.
  - **Messages changed.** `ProviderUnknownError` formats as `OpenAI answered HTTP 401 for model
    "gpt-5": <body>` with a status hint. Match on class or `e.code`, not message text.
  - **Replaced stdlib & dead errors.** Unknown provider in `config.providers.add` raises
    `ActiveGenie::InvalidProviderError` (was `ArgumentError`); non-Hash `scope:` in
    `config.log.add_observer` raises `ActiveGenie::InvalidLogScopeError` (was `ArgumentError`);
    missing `call` on a `BaseModule` subclass raises `ActiveGenie::CallNotImplementedError` (was
    `NotImplementedError`). Unused `ActiveGenie::ProviderServerError` is removed.
  - **Eval errors split.** `ActiveGenie::Eval::Error` is now the base of 31 specific classes
    (`AG-E2xx`), such as `Eval::ConfigMissingError`, `Eval::UnknownEvalError` and
    `Eval::FrozenCheckpointChangedError`. `rescue ActiveGenie::Eval::Error` still catches them all,
    and eval rake tasks print any `ActiveGenie::Error` without a backtrace.
- **Stricter provider and model resolution (#119, #123).**
  - **Unknown `providers.default` raises `InvalidProviderError`.** Before, an unknown name such as
    `'cohere'` silently fell through to another configured provider.
  - **Default provider without an API key raises `ProviderWithoutApiKeyError` (`AG-E007`),** naming
    the missing environment variable instead of silently calling another provider. A default removed
    via `config.providers.remove` raises `DefaultProviderRemovedError` (`AG-E008`). With no default
    set, ActiveGenie still picks the first provider with a key. Eval runs check both the pinned
    provider and (when needed) the judge's provider (`Eval::JudgeProviderWithoutApiKeyError`,
    `AG-E226`) before asking to spend.
  - **Unrecognized `config.llm.model` raises `InvalidModelError`.** When `config.llm.model` is set
    without `config.providers.default` and no configured provider recognizes the name, ActiveGenie
    now raises `InvalidModelError` with the `providers.default` config to set instead of swapping in
    another provider's default model.
- **Logprobs scoring removed (#118).** Recent models have largely dropped token log probabilities,
  so every module now uses what the model wrote:
  - `ActiveGenie::Utils::LogprobsCalculator` and the logprobs helpers on `OpenaiProvider` and
    `GoogleProvider` are removed. `UnifiedProvider.function_calling` no longer accepts `logprobs:`
    or `top_logprobs:`, and providers always return the parsed answer directly.
  - `Comparator.by_debate` always uses the judge's written `impartial_judge_winner`, and
    `Scorer.by_jury_bench` always uses the written `final_score` (missing reads as `0`).
  - Removed metadata keys: `logprobs_used`, `logprobs_winner`, `player_a_expected_reward`,
    `player_b_expected_reward`, `player_a_normalized_score`, `player_b_normalized_score`,
    `player_a_winner_probability`, `player_b_winner_probability`, `continuous_final_score`,
    `final_score_expected_value`, `final_score_normalized`, `juries_raw_expected_reward`, and
    `juries_normalized_score`.
- **`Ranker::Entities` renamed to `Ranker::Values` (#116).** `ActiveGenie::Ranker::Entities::Player`
  and `ActiveGenie::Ranker::Entities::Players` are now `ActiveGenie::Ranker::Values::Player` and
  `ActiveGenie::Ranker::Values::Players` (no aliases). `ActiveGenie::Result` keeps its name and now
  lives in `lib/active_genie/values/result.rb`.
- **OpenAI default model is now `gpt-5.6-luna` (#122)** (was `gpt-4o-mini`). Any OpenAI call
  without an explicit `config.llm.model` uses it. To stay on the old model, set
  `config.llm.model = 'gpt-4o-mini'` or `config.providers.openai.default_model = 'gpt-4o-mini'`.

## Evals for your Rails app (`ActiveGenie::Eval`)

The eval engine ActiveGenie uses on itself now ships in the gem (#97, #98, #99, #102, #114, #115,
#124, #125, #126), so any Rails app can evaluate its own LLM features — whether or not they use
ActiveGenie — against frozen baselines.

- **First checkpoint in seven steps (#124, #125).** Add `ActiveGenie.load_tasks` to your `Rakefile`,
  then run `rake active_genie:eval:new EVAL=ticket_router`:
  1. Writes `evals/ticket_router/<timestamp>_initial/` (`eval.rb`, `cases.jsonl`) plus shared
     `evals/config.yml`, `evals/README.md`, `evals/LABELING.md` and `evals/.gitignore` when missing.
  2. Point `call` in `eval.rb` at your feature and `watch` its source files:

     ```ruby
     ActiveGenie::Eval.define 'ticket_router' do
       call { |input, context| TicketRouter.new(model: context.model).call(input['text']) }
       watch 'app/services/ticket_router.rb'
     end
     ```

  3. Add inputs (`{"id": "...", "input": {...}}`) to `cases.jsonl` (optional `pool`: without one, a
     stable 30% go to `test` by hash of the id).
  4. Have two blind coding agents label the cases into `labels.jsonl` using `evals/LABELING.md` and
     `active_genie:eval:blind`, or run the eval and accept outputs interactively with
     `active_genie:eval:accept EVAL=ticket_router`.
  5. Verify free with `active_genie:eval:check`, run with `active_genie:eval EVAL=ticket_router
     MODE=full`, and save a 3-replicate baseline with `active_genie:eval:save EVAL=ticket_router`.
- **Zero-config defaults & inferred graders (#125).** `config.yml` needs nothing (without `dev:`,
  runs use your app's ActiveGenie config; `judge:` is required only when a gold uses `rubric` or
  `judge: true`). The gold's key (`fields`, `band`, `checks`, `winner`, `rubric`) picks the grader
  automatically (`grader :name` is optional, and custom `grader { |output, gold, record| ... }`
  blocks still work).
- **Checkpoints, freezing & cache reuse (#124).** Every eval lives in timestamped checkpoints
  (`evals/<name>/<timestamp>_<slug>/`). `eval:save` freezes the checkpoint by recording SHA-256
  hashes of `eval.rb`, `cases.jsonl` and `labels.jsonl` in `BASE.json`; `eval:check` fails if a
  frozen checkpoint changes (`Eval::FrozenCheckpointChangedError`, `AG-E227`). Use
  `active_genie:eval:checkpoint EVAL=name SLUG=slug` to branch a new draft checkpoint. Unchanged
  cases automatically reuse cached outputs across checkpoints (and `eval.rb` is hashed by content).
  `keep_checkpoints:` in `config.yml` (default `3`) warns when old checkpoints accumulate.
- **List grader additions (#114, #126).** Added `max_items` (pairs with `min_items` for exact
  counts) and `feud_score` (scores the first `k` items against crowd answer `clusters` with counts,
  reporting `mean feud score` in the scoreboard).
- **Rake tasks.** `ActiveGenie.load_tasks` loads `install.rake`, `eval.rake` and `eval_install.rake`
  (never `test.rake`, #97):
  - `active_genie:eval:new EVAL=name` — creates an eval's first checkpoint and missing shared files.
  - `active_genie:eval:check` — free overview (cases, diversity, baselines, draft diff) and checks.
  - `active_genie:eval:blind EVAL=name` — prints cases still missing pass a/b labels.
  - `active_genie:eval EVAL=name` (`:quick` / `:full`) — shows estimate, asks before spending, caches
    per-case outputs, prints Wilson CI, MDE, McNemar vs baseline, confusion matrices, `fields` rate
    column in `EVAL=all`, variant head-to-head stats, twin-row bias gaps, and markdown PR reports.
  - `active_genie:eval:report EVAL=name` — reprints a report from cached outputs (free).
  - `active_genie:eval:accept EVAL=name` — interactively accept cached outputs as `decided` golds.
  - `active_genie:eval:save EVAL=name` — runs any missing replicates (3 full runs), saves the
    baseline on any branch with committed watched files, and freezes the checkpoint.
  - `active_genie:eval:checkpoint EVAL=name SLUG=slug` — copies the newest checkpoint to a new draft.

See `docs/guides/evals.md` and the `evals/README.md` generated by `active_genie:eval:new`.

## Fixes & behavior improvements

- **Wrapped placeholder strings become `nil`, enum values kept (#102).** `UnifiedProvider` strips
  surrounding punctuation before matching placeholders (`":null"`, `"\"None\""`, `"(unknown)"`,
  `"null."` → `nil`), while preserving values explicitly listed in a field's `enum` (e.g. `"none"`
  in `enum: %w[none mild severe]`).
- **Fix: `InvalidLogOutputError` raised `NameError` (#119).** Its file wasn't loaded, so setting an
  uncallable `config.log.output` raised `NameError` instead of `InvalidLogOutputError`.
- **Fix: `Ranker` missing `values/players` require (#123).** Required `values/players` directly
  where used.
- **Fix: `ActiveGenie.load_tasks` no longer loads `test.rake` (#97).** Previously, host apps loaded
  the gem's `test.rake`, which hooked `rake test` and cleared API keys.

## Refactors & the gem's own evals

- **RuboCop todo cleared (#111).** `.rubocop_todo.yml` is removed and every hidden offense is fixed
  with no raised limits or `rubocop:disable` comments, adding 38 new unit tests.
- **Gem evals expanded to 563 active cases (#99–#103, #113, #114, #124–#126).** All six evals run
  as draft checkpoints under `evals/<name>/20261129000000_initial/` with open-license provenance
  (`NOTICE.md` per checkpoint + SHA-256-verified builders in unshipped `tasks/eval_sources/`):
  - `extractor` (104: 14 dev + 90 test) — joined `data` & `with_explanation` variants, plus 30 real
    lawyer-annotated CUAD v1 contracts (CC BY 4.0).
  - `extractor_with_litote` (90: 15 dev + 75 test) — plus 54 real CondaQA negation cases (Apache-2.0).
  - `comparator` (132 active: 20 dev + 112 test) — 50 hh-rlhf (MIT), 50 unanimous 3-human
    HelpSteer2-Preference & tie pairs (CC BY 4.0), and 12 blind-labeled non-chat adversarial/tie
    pairs (16 `"either"` test ties total).
  - `scorer_by_jury_bench` (95 active: 23 dev + 72 test) — settled disagreements, real-work dev
    counterparts, 30 bias twins across 10 bias types (including subtle tone, layout, jargon and
    framing), and 30 human-rated HelpSteer2 calibration cases (CC BY 4.0).
  - `lister_with_feud` (92: 10 dev + 82 test) — 52 real crowdsourced ProtoQA questions
    (`umass-crowdsource`, CC BY 4.0) graded with `feud_score` + 30 drafted cases.
  - `lister_with_juries` (50: 10 dev + 40 test) — 40 blind-labeled multi-domain test cases.
- **Repo & gemspec cleanup (#105–#112).** `changelog_uri` and `spec.files` point to
  `RELEASE_NOTES.md`, `prompts:check` moved to `test/unit/prompt_files_test.rb`, unused devcontainer
  and RSpec files removed, CI Eval workflow removed (evals run locally), and agent guides moved to
  `AGENTS.md` / `test/AGENTS.md`.

## Upgrading

This is a prerelease, so Bundler needs the exact version:

```ruby
gem 'active_genie', '1.0.0.rc2'
```

**Full Changelog**: https://github.com/Roriz/active_genie/compare/v1.0.0.rc1...v1.0.0.rc2

---

# ActiveGenie v1.0.0.rc1 Release Notes

The first release candidate for 1.0. The major version marks a new way of measuring the gem: a
golden-set eval in `eval/` replaces the old e2e benchmark, and every change to `lib/` is now measured
against a frozen baseline, with statistics that tell a real change apart from model noise.

This is also the first release on RubyGems since 0.30.9. Versions 0.30.10 to 0.32.4 were never
published, so their changes are included here too.

## The new eval process

- **Golden sets instead of e2e tests (#86).** Cases and their expected answers are data you version
  and audit: `eval/sets/<set>.jsonl`, one row per case. A cell is one public method (8 cells across
  Comparator, Extractor, Lister and Scorer). Cases are in a `dev` pool, which you iterate against, or
  a `test` pool, which only `eval:full` runs.
- **The loop.** `rake eval:check` is free. `rake eval:quick` runs the dev pool against the baseline and
  answers GO, LOOK or STOP. `rake eval:full` reports the weighted pass rate with a CI, the delta with
  an exact McNemar p-value, the noise floor across replicates, and what broke or got fixed. Paid runs
  print their cost and only call a model with `YES=1`, and outputs are cached per case.
- **Test pools from MIT-only data (#87, #89, #91, #92).** Extractor, scorer and lister cases are drafted
  here. Comparator cases come from Anthropic's hh-rlhf. Each drafted case runs only when two blind
  labeling passes agree with its gold.
- **Graders built for each module.** Extractor fields get one of five outcomes: correct, wrong value,
  omission, correct abstention or invention. An LLM judge handles free-text fields only when their
  deterministic check fails. Comparator cases run in both orders. Scorer bias pairs measure how much an
  irrelevant change (verbosity, authority, injection, ...) moves the score. Lister checks grade Family
  Feud style answers (#93).
- **One row per case (#95).** `rake eval:label` writes each drafted row's `status`, and
  `rake eval:blind` prints what a blind labeler sees.
- **Where to go next (#94).** `eval/NEXT_FOCUS.md` sorts the known issues by the Three Gulfs
  (comprehension, specification, generalization) and lists the next steps.

See `eval/README.md` for the full guide.

## Behavior changes to check before upgrading

- **The Extractor can return `nil` for non-boolean fields (#88).** Before, it invented placeholders
  for data the text didn't state. Boolean fields keep their type and answer `false`.
- **`Extractor.with_litote`** puts its rhetorical analysis (`message_litote`, `litote_rephrased`) in
  `result.metadata`, not `result.data`.
- **`config.extractor.min_accuracy` is enforced** (default 70). Fields whose `*_accuracy` confidence
  is below it are dropped.
- **`Ranker.by_scoring` returns an `ActiveGenie::Result`**, with its `data` sorted best first.
- **`Scorer.call` accepts `juries:`** as a keyword argument, like `Ranker.call`. The positional form
  still works.
- **Unusable provider answers raise instead of returning `{}` (#84, #85).** The new errors are
  `InvalidResponseError` and `RefusalError`, under `ActiveGenie::Providers::BaseProvider`. Schema
  fields named `message` now work with OpenAI and DeepSeek.
- **Rate limits (408, 429) and server errors (5xx) are retried with backoff (#72).** They raise
  `ProviderTransientError`, a subclass of `ProviderUnknownError`, once retries run out.
  `max_retries` now means retries after the first attempt.
- **Default models moved to each provider's newest cheap tier (#78).**
- **Ranker:**
  - An undecided Elo match is a draw, and ratings stay zero-sum (#80).
  - Elo opponents alternate (#79).
  - Free-for-all matches credit the right player (#74).
  - Every player is scored by the same jury (#75).
- **`Lister::Juries`** now uses its own prompt, not the Family Feud one (#90).
- **Logprobs continuous scoring** in the provider layer, the debate comparator and the jury bench
  scorer (0.31.0).
- **Removed:** the e2e benchmark rake tasks (`lib/tasks/benchmark.rake`, `bin/benchmark_and_report`).
  Use `rake eval:*` instead.

## Fixes

- The Google API key no longer leaks into logs (#71).
- Every system message is sent to Anthropic, not only the first (#73).
- A failing log observer or output no longer crashes the call (#76).
- A provider that omits token usage no longer crashes or logs `nil` (#77).
- `providers.add` and `providers.remove` work (#83).
- Google returns a clear error when it gives no usable answer (#84).
- The Rails integration test loads Bundler in CI (#82).
- RuboCop passes on the whole codebase (#81).

---

## Upgrading

This is a prerelease, so Bundler needs the exact version:

```ruby
gem 'active_genie', '1.0.0.rc1'
```

**Full Changelog**: https://github.com/Roriz/active_genie/compare/v0.30.9...v1.0.0.rc1
