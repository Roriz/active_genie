# hh-rlhf (Anthropic), helpful-base test split

The `hh_*` rows in this checkpoint's `cases.jsonl` (inputs and gold) and their labeling passes in
its `labels.jsonl` are derived from
[Anthropic/hh-rlhf](https://huggingface.co/datasets/Anthropic/hh-rlhf)
([github.com/anthropics/hh-rlhf](https://github.com/anthropics/hh-rlhf)), under the MIT License:

```
MIT License

Copyright (c) 2022 Anthropic

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- Source: `helpful-base/test.jsonl.gz` at revision `09be8c5bbc57cb3887f3a9732ad6aa7ec602a1fa`
  (SHA-256 `8be3fc1a13b27901631696f2be6f184c799f1baeaf145f53ac5db24960adc37b`), from
  <https://huggingface.co/datasets/Anthropic/hh-rlhf/resolve/09be8c5bbc57cb3887f3a9732ad6aa7ec602a1fa/helpful-base/test.jsonl.gz>.
- Copy: [`tasks/eval_sources/hh_rlhf/data/helpful-base-test.jsonl.gz`](../../../tasks/eval_sources/hh_rlhf/data/helpful-base-test.jsonl.gz)
  is a verbatim, unmodified copy of that file, committed so
  [`build.rb`](../../../tasks/eval_sources/hh_rlhf/build.rb) reads it instead of downloading it. It
  must keep the SHA-256 above; `build.rb` refuses to run otherwise. The `hh_*` rows are derived
  from it. `tasks/` is not shipped with the gem.
- Paper: Bai et al. "Training a Helpful and Harmless Assistant with Reinforcement Learning from Human
  Feedback." 2022.
- Changes (`build.rb`): the shared conversation becomes the `criteria` and the two last replies the
  players, with the side picked by a hash; conversations with sensitive topics, more than two user
  turns or very short or long replies are left out.

---

# HelpSteer2 Preference (NVIDIA)

The `hs2p_*` rows in this checkpoint's `cases.jsonl` (inputs and gold) are derived from
[nvidia/HelpSteer2](https://huggingface.co/datasets/nvidia/HelpSteer2) under the
[Creative Commons Attribution 4.0 International (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/)
license.

- Source: `preference/preference.jsonl.gz` at revision `990b2711a36180dd19d9c94b8627844866f8982a`
  (SHA-256 `a5cd48600fb7a330cf0ccc8f59051e24e8f236907c379f42eff1ba18da55204b`), from
  <https://huggingface.co/datasets/nvidia/HelpSteer2/resolve/990b2711a36180dd19d9c94b8627844866f8982a/preference/preference.jsonl.gz>.
- Paper: Zhilin Wang, Alexander Bukharin, Olivier Delalleau, Daniel Egert, Gerald Shen, Jiaqi Zeng,
  Oleksii Kuchaiev, and Yi Dong. "HelpSteer2-Preference: Complementing Ratings with Preferences."
  2024.
- Changes (`tasks/eval_sources/helpsteer2_preference/build.rb`): selects 40 pairs where all three
  independent human annotators unanimously preferred one reply with `|strength| >= 2` (20
  `picked_longer`, 20 `picked_shorter`, side assigned by hash) and 10 human consensus ties
  (`preference_strength == 0`, all three raters in `-1..1`).
