# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # The golds of one eval have different shapes, or a shape other than the grader eval.rb names, so
    # its cases would be graded different ways.
    class MixedGoldShapesError < Error
      CODE = 'AG-E231'
      MESSAGE = '%<eval>s: its golds are graded different ways (%<shapes>s).'
      FIX = <<~FIX
        One eval grades every case the same way, so give every gold the same shape (the same key:
        fields, band, checks, winner or rubric). A gold written in cases.jsonl and one made from
        labels.jsonl count the same. For different kinds of answers, make two evals:
        `rake active_genie:eval:new EVAL=other_name`.
      FIX

      # `shapes`: { shape => example case ids }.
      def initialize(eval_name, shapes)
        shown = shapes.map do |shape, ids|
          ids.empty? ? shape : "#{shape}: #{ids.first(3).join(', ')}#{', ...' if ids.size > 3}"
        end
        super(eval: eval_name, shapes: shown.join('; '))
      end
    end
  end
end
