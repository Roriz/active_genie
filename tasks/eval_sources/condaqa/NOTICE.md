# CondaQA

The `condaqa_*` rows in this checkpoint's `cases.jsonl` (inputs and gold) are derived from CondaQA,
licensed under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).

- Source: <https://huggingface.co/datasets/lasha-nlp/CONDAQA>, commit
  `3c9caa2f2f6960711e7f4d2e800581def2b6c183`, `test.json` (SHA-256
  `ffd7f4ad85689b2317283430a226cd759c3ccc40070e6a32652e7ae84ae90e8e`).
- Paper: Abhilasha Ravichander, Matt Gardner, and Ana Marasović. "CondaQA: A Contrastive Reading
  Comprehension Dataset for Reasoning about Negation." EMNLP 2022.
- Changes (`tasks/eval_sources/condaqa/build.rb`): picks 54 distinct passages (9 dev, 45 test),
  turns each question into a one-field extraction (`answer`: `yes` or `no`), copies the passage
  text unchanged, and maps `"DON'T KNOW"` to absent gold (`present: false`).
