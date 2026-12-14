# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # `eval:save` was asked for a baseline while some cases that run have no gold yet.
    class MissingGoldError < Error
      CODE = 'AG-E214'
      MESSAGE = 'Not saved: %<count>s case(s) of %<eval>s have no gold yet: %<ids>s.'
      FIX = <<~FIX
        A baseline only counts cases with a gold. Give each one a gold, then save again:

        - ask two coding agents to label them, following evals/LABELING.md
          (`rake active_genie:eval:blind EVAL=%<eval>s` prints what they label), or
        - read the outputs and accept the right ones: `rake active_genie:eval:accept EVAL=%<eval>s`, or
        - set "status": "excluded" on a row in cases.jsonl to leave it out.
      FIX

      def initialize(eval_name, ids)
        ids = Array(ids)
        shown = ids.first(10).join(', ') + (ids.size > 10 ? ", and #{ids.size - 10} more" : '')
        super(eval: eval_name, count: ids.size, ids: shown)
      end
    end
  end
end
