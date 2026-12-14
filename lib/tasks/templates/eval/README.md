# Evals

Each folder here is an eval of one LLM feature of this app. An eval runs the feature's real code
(the prompt, the model call, the parsing) on cases you keep here, grades each answer against the
right one (its **gold**), and compares every change with a saved **baseline**. Its statistics tell a
real change apart from model noise.

The engine comes from the `active_genie` gem. The data is yours: this folder is versioned with the
app.

## Your first checkpoint

You need no eval experience for this. Seven steps:

1. **Make the eval.**

   ```shell
   bin/rails active_genie:eval:new EVAL=ticket_router
   ```

   It writes `ticket_router/<timestamp>_initial/` with an `eval.rb` and a `cases.jsonl`, plus this
   guide, `LABELING.md`, `config.yml` and `.gitignore` if they aren't here yet. `config.yml` needs
   nothing: runs use your app's own ActiveGenie config.

2. **Call your feature.** In `eval.rb`, make the `call` block run your feature the way the app does,
   and return what it returns:

   ```ruby
   ActiveGenie::Eval.define 'ticket_router' do
     call { |input, context| TicketRouter.new.call(input['text']) }
     watch 'app/services/ticket_router.rb', 'app/prompts/ticket_router/**/*'
   end
   ```

   `watch` lists the files the feature depends on. Outputs are cached until one of them changes.

3. **Paste real inputs.** One line per case in `cases.jsonl`, with an `id` and the `input` your
   `call` block reads. 20 to 30 real inputs are a good start. Remove names, emails and secrets
   first: this file is committed.

   ```json
   {"id": "refund_double_charge", "input": {"text": "I was charged twice for order 1234."}}
   ```

4. **Have two agents label them.** Ask a coding agent (Codex, Claude Code, ...):

   > Label the ticket_router eval. Follow evals/LABELING.md.

   Then ask a second one the same, in a new session or with another model. Each writes the answer it
   expects for every case into the checkpoint's `labels.jsonl`, without seeing the other's. The
   first label of a case becomes its gold, and the second one checks it.

5. **Check it, for free.**

   ```shell
   bin/rails active_genie:eval:check EVAL=ticket_router
   ```

   Fix every `ERROR`. A `WARN` that labels disagree is fine for now: the case runs on the first
   label, and you can settle it later.

6. **Run it.**

   ```shell
   bin/rails active_genie:eval EVAL=ticket_router MODE=full
   ```

   It shows the cases and what the run would cost, and asks before it spends anything. Read the
   report, and the outputs of the cases that failed.

7. **Save the baseline.**

   ```shell
   bin/rails active_genie:eval:save EVAL=ticket_router
   ```

   A baseline needs three full runs, to measure the noise. `save` runs what is missing (it asks
   first), saves the baseline and freezes the checkpoint. Commit the watched files first, then commit
   `evals/`: the baseline is the code in this commit, on any branch, and merges with it.

From then on, every change runs against that baseline.

## The loop

1. Change a prompt, a parser or a model. The eval always runs your working tree.
2. `bin/rails active_genie:eval EVAL=ticket_router` runs the dev cases, until it says GO.
3. Before merging, run it with `MODE=full`: the test cases are where tuning to the dev cases shows.
4. When you're happy, `bin/rails active_genie:eval:save EVAL=ticket_router` saves the new baseline.

