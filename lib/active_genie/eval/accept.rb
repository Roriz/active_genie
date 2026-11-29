# frozen_string_literal: true

require 'stringio'

module ActiveGenie
  module Eval
    # `eval:accept`, free: the cases without a gold, each with the output its last run cached, and the
    # gold that output would make. Accepting one appends a label to labels.jsonl, as an agent's pass
    # would, with the labeler "you": a person read the output and settled the case (see Labeling).
    #
    # One variant is read (the first, unless one is named), and for a twin row its own input's output.
    class Accept
      # `values`/`gold` are nil, and `problem` says why, when the output can't be a gold.
      Candidate = Struct.new(:item, :record, :label_values, :gold, :problem, keyword_init: true) do
        def output = record.dig('output', 'data')
        def reasoning = record.dig('output', 'reasoning')
      end

      attr_reader :variant

      def initialize(system:, variant: nil)
        @system = system
        @definition = system.definition
        raise CustomGraderLabelingError, @definition.ref if @definition.custom_grader?

        @variant = variant || @definition.variant_names.first
        @kind = Labeling.written_kind(@definition, Store.stored_rows(@definition))
      end

      # The cases with no gold, of this variant.
      def items
        @items ||= Selection.call(@definition, 'full').select { |item| item.variant == @variant && item.gold.nil? }
      end

      # The cases with no gold that have an output for this code, from this checkpoint's run or a
      # reusable one of another checkpoint.
      def candidates
        @candidates ||= begin
          runner = Runner.new(system: @system, items:, io: StringIO.new)
          items.filter_map do |item|
            record = item.cached_record(runner.record_path(item)) || runner.reusable(item)
            candidate(item, record) if record
          end
        end
      end

      # The cases with no gold and no output for this code yet.
      def unrun
        items - candidates.map(&:item)
      end

      def accept!(candidate)
        Store.append_jsonl(@definition.path('labels.jsonl'),
                           { 'id' => candidate.item.id, 'pass' => 'a', 'labeler' => Labeling::PERSON,
                             'values' => candidate.label_values })
      end

      private

      def candidate(item, record)
        return Candidate.new(item:, record:, problem: "the run errored: #{record['error']}") if record['error']

        values = Labeling.values_for(record.dig('output', 'data'), @kind)
        gold = Labeling.gold_for(values, @kind)
        return Candidate.new(item:, record:, label_values: values, gold:) if gold

        Candidate.new(item:, record:, problem: 'this output can\'t be a gold (empty, or a pick the two orders ' \
                                               'disagree on): label it by hand (evals/LABELING.md)')
      end
    end
  end
end
