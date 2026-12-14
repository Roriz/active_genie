# HelpSteer2 (NVIDIA), validation split

The `helpsteer2_*` rows in this checkpoint's `cases.jsonl` (inputs and gold score bands) are
derived from [nvidia/HelpSteer2](https://huggingface.co/datasets/nvidia/HelpSteer2) under the
[Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/)
license.

- Source: `validation.jsonl.gz` at revision `990b2711a36180dd19d9c94b8627844866f8982a`
  (SHA-256 `610eeb5289494d613c4c0f70aade2df8df0b499f3a24e76d232f74e6909d010a`), from
  <https://huggingface.co/datasets/nvidia/HelpSteer2/resolve/990b2711a36180dd19d9c94b8627844866f8982a/validation.jsonl.gz>.
- Copy: [`tasks/eval_sources/helpsteer2/data/validation.jsonl.gz`](../../../tasks/eval_sources/helpsteer2/data/validation.jsonl.gz)
  is a verbatim, unmodified copy of that file, committed so
  [`build.rb`](../../../tasks/eval_sources/helpsteer2/build.rb) reads it instead of downloading it. It
  must keep the SHA-256 above; `build.rb` refuses to run otherwise. `tasks/` is not shipped with
  the gem.
- Paper: Zhilin Wang, Yi Dong, Olivier Delalleau, Jiaqi Zeng, Gerald Shen, Daniel Egert, Jimmy J.
  Zhang, Makesh Narsimhan Sreedhar, and Oleksii Kuchaiev. "HelpSteer2: Open-source dataset for
  training top-performing reward models." NeurIPS 2024.
- Changes (`build.rb`): picks 30 clean, single-turn prompt/response pairs (10 low, 10 mid, 10 high)
  where human helpfulness and correctness scores agree, and maps the 0–4 ratings to 0–100 score
  bands (`[0, 35]`/`[0, 45]` for low, `[25, 70]` for mid, `[65, 100]` for high).