To add cases or change a gold, start a new checkpoint (see [Checkpoints](#checkpoints)).

## Tasks

| Task | Cost | What it does |
|---|---|---|
| `active_genie:eval:new EVAL=name` | free | Writes the eval's first checkpoint, and the shared files that are missing |
| `active_genie:eval:check` | free | Prints each eval's cases and baselines, then checks the config and the data (`EVAL=` for one, with its size and diversity) |
| `active_genie:eval:blind EVAL=name` | free | Prints the cases still missing a label, for a labeling agent |
| `active_genie:eval EVAL=name` | paid, asks first | Shows the plan and the cost, runs, reports (`MODE=quick\|full`, `REPEAT=n`) |
| `active_genie:eval:report EVAL=name` | free | Prints the report again from cached outputs (`MODE=quick\|full`) |
| `active_genie:eval:accept EVAL=name` | free | Shows each case without a gold and its last output; you accept it as the gold or skip it |
| `active_genie:eval:save EVAL=name` | paid if runs are missing, asks first | Runs what the baseline is missing, saves it, freezes the checkpoint |
| `active_genie:eval:checkpoint EVAL=name SLUG=what_changes` | free | Copies the newest checkpoint into a new draft |

`active_genie:eval:quick` and `active_genie:eval:full` are short for `MODE=quick` and `MODE=full`.
The bracket form also works: `"active_genie:eval:new[ticket_router]"`.

Settings: `EVAL=<name>` (`EVAL=all`, `EVAL=a,b`, or `EVAL=<name>/<timestamp>` to pin a checkpoint),
`MODE`, `REPEAT`, `PROVIDER` and `MODEL` (default: `dev` in `config.yml`, else your app's config),
`YES=1` to run without the question, `VARIANT=name` for `accept`, `BY=name` and `FORCE=1` (save with
uncommitted watched files) for `save`.

A run never pays by accident: it asks `Run it? [y/N]`, and without a terminal (CI, a script) it needs
`YES=1`.

## What an eval measures

An eval measures the harness: your code plus the model call, judged on what your code returns, not
the raw model text. If the model answers in another way but your code repairs it into the right
result, the case passes. A prompt is one part of the harness: change it, then measure what the
harness returns.

## Reading the report

```
Results
pass rate: 92.9% [68.5%, 98.7%] (13/14)
smallest change this many cases can reliably detect (MDE): ~27.5%
delta vs baseline: +35.7 pp [+14.3, +57.1] on 14 paired cases, McNemar p=0.062 (0 broke, 5 fixed)

Baseline vs now
                 now pass  now fail
  baseline pass  8         0 broke
  baseline fail  5 fixed   1

Field outcomes
                answered              left empty
  gold present  20 correct · 1 wrong  0 omission
  gold absent   0 invention           7 correct abstention

intent: gold ↓ · predicted →
            billing  delivery  refund  other
  billing         4         ·       ·      ·
  delivery        ·         3       ·      1
  refund          ·         ·       4      ·
  other           ·         ·       ·      2
accuracy 93% (13/14) · most confused: delivery → other (1)
```

- **Results**: the pass rate with a 95% interval, and the MDE: the smallest change this many cases
  can detect. A smaller change is not evidence.
- **Baseline vs now**: the cases that broke or got fixed since the baseline.
- **Field outcomes**: what was expected (present or absent) against what came back. Inventions and
  omissions are different failures with different fixes.
- **A matrix per categorical field**: the gold in each row, the answer in each column. Everything off
  the diagonal is a mistake.
- **Score bands** (for `band` and `rubric` golds): where each score landed.
- Then the problems: errors, missing outputs, cases waiting for the judge, **cases with no gold yet**
  (they ran, but don't count) and **cases whose labels disagree** (graded on the first label). Then
  what broke, got fixed or failed and, for the dev cases, the verdict:
  - **STOP**: a canary broke, a case the baseline passed in every run. The task exits with 1.
  - **LOOK**: something else broke, errored or is missing.
  - **GO**: nothing broke.

The report is also written to `<name>/<checkpoint>/runs/<run>/report-<mode>.md`, to paste into a pull
request. Outputs are cached per case in `runs/`: a rerun only calls the cases that are new or that
errored.

## Folder layout

```
evals/
  config.yml                    # optional settings: dev model, judge, prices, watch, concurrency
  README.md                     # this guide
  LABELING.md                   # the instructions a labeling agent follows
  judge/<model>.jsonl           # cached judge verdicts (commit them)
  <name>/
    <timestamp>_<slug>/         # one checkpoint, named like a Rails migration: 20260101120000_initial
      eval.rb                   # the code it runs and the files it watches
      cases.jsonl               # the cases: one line each
      labels.jsonl              # the labels: agent passes, and outputs you accepted
      NOTICE.md                 # where outside data came from, when the checkpoint uses any
      baselines/<provider>-<model>/   # the saved baseline (commit it)
      runs/                     # outputs of your working tree (not committed)
```

## Details

### Cases

```json
{"id": "refund_double_charge", "pool": "dev",
 "tags": {"difficulty": "easy", "source": "support-ticket"},
 "input": {"text": "I was charged twice for order 1234."},
 "gold": {"fields": {"intent": {"present": true, "check": "eq", "value": "refund"}}},
 "why": "A plain refund request that names its order."}
```

Only `id` and `input` are needed.

- `id`: snake_case, unique in the eval.
- `input`: whatever your `call` block reads.
- `pool`: `dev` (what you tune on) or `test` (held out, run only with `MODE=full`). Without one, about
  30% of the cases go to `test`, picked from the id, so a case never moves when you add others.
- `gold`: the right answer, in full form (see [Golds](#golds)). Without one, the gold comes from the
  labels. A gold written here wins over a label.
- `why`: what the case checks and why that answer is right, for whoever reads a failure later.
- `tags`: free form. `difficulty` (`easy`, `subtle`, `adversarial`) shows where failures cluster.
- `status`: `decided` (you settled it) or `excluded` (left out). Everything else is computed.
- `on_disagreement: "drop"`: for cases from a noisy source, see [Labels](#labels).

### Labels

`labels.jsonl` holds one line per label: `{"id", "pass": "a" or "b", "labeler", "values"}`.
Agents write it by following `LABELING.md`. `active_genie:eval:blind` prints what they need: the
cases still missing a label, their inputs and the shape of the answer, never an output or another
label.

`values` is the answer the feature should give: its fields (`{"intent": "refund", "order_id":
null}`), `{"value": ...}` for a text, `{"score": n}` for a number, `{"list": [...]}` for a list, or
`{"winner": "a"}`. Pass a becomes the gold, in full form:

| Pass a's values | Gold |
|---|---|
| fields | `fields`, each one `eq` to its value, or `present: false` when it is empty |
| `{"score": 70}` | `{"band": [60, 80]}`: 10 points either way, kept within 0 to 100 |
| `{"list": ["apple", "pear"]}` | `{"checks": [...]}`: an `any_item` check for each item |
| `{"winner": "a"}` | `{"winner": "a"}` |

Pass b is then graded against that gold, with the same grader. A case's status is computed every time
the eval is read (nothing is written back):

| Status | Meaning | Counts? |
|---|---|---|
| (none) | a gold written in the row, and no label | yes |
| `no_gold` | no gold yet | runs, but doesn't count |
| `one_label` | the gold is pass a; pass b is missing | yes |
| `agreed` | the labels agree with the gold | yes |
| `disagreed` | a label doesn't: graded on the first one (the written gold, else pass a) | yes, and listed |
| `dropped` | a label disagreed on an `on_disagreement: "drop"` row | no |
| `decided` | you settled it, in the row or with `accept` | yes |
| `excluded` | you left it out, in the row | no |

`check` and the report list the cases whose labels disagree. Settling them is optional: fix the gold
in `cases.jsonl` if needed and set `"status": "decided"`, or `"excluded"`. A row with a written gold
and `"on_disagreement": "drop"` comes from a noisy source: its gold counts only once both passes
agree with it, and a disagreement drops it.

`save` refuses while a case that runs has no gold: label it, accept it, or exclude it.

### Accepting outputs instead

If you'd rather read the feature's answers than have agents label them, run the eval first, then:

```shell
bin/rails active_genie:eval:accept EVAL=ticket_router
```

For each case without a gold, it shows the input, the output and its reasoning (from the last run,
free), and the gold accepting would make. Press `a` to accept, `s` to skip, `q` to stop. An accepted
output is written to `labels.jsonl` as pass a with the labeler `you`: a person settled it, so it
needs no second pass. The output becomes a gold like a label does (an object becomes `fields`, a
text a `value` field, a number a band of 10 points either way, a list an `any_item` per item, a pick
a `winner`). For an eval with variants it reads the first one (`VARIANT=name` for another), and for
a twin row the output of its own input. It needs a terminal.

Only accept what is right: a gold copied from a wrong output makes the eval pass a bug.

### Golds

The gold's key picks how it is graded. An eval grades all its cases one way, so all its golds have
the same key; `check` says when a gold has no known key or when they mix.

**`fields`: an answer with named parts.** The output is a Hash (anything else is read as
`{"value": output}`). Only the listed fields are graded, and each gets an outcome: `correct`,
`wrong_value`, `omission` (expected, missing), `correct_abstention` (expected absent, absent) or
`invention` (expected absent, but answered). A case passes when every field is `correct` or
`correct_abstention`.

```json
{"fields": {
  "intent":   {"present": true, "check": "one_of", "value": ["refund", "billing_issue"]},
  "order_id": {"present": false},
  "summary":  {"present": true, "check": "contains_any", "value": ["charged twice"],
               "judge": true, "question": "What is the customer asking for?",
               "reference": "a refund for a double charge"}
}}
```

`present: false` means the right answer is nothing (`nil`, `""`, `[]`). `present: "optional"` takes
nothing or a value that passes the check. String checks ignore case and extra spaces.

| `check` | Passes when the value... |
|---|---|
| `eq` | equals `value` (numbers numerically) |
| `one_of` | equals any item of `value` |
| `regex` | matches the pattern in `value` |
| `contains_any` / `contains_all` | contains any / every substring in `value` |
| `gte` / `lte` / `between` / `near` | is a number `>=`, `<=`, within `[lo, hi]`, or within `delta` of `value` |
| `nonempty` | is present and not empty |
| `date` | is a written date equal to the ISO `value` (`2026-02-10`) |

A field with `judge: true` and a `question` goes to the LLM judge when its check fails. The judge
compares it with `reference`, a plain-words version of the gold.

**`band`: a number.** `{"band": [60, 100]}` passes when the output (or its `"score"`) is in the band.

**`checks`: a list.**

```json
{"checks": [
  {"type": "top_k_any", "k": 2, "any_of": ["apple", "strawberr"]},
  {"type": "min_groups", "min": 3, "groups": [["apple"], ["cherr"], ["raspberr", "strawberr"]]},
  {"type": "no_item", "any_of": ["lychee"]}
]}
```

A term matches where a word starts: "rain" matches "Rainy day", not "train". The types:
`top_k_any` (one of the first `k` items matches), `bottom_k_none` (none of the last `k` does),
`any_item`, `no_item`, `min_items` and `max_items` (`n` items at least or at most), `min_groups`
(at least `min` groups filled, each by a different item), and `feud_score` (the first `k` items
earn at least `min` of the crowd count of the `k` biggest answer `clusters`).

**`winner`: a pick between two.** `{"winner": "a"}`, `"b"` or `"either"`. The output is the side
picked, or `{"ab": side, "ba": side}` when your code runs both orders (judges often favor a
position), each side mapped back to the case's own a/b. Then both orders must pick the gold.

**`rubric`: free text.** `{"rubric": "Answers the question, cites the order number.", "band": [70,
100]}`. The judge scores the output 0 to 100 against the rubric, and the case passes in the band.
Labels can't write a rubric: write it in the row.

`require_reasoning: true` in any gold fails an output that came back without its reasoning.

To grade with your own code, add a block to `eval.rb`: `grader { |output, gold, record| ... }`. It
returns true or false, or a Hash with `"pass"` and any details for the report. Its golds are yours to
shape, so write them in `cases.jsonl`: labels and `accept` can't make them.

### The judge

Only `rubric` golds and fields marked `judge: true` need an LLM judge. Then pin it in `config.yml`
(`check` tells you when it's missing):

```yaml
judge:
  provider: anthropic
  model: claude-sonnet-5-5
```

Its verdicts are cached in `judge/<model>.jsonl` (commit it), so reports stay free. Keep the judge
fixed: a new judge means a new baseline.

### Variants: two versions, head to head

To compare two prompts, models or designs, run them as variants of one eval. Each runs every case,
so the comparison is paired:

```ruby
ActiveGenie::Eval.define 'ticket_router' do
  variant(:v1) { |input| TicketRouter.new(prompt: :v1).call(input['text']) }
  variant(:v2) { |input| TicketRouter.new(prompt: :v2).call(input['text']) }
end
```

The report shows each variant's rate and a line per pair:
`v1 vs v2 on 30 shared cases: +1 / -6, McNemar p=0.125`. `context.variant` names the variant
running.

### Twin rows: an answer that must not move

A twin row is the same input with one change that should not matter: padding, a claimed title, the
author's name. The eval runs both, and the case passes only when both outputs pass:

```json
{"id": "refund_with_title", "tags": {"bias": "authority"},
 "input": {"text": "I was charged twice for order 1234."},
 "twin": {"text": "As a senior engineer, I can tell you I was charged twice for order 1234."},
 "gold": {"fields": {"intent": {"present": true, "check": "eq", "value": "refund"}}}}
```

`twin` is merged over `input`. For `band` and `rubric` golds, `max_gap` limits how far apart the two
scores may be, and the report shows the mean gap per `tags.bias`. Both calls of a pair share
`context.shared`, for what they must share:

```ruby
call do |input, context|
  juries = context.shared[:juries] ||= pick_juries(input) # picked once per pair
  MyScorer.call(input['text'], juries:)
end
```

### Checkpoints

A baseline only means something on the cases it ran on, so cases, labels and `eval.rb` live in
checkpoints. `EVAL=<name>` runs the newest one; only its `eval.rb` is loaded.

1. **Draft.** Edit its `eval.rb`, `cases.jsonl` and `labels.jsonl` freely.
2. **Frozen.** `save` freezes it: `BASE.json` records a hash of those three files, and `check` (so
   every run) fails if one changes. Saving again later, after a code change, is fine.
3. **New checkpoint.** To add cases, fix a gold or change `eval.rb`:

   ```shell
   bin/rails active_genie:eval:checkpoint EVAL=ticket_router SLUG=more_refund_cases
   ```

   It copies `eval.rb`, `cases.jsonl`, `labels.jsonl` and `NOTICE.md` (never `runs/` or
   `baselines/`) into a new draft, which `EVAL=ticket_router` now runs. While it's a draft, `check`
   shows what changed since the one before: rows added (`+ id`), removed (`- id`) and changed
   (`~ id: gold, why`).

A new checkpoint only pays for the cases it changed: a run reuses the output of another checkpoint of
the same eval when the input, provider, model and code are the same. When an eval has more
checkpoints than `keep_checkpoints` (3 by default), `check` warns; delete the oldest folders by hand
when no branch needs them.

### Settings (`config.yml`)

Every setting is optional. `dev:` sets the provider and model of runs (else your app's config),
`judge:` the judge, `usd_per_million_tokens:` prices for the cost estimate, `default_tokens_per_call:`
the estimate before a run measured it, `watch:` the files of an `eval.rb` without `watch`,
`concurrency:` how many cases run at once (default 1), and `keep_checkpoints:` (default 3).

## Good practices

- **Read before you grade.** Run the feature on real inputs and read every output, its reasoning
  too, before trusting any gold. The ways it fails become your tags and your hardest cases.
- **Fix the spec before reaching for a technique.** If a failing output shows the prompt never
  asked for what you expected, fix the prompt. Measure, and try stronger levers (examples, another
  design, ActiveGenie's juries or debates), only when the prompt is clear and the failure remains.
- **Use real cases, without real people in them.** Remove names, emails and secrets first.
- **Keep a test pool you never tune on**, and change one thing at a time.
- **Don't trust a change smaller than the MDE.** Add cases instead.
- **Use the judge as a fallback.** Deterministic checks first.
- **One eval per feature.** A small eval you run on every change beats a big one you never run.
