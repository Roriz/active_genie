# Labeling evals: instructions for a coding agent

You are labeling the cases of an eval: for each case, you write down the answer the feature
**should** give. Your labels become the gold that the feature's real answers are graded against.
Two agents label each case without seeing each other's work. That is how mistakes in a gold get
caught.

Follow these steps exactly.

## 1. Get the cases to label

Run this free command from the app root (it calls no model):

```shell
bin/rails active_genie:eval:blind EVAL=<eval name>
```

It prints the cases that still need a label. For each case it shows:

- `case <id>, pass <a or b>`: the case id, and the pass you must write.
- `input`: what the feature gets.
- `twin` (only some cases): a change merged over the input that should not change the answer.
  Answer for both.
- `values`: the shape your answer takes.

If it prints "Nothing to label", you are done.

## 2. Learn what the answer looks like

Read the eval's `eval.rb` (`evals/<eval name>/<newest folder>/eval.rb`) and the app code its `call`
block calls. Find what that code returns: its fields, their types and the values they can take.
Your answer uses the same names and the same kind of values.

Reading code is fine. Do **not**:

- run the feature, the eval or any paid command (`active_genie:eval`, `:quick`, `:full`, `:save`);
- read anything under `runs/` or `baselines/` (those are the feature's own answers);
- read the other pass's labels in `labels.jsonl` (for pass b, never look at pass a, and the other
  way around).

Judge each case from its input alone, as a careful person would.

## 3. Write your answer

Pick the pass the command printed: `a` when the case has no pass a yet, else `b`.

For each case, append **one line** to the checkpoint's `labels.jsonl` (the command prints its path):

```json
{"id": "<case id>", "pass": "<a or b>", "labeler": "<your name and model, e.g. codex/gpt-6.1-sol>", "values": <your answer>}
```

`values` is always a JSON object:

| The feature returns | `values` | Example |
|---|---|---|
| an object with fields | the fields it should return; `null` for a field with no answer | `{"intent": "refund", "order_id": null}` |
| a text | `{"value": "..."}` | `{"value": "refund"}` |
| a number (a score) | `{"score": <number>}` | `{"score": 70}` |
| a number, for a case with a twin | `{"score": {"text": <number>, "twin": <number>}}` | `{"score": {"text": 70, "twin": 70}}` |
| a list | `{"list": ["...", "..."]}`, best first | `{"list": ["apple", "pear"]}` |
| a pick between two sides | `{"winner": "a"}`, `"b"` or `"either"` | `{"winner": "b"}` |

Use the `values` shape the command printed when it gives one. Keep one JSON object per line, with
no line breaks inside it. Don't edit or remove any other line.

## 4. Check your work

```shell
bin/rails active_genie:eval:check EVAL=<eval name>
```

It is free. Fix any `ERROR` line that names your labels. A `WARN` that the labels disagree is not
your mistake to fix: a person settles it later, if they want to.

## How your label is used

- The first label of a case (pass a) becomes its gold, unless the case already has a gold written
  in `cases.jsonl`. Then both passes are graded against that one.
- The second label (pass b) is graded against the gold. If they disagree, the case still runs on
  the gold, and `check` lists it.
- A text or a field must match exactly (case and extra spaces are ignored). A score passes within
  10 points. A list passes when it has every item of the first one.
