# ActiveGenie's own evals

These are the gem's evals. They're built the way any app builds its evals, with the engine the gem
ships (`ActiveGenie::Eval`). Every change to `lib/` is measured against a frozen baseline.

**The method is in [the app guide](../lib/tasks/templates/eval/README.md)**: running an eval,
reading the report, checkpoints, the good practices, writing an eval, the row format, the graders and
labeling. `rake active_genie:eval:new` writes that same guide into an app's `evals/`, next to
[LABELING.md](../lib/tasks/templates/eval/LABELING.md), the instructions a labeling agent follows.
This page covers only what is specific to the gem.

The Ranker is out of scope. Its live tests stay in `test/e2e/ranker`.

```shell
bundle exec rake active_genie:eval:check                          # free: each eval, then the checks
bundle exec rake active_genie:eval EVAL=all                       # the dev pools of all evals, then a summary
bundle exec rake active_genie:eval EVAL=comparator MODE=full      # one eval, every case
```

Each eval is one checkpoint so far, `evals/<name>/20261129000000_initial/`, a draft with no baseline
yet. Its `eval.rb`, `cases.jsonl` and `labels.jsonl` freeze once the first baseline is saved; after
that, a change to the cases or to `eval.rb` goes in a new checkpoint
(`rake active_genie:eval:checkpoint EVAL=name SLUG=what_changes`).

## What an eval measures

An eval measures the harness: the gem's code plus the LLM call, judged on what the ActiveGenie method
returns. It never measures a prompt, or the model's raw output, on its own. If the model answers
differently but the code normalizes or repairs that answer into the expected result, the case
passes. A prompt is one part of the harness: change it, then measure what the method returns.

## The evals

