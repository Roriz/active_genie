# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # A gold has none of the keys that pick a grader, so the engine can't tell how to grade it.
    class UnknownGoldShapeError < Error
      CODE = 'AG-E230'
      MESSAGE = '%<where>s: the gold %<gold>s has no key that says how to grade it.'
      FIX = <<~FIX
        A gold's key picks its grader. Use one of these shapes:

          {"fields": {"intent": {"present": true, "check": "eq", "value": "refund"}}}
          {"band": [60, 100]}
          {"checks": [{"type": "any_item", "any_of": ["apple"]}]}
          {"winner": "a"}
          {"rubric": "Polite and answers the question.", "band": [70, 100]}

        Or grade with your own block in eval.rb: `grader { |output, gold, row| ... }`.
      FIX

      def initialize(where, gold)
        super(where:, gold: JSON.generate(gold)[0, 200])
      end
    end
  end
end
