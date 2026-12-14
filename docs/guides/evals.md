# Evaluating your features

An LLM feature can break without any test failing. A new model, a reworded prompt or a parser
change can turn a right answer into a plausible wrong one. ActiveGenie ships the eval engine we use
on the gem itself, so you can measure your own features the same way.

An eval runs your feature's **real code**: the prompt, the model call and the parsing, exactly as
your app does them. It runs on cases you keep in your repository, grades every answer against the
right one (its gold), and compares each change with a saved baseline, using statistics that tell a
real change apart from model noise. Your feature doesn't need to use ActiveGenie for this to work.

The engine comes from the gem, so `bundle update` brings its fixes. The data is yours: the cases,
labels and baselines live in `evals/` and are versioned with your app.

## What an eval measures

An eval measures the harness: your code plus the model call, judged on what your code returns, not
the raw model text. If the model answers in another way but your code repairs it into the right
result, the case passes. A prompt is one part of the harness: change it, then measure what the
harness returns.

## Your first checkpoint

In a Rails app, load the tasks in your `Rakefile` (see [Installation](/introduction/installation)):

```ruby
ActiveGenie.load_tasks
```

Then seven steps, with no eval experience needed:

1. **Make the eval.** `bin/rails active_genie:eval:new EVAL=ticket_router`. It writes the eval's first
   checkpoint, `evals/ticket_router/<timestamp>_initial/`, and the shared files of `evals/` if they
   are missing: `config.yml` (all optional: runs use your app's own ActiveGenie config), the guide
   `README.md`, `LABELING.md` for labeling agents, and `.gitignore`.
2. **Call your feature.** Point the `call` block of `eval.rb` at it:

   ```ruby
   ActiveGenie::Eval.define 'ticket_router' do
     call { |input, context| TicketRouter.new.call(input['text']) }
     watch 'app/services/ticket_router.rb', 'app/prompts/ticket_router/**/*'
   end
   ```

   `watch` lists the files the feature depends on. Each case's output is cached until one changes.
3. **Paste real inputs** into `cases.jsonl`, one line per case: `{"id": "refund_double_charge",
   "input": {"text": "I was charged twice."}}`. 20 to 30 is a good start. Remove personal data first.
4. **Have two coding agents label them.** Ask one (Codex, Claude Code, ...) to "label the
   ticket_router eval, following evals/LABELING.md", then a second one. Each writes the answer it
   expects for every case into `labels.jsonl`, without seeing the other's. The first label becomes
   the gold, and the second checks it.
5. **Check it**, for free: `bin/rails active_genie:eval:check EVAL=ticket_router`.
6. **Run it**: `bin/rails active_genie:eval EVAL=ticket_router MODE=full`. It shows what it would cost
   and asks before it spends anything.
7. **Save the baseline**: `bin/rails active_genie:eval:save EVAL=ticket_router`. A baseline is three
   full runs, so `save` runs what is missing (it asks first), then saves and freezes the checkpoint.
   It works on any branch: the baseline is the code in that commit, and merges with it.

## Running it

```shell
bin/rails active_genie:eval EVAL=ticket_router              # the dev cases
bin/rails active_genie:eval EVAL=ticket_router MODE=full    # every case
```

A run shows the eval first: how many cases it has, how varied they are, how many are cached, and what
the rest would cost and take. Then it asks `Run it? [y/N]`. `YES=1` answers for you. In CI, where
there is no terminal, `YES=1` is required, so nothing is ever paid by accident.

When it finishes, the report is printed, and also written as markdown you can paste into a pull
request:

```
intent: gold ↓ · predicted →
            billing  delivery  refund  other
  billing         ·         ·       4      ·
  delivery        ·         3       ·      1
  refund          ·         ·       4      ·
  other           ·         ·       ·      2
accuracy 64% (9/14) · most confused: billing → refund (4), delivery → other (1)
```

The report has the pass rate with its confidence interval and the smallest change this many cases
can detect (MDE), the change against the baseline with an exact McNemar p-value, confusion matrices,
and the cases that broke, got fixed or failed. Cases without a gold run, so you can read their
outputs, but don't count, and the report lists them. On the dev cases it ends with a verdict:
**STOP** (a case that always passed now fails), **LOOK** (something else broke or errored) or
**GO**.

The loop: change a prompt, a model or the code around the call, run it until it says GO, run
`MODE=full` before merging, and save the new baseline when you're happy.

## Where the gold comes from

The shape of a gold picks how it is graded, so `eval.rb` needs no grader: `fields` for answers with
named parts (with checks such as `eq`, `one_of`, `regex`, `contains_any`, numeric ranges and dates),
`band` for a score, `checks` for a list, `winner` for a pick between two, and `rubric` for free text
scored by an LLM judge. A block in `eval.rb` grades with your own code instead.

- **Two blind agent labels** (the default): pass a becomes the gold, and pass b is graded against it.
  When they disagree, the case still runs on the first label, and `check` lists it. Settling it is
  optional (`"status": "decided"` or `"excluded"` in the row).
- **Accepting outputs**: `bin/rails active_genie:eval:accept EVAL=ticket_router` shows each case
  without a gold, with its last output, and stores the ones you accept as their gold.
- **A gold written in the row** always wins.

`save` refuses while a case has no gold. The judge is needed only for `rubric` golds and fields marked
`judge: true`; `check` tells you to pin one in `config.yml` when it is.

## Checkpoints

A baseline only means something on the cases it ran on, so an eval's cases, labels and `eval.rb`
live in checkpoints: `evals/<name>/<timestamp>_<slug>/`, named like Rails migrations.
`EVAL=ticket_router` runs the newest one, and `EVAL=ticket_router/20260101120000` pins another.

A checkpoint is a draft until its first baseline is saved, which freezes it: `check` fails if a
frozen checkpoint's files change. To add cases or change a gold, start a new checkpoint:

```shell
bin/rails active_genie:eval:checkpoint EVAL=ticket_router SLUG=more_refund_cases
```

The new checkpoint reuses the cached outputs of every case it didn't change, so it pays only for
what is new. When an eval has more than `keep_checkpoints` (3 by default), `check` warns and you
delete the oldest folders by hand.

## Comparing versions and checking for bias

- **Variants.** `variant(:v1) { ... }` and `variant(:v2) { ... }` in one eval run two prompts, models
  or designs on the same cases. The report compares them head to head:
  `v1 vs v2 on 30 shared cases: +1 / -6, McNemar p=0.125`.
- **Twin rows.** A row with a `twin` holds the same input with one change that should not matter, such
  as a claimed credential, padding or the author's name. It passes only when the answer doesn't move.
- **Several evals at once.** `EVAL=all` runs every eval behind one question and ends with a summary.

## Good practices

- **Read before you grade.** Read the outputs, their reasoning too, before you trust any gold.
- **Fix the prompt first.** If an output shows the prompt never asked for what you expected, fix the
  prompt. Measure, and reach for stronger techniques, only when the failure remains.
- **Keep a test pool you never tune on**, and change one thing at a time. A case without a `pool` gets
  one from its id: about 30% go to test.
- **Don't trust a change smaller than the MDE.**
- **Never commit personal data.**

The `evals/README.md` that `active_genie:eval:new` writes covers every task, gold shape and status in
detail.