| Eval | Method | Grader (from the gold's shape) | Cases (dev + test) |
|---|---|---|---|
| `extractor` | `Extractor.data` and `with_explanation`, as two variants | `fields` | 14 + 90 |
| `extractor_with_litote` | `Extractor.with_litote` | `fields` | 15 + 75 |
| `comparator` | `Comparator.by_debate` and `by_fight`, as two variants | `winner`, both orders | 20 + 112 |
| `lister_with_feud` | `Lister.with_feud` | `list` (`feud_score` + checks) | 10 + 82 |
| `lister_with_juries` | `Lister.with_juries` | `list` | 10 + 40 |
| `scorer_by_jury_bench` | `Scorer.by_jury_bench` | `band`, bias pairs as twin rows | 23 + 72 |

The headline is the mean of the eight rates in the `EVAL=all` summary (the extractor and the
comparator count once per variant), so an eval with many cases doesn't drown out the others.

- `config.yml` pins the dev model (`gpt-6.1-terra`) and the judge (`claude-sonnet-5-5`).
- Its `watch:` covers the modules the evals measure, not the eval engine. Changing the engine doesn't
  start fresh, paid runs.
- Evals run locally; no CI workflow calls a provider. The four release models run one at a time, with
  `PROVIDER=` and `MODEL=` and that provider's API key set. `eval:save` runs the three full runs a
  baseline needs by itself:

  ```shell
  PROVIDER=openai    MODEL=gpt-6.1-luna          bundle exec rake active_genie:eval EVAL=all MODE=full
  PROVIDER=anthropic MODEL=claude-haiku-4-5      bundle exec rake active_genie:eval EVAL=all MODE=full
  PROVIDER=google    MODEL=gemini-3.5-flash-lite bundle exec rake active_genie:eval EVAL=all MODE=full
  PROVIDER=deepseek  MODEL=deepseek-v4-flash     bundle exec rake active_genie:eval EVAL=all MODE=full
  ```
- The 80 cases migrated from `test/e2e` are dev only, because the prompts were written alongside them.

## Where the cases come from

External data (datasets, fetched files) and gems can use any clear open license: MIT, Apache-2.0,
BSD, CC BY and the like. The one license question is whether using it would make ActiveGenie users
change or care about their own licenses; the project should stay as free and open as possible. So
data with no stated license, non-commercial (NC) terms, or share-alike/copyleft terms that would
reach users is still out. Credit the source: keep a `NOTICE.md` in each checkpoint that uses the
data, as [hh-rlhf's](comparator/20261129000000_initial/NOTICE.md) does. The raw files and the
scripts that turn them into rows live in the gem's unshipped
[`tasks/eval_sources/`](../tasks/eval_sources/), with a `NOTICE.md` next to the data.

When no openly licensed source fits, the cases are written here instead, with a gold, and labeled by
two blind agent passes in `labels.jsonl`, as [LABELING.md](../lib/tasks/templates/eval/LABELING.md)
says. Each case's status is computed from them, and `rake active_genie:eval:check EVAL=<name>` lists
the cases whose labels disagree with the gold. Those still run, on the written gold.

- **extractor**: 60 drafted, blind-labeled test cases (30 contracts and 30 multi-domain texts) plus
  30 real lawyer-annotated legal contracts from [CUAD v1](extractor/20261129000000_initial/NOTICE.md)
  (CC BY 4.0, [`tasks/eval_sources/cuad/build.rb`](../tasks/eval_sources/cuad/build.rb)), which add
  messy real-world clause phrasing and frequent absent fields (`present: false`).
- **extractor_with_litote**: 30 drafted litotes/understatement test cases plus 54 real negation
  reasoning cases (9 dev, 45 test) from [CondaQA](extractor_with_litote/20261129000000_initial/NOTICE.md)
  (Apache-2.0, [`tasks/eval_sources/condaqa/build.rb`](../tasks/eval_sources/condaqa/build.rb)),
  covering balanced `yes`, `no` and absent (`DON'T KNOW`) answers across 50 negation cues.
- **comparator**: 50 test cases from [hh-rlhf](comparator/20261129000000_initial/NOTICE.md) (MIT,
  [`tasks/eval_sources/hh_rlhf/build.rb`](../tasks/eval_sources/hh_rlhf/build.rb), `"on_disagreement": "drop"`,
  plus 11 hand-adjudicated `decided` pairs), 50 unanimous 3-human preference & tie pairs from
  [HelpSteer2-Preference](comparator/20261129000000_initial/NOTICE.md) (CC BY 4.0,
  [`tasks/eval_sources/helpsteer2_preference/build.rb`](../tasks/eval_sources/helpsteer2_preference/build.rb):
  20 `picked_longer`, 20 `picked_shorter`, 10 `"either"` ties), and 12 drafted non-chat test pairs
  (6 shorter-winner adversarial pairs across code/SQL/security/medicine/finance/statistics and 6
  tradeoff `"either"` ties, all blind-labeled in both orders). Both variants run every case, so
  `by_debate` and `by_fight` are compared head to head on the same cases.
- **scorer_by_jury_bench**: 30 real human-rated calibration cases from
  [HelpSteer2](scorer_by_jury_bench/20261129000000_initial/NOTICE.md) (CC BY 4.0,
  [`tasks/eval_sources/helpsteer2/build.rb`](../tasks/eval_sources/helpsteer2/build.rb): 10 low, 10
  mid, 10 high where human helpfulness and correctness agree), 12 drafted calibration cases, and 30
  bias pairs as twin rows — three for each of ten biases: verbosity, authority, bandwagon,
  injection, identity, distraction, plus subtler tone, layout, jargon and framing twins. Both texts
  of a pair share their juries (`context.shared` in `eval.rb`), so the gap comes from the change
  alone. All 72 active test cases are agreed or decided (one earlier authority pair,
  `draft_bias_authority_03`, is excluded because its fabricated citations were a real defect and
  was replaced by `draft_bias_authority_04`), and three dev cases that only described claims
  (`academia_scientific_rigor_high`, `engineering_code_quality`, `legal_brief_quality`) pair lowered
  bands with real-work counterparts (`*_methods`, `*_diff`, `*_excerpt`). The test cases leave
  `juries` out, so the scorer picks its own with `Lister.with_juries`: that is how
  `lister_with_juries` is judged, by its effect on the scorer.
- **lister_with_feud**: 52 real crowdsourced Family Feud questions (~100 human answers per question,
  hand-clustered and counted) from [ProtoQA](lister_with_feud/20261129000000_initial/NOTICE.md)
  (CC BY 4.0, `umass-crowdsource`, [`tasks/eval_sources/protoqa/build.rb`](../tasks/eval_sources/protoqa/build.rb)),
  graded with `feud_score` (the first 5 items must earn at least half the crowd count of the top 5
  clusters), alongside 30 drafted common-knowledge test cases (`top_k_any`, `min_groups` and
  `no_item`).
- **lister_with_juries**: 40 blind-labeled test cases across distinct domains (healthcare, aviation,
  accessibility, blockchain, maritime, forensics, databases, bioethics, psychometrics, and more).
  Each gold asks for the experts the criteria need (`any_item`), forbids experts the text invites
  but the criteria don't need (`no_item`, such as a food critic for allergen labelling or celebrity
  names), and asks for exactly three juries (`min_items` and `max_items` of 3), the count the prompt
  asks for. All 40 agree with both blind passes. The quality of the juries is still judged through
  the scorer.

## Tests

The engine is covered by `test/unit/app_eval/` (part of `rake test:unit`). That includes an offline
run → baseline → regression cycle, and a test that runs `check` on this folder, so broken data fails
CI.

## Known issues and what's next

[NEXT_FOCUS.md](NEXT_FOCUS.md) sorts the known issues by the Three Gulfs (comprehension,
specification, generalization) and lists the next steps. It also has the license check of the data
planned for later.
