# HelpSteer2 Preference (NVIDIA)

The `hs2p_*` rows in `evals/comparator/20261129000000_initial/cases.jsonl` (inputs and gold) are
derived from [nvidia/HelpSteer2](https://huggingface.co/datasets/nvidia/HelpSteer2) under the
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
