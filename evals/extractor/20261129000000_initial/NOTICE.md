# CUAD v1 (Contract Understanding Atticus Dataset)

The `cuad_*` rows in this checkpoint's `cases.jsonl` (inputs and gold) are derived from CUAD v1 by
The Atticus Project, licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

- Source: <https://zenodo.org/records/4595826> (`CUAD_v1.zip`, SHA-256
  `88b694d99007d39777fa44cd72daf8297773d285dc3eab0091ba32078888d18e`).
- Paper: Dan Hendrycks, Collin Burns, Anya Chen, and Spencer Ball. "CUAD: An Expert-Annotated NLP
  Dataset for Legal Contract Review." NeurIPS 2021 Datasets and Benchmarks.
- Changes (`tasks/eval_sources/cuad/build.rb`): picks 30 contracts of at most 30,000 characters,
  removes trailing line whitespace, and maps the normalized answers in `master_clauses.csv` to the
  10-field schema (dates to ISO 8601, Yes/No to booleans, blank answers to `present: false`).
