# hh-rlhf (Anthropic), helpful-base test split

[`data/helpful-base-test.jsonl.gz`](data/helpful-base-test.jsonl.gz) is a verbatim, unmodified copy
of `helpful-base/test.jsonl.gz` from
[Anthropic/hh-rlhf](https://huggingface.co/datasets/Anthropic/hh-rlhf)
([github.com/anthropics/hh-rlhf](https://github.com/anthropics/hh-rlhf)) at revision
`09be8c5bbc57cb3887f3a9732ad6aa7ec602a1fa` (SHA-256
`8be3fc1a13b27901631696f2be6f184c799f1baeaf145f53ac5db24960adc37b`), under the MIT License:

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

`build.rb` drafts the comparator's `hh_*` cases from it. What it changes, and the checkpoint the rows
went into, are described in that checkpoint's `NOTICE.md`
(`evals/comparator/<checkpoint>/NOTICE.md`).
