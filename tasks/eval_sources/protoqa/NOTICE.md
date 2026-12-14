# ProtoQA crowdsourced dev set

The `protoqa_*` rows in this checkpoint's `cases.jsonl` (inputs and gold answer clusters/counts)
are derived from [iesl/protoqa-data](https://github.com/iesl/protoqa-data) under the
[Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/)
license.

- Source: `data/dev/dev.crowdsourced.jsonl` at commit `c6c5696cd0cc18d990499a431c2923cef8003104`
  (SHA-256 `cd3bec04e9ec9294ebf5b75eda6eb0d5abcffec926407eaf852be9c744c67ce5`), from
  <https://raw.githubusercontent.com/iesl/protoqa-data/c6c5696cd0cc18d990499a431c2923cef8003104/data/dev/dev.crowdsourced.jsonl>.
- Origin: these 52 questions carry `"source": "umass-crowdsource"` — collected directly by the
  ProtoQA authors from ~100 crowdworkers per question and clustered by hand (not scraped from fan
  sites).
- Copy: [`tasks/eval_sources/protoqa/data/dev.crowdsourced.jsonl`](../../../tasks/eval_sources/protoqa/data/dev.crowdsourced.jsonl)
  is a verbatim, unmodified copy of that file, committed so
  [`build.rb`](../../../tasks/eval_sources/protoqa/build.rb) reads it instead of downloading it. It
  must keep the SHA-256 above; `build.rb` refuses to run otherwise. `tasks/` is not shipped with
  the gem.
- Paper: Michael Boratko, Xiang Li, Tim O'Gorman, Rajarshi Das, Dan Le, and Andrew McCallum.
  "ProtoQA: A Question Answering Dataset for Prototypical Common-Sense Reasoning." EMNLP 2020.
- Changes (`build.rb`): each question's `original` text becomes `input.theme`, and its hand-clustered
  answer groups and counts become a `feud_score` check (`k: 5`, `min: 0.5`).
