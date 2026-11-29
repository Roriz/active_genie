# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # `eval:blind` or `eval:accept` was asked of an eval whose grader is a block: labels can't make the
    # gold a custom block reads.
    class CustomGraderLabelingError < Error
      CODE = 'AG-E219'
      MESSAGE = '%<eval>s grades with its own block, so labels cannot make its gold.'
      FIX = <<~FIX
        Write each row's "gold" in evals/%<eval>s/cases.jsonl by hand, in the shape your grader
        block reads. Or remove the `grader` block from eval.rb, and the gold's shape picks a built-in
        grader that labels can fill.
      FIX

      def initialize(eval_name)
        super(eval: eval_name)
      end
    end
  end
end
