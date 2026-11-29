# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Where each case's gold comes from, and whether its labels agree. Nothing is written back: the
    # status is computed from cases.jsonl and labels.jsonl every time a checkpoint is read.
    #
    #   evals/<name>/<checkpoint>/labels.jsonl  { "id", "pass": "a" | "b", "labeler", "values" }
    #
    # A case's gold is the "gold" written in its row, else pass a's values in full form (`gold_for`).
    # The other labels are graded against that gold with the eval's grader. Then:
    #
    #   (none)     a written gold and no label: runs
    #   no_gold    no gold yet: runs, so you can read the output, but doesn't count
    #   one_label  the gold is pass a, and pass b is missing: runs
    #   agreed     every label agrees with the gold: runs
    #   disagreed  a label doesn't: runs on the first one (the written gold, else pass a), and is listed
    #   dropped    a label disagreed, on a row marked `"on_disagreement": "drop"`: left out
    #
    # A row with a written gold and `"on_disagreement": "drop"` comes from a noisy source: its gold
    # counts only once both passes agree with it. Until then it is `no_gold`.
    #   decided    a person settled it, in the row or with `eval:accept` (labeler "you"): runs
    #   excluded   a person left it out, in the row
    module Labeling
      # The labeler `eval:accept` writes: a person who read the output and accepted it as the gold.
      PERSON = 'you'
      # Pass a's values -> the grader they stand for, when no written gold or eval.rb says.
      LABEL_KINDS = { %w[score] => 'band', %w[list] => 'list', %w[winner] => 'winner' }.freeze
      # How far from a labeled number a score may land and still pass.
      BAND_MARGIN = 10

      # `rows` with their gold and computed status; `disagreements` the fields a label disagrees on;
      # `kind` the eval's grader (eval.rb's, else the shape of its golds), nil while it has none.
      Statuses = Struct.new(:rows, :disagreements, :kind, keyword_init: true) do
        def count(status) = rows.count { |row| row['status'] == status }
      end

      module_function

      def statuses(definition)
        stored = Store.stored_rows(definition).map { |row| row.merge('pool' => row['pool'] || Store.pool(row['id'])) }
        kind = written_kind(definition, stored)
        passes = definition.custom_grader? ? { 'a' => {}, 'b' => {} } : passes(definition)
        disagreements = []
        rows = stored.map do |row|
          row, open = compute(definition, row, passes, kind)
          disagreements.concat(open)
          row
        end
        Statuses.new(rows:, disagreements:, kind: kind || rows.filter_map { |r| Graders.shape(r['gold']) }.first)
      end

      # The grader eval.rb names, else the shape of the golds written in cases.jsonl.
      def written_kind(definition, rows)
        return nil if definition.custom_grader?

        definition.grader || rows.filter_map { |row| Graders.shape(row['gold']) }.first
      end

      def compute(definition, row, passes, kind)
        a, b = passes.values_at('a', 'b').map { |by_id| by_id[row['id']] }
        written = !row['gold'].nil?
        row = row.merge('gold' => gold_for(a['values'], kind)) if !written && a
        return [row, []] if Store::STORED.include?(row['status']) # a person's status wins
        return [row.merge('status' => 'no_gold'), []] if row['gold'].nil?
        return [row.merge('status' => 'decided'), []] if !written && a['labeler'] == PERSON

        labels = written ? { 'a' => a, 'b' => b }.compact : { 'b' => b }.compact
        noisy = written && row['on_disagreement'] == 'drop'
        return [row, []] if labels.empty? && written && !noisy # a hand-written gold
        return [row.merge('status' => 'one_label'), []] if labels.empty? && !written

        open = open_fields(definition, row, labels)
        status = status(row, open)
        return [row.merge('gold' => nil, 'status' => 'no_gold'), []] if noisy && status == 'agreed' && labels.size < 2

        [row.merge('status' => status), open]
      end

      def status(row, open)
        return 'agreed' if open.empty?
        return 'dropped' if row['on_disagreement'] == 'drop' && open.any? { |f| f['disagreed'].any? }

        'disagreed'
      end

      # The cases that still need a pass, without their gold, outputs or other labels: what a blind
      # labeler gets. `values` shows the shape its answer takes.
      def blind(definition)
        raise CustomGraderLabelingError, definition.ref if definition.custom_grader?

        result = statuses(definition)
        labeled = passes(definition)['a']
        # Field names from the golds written in cases.jsonl only: never from another pass.
        golds = Store.stored_rows(definition).map { |r| r['gold'] }.grep(Hash)
        names = golds.flat_map { |gold| gold['fields'].is_a?(Hash) ? gold['fields'].keys : [] }.uniq
        result.rows.filter_map do |row|
          next unless %w[no_gold one_label].include?(row['status'])

          pass = labeled.key?(row['id']) ? 'b' : 'a'
          row.slice('id', 'input', 'twin').merge('pass' => pass, 'values' => answer(result.kind, names, row))
        end
      end

      # The shape of a label's `values`, in words a labeler can copy.
      def answer(kind, names, row)
        case kind
        when 'fields'
          return 'an object with the fields the feature returns (null when one has no answer)' if names.empty?

          "{#{names.map { |n| "\"#{n}\": ..." }.join(', ')}} (null when a field has no answer)"
        when 'band', 'rubric'
          row['twin'] ? '{"score": {"text": <number>, "twin": <number>}}' : '{"score": <number>}'
        when 'list' then '{"list": ["...", "..."]}'
        when 'winner' then '{"winner": "a" | "b" | "either"}'
        else 'what the feature should return, as an object (see evals/LABELING.md)'
        end
      end

      # { "a" => { id => label }, "b" => { id => label } }: the latest successful label per id.
      def passes(definition)
        labels = Store.labels(definition).reject { |r| r['error'] }
        odd = labels.map { |r| r['pass'] }.uniq - %w[a b]
        raise InvalidLabelPassError.new(definition.ref, odd) if odd.any?

        %w[a b].to_h { |p| [p, labels.select { |r| r['pass'] == p }.to_h { |r| [r['id'], r] }] }
      end

      # The fields a label disagrees on. `disagreed` names the passes whose value the gold rejects, and
      # `unjudged` those whose value only the judge could accept: it has no cached verdict.
      def open_fields(definition, row, labels)
        fields(definition, row['gold']).filter_map do |field, spec|
          values = labels.transform_values { |label| label['values'].is_a?(Hash) ? label['values'][field] : nil }
          verdicts = values.transform_values { |value| accepts?(definition, spec, value, twin: !row['twin'].nil?) }
          disagreed = verdicts.select { |_p, v| v == false }.keys
          unjudged = verdicts.select { |_p, v| v.nil? }.keys
          next if disagreed.empty? && unjudged.empty?

          { 'id' => row['id'], 'field' => field, 'gold' => spec, 'disagreed' => disagreed, 'unjudged' => unjudged,
            'values' => values }
        end
      end

      # The labeled fields of a gold: { name => spec }. A label answers each field's name: a `fields`
      # gold's own field names, `score` for band and rubric (a number, or {"text", "twin"} numbers for a
      # twin row), `list` for list, `winner` for winner ("a", "b" or "either", in the row's own terms).
      def fields(definition, gold)
        case Graders.kind(definition, gold)
        when 'fields' then gold.fetch('fields')
        when 'band', 'rubric' then { 'score' => gold }
        when 'list' then { 'list' => gold }
        when 'winner' then { 'winner' => gold }
        else {}
        end
      end

      # true or false, or nil when only the judge could accept the value and it has not ruled on it.
      def accepts?(definition, spec, value, twin: false)
        case Graders.kind(definition, spec)
        when 'band', 'rubric' then scored_within?(spec, value, twin:)
        when 'winner'
          unless value.nil? || Graders::Winner::SIDES.include?(value)
            raise InvalidWinnerLabelError.new(definition.ref, value)
          end

          value == spec['winner']
        when 'list'
          return false if Matchers.absent?(value)
          raise InvalidListLabelError.new(definition.ref, value) unless value.is_a?(Array)

          Graders::List.pass?(spec, value)
        else
          outcome = Graders::Fields.outcome(spec, value)
          outcome == 'unjudged' ? nil : Graders::Fields::RIGHT.include?(outcome)
        end
      end

      # A twin row's score label is {"text": n, "twin": n}: both in the band, as the grader needs, and
      # within `max_gap` when the gold has one.
      def scored_within?(spec, value, twin: false)
        scores = value.is_a?(Hash) ? value : { 'text' => value }
        text = Matchers.number(scores['text'])
        return Graders::Band.within?(spec, text) unless twin || spec.key?('max_gap')

        other = Matchers.number(scores['twin'])
        return false unless Graders::Band.within?(spec, text) && Graders::Band.within?(spec, other)

        !spec.key?('max_gap') || Graders::Band.gap(text, other).abs <= spec['max_gap']
      end

      # A label's values as a full-form gold, or nil when they can't be one. Without a `kind`, the
      # values' keys pick it: `score` a band, `list` a list, `winner` a winner, anything else fields.
      #
      #   {"intent": "refund", "order_id": null}  {"fields": {"intent": {"present": true, "check": "eq",
      #                                            "value": "refund"}, "order_id": {"present": false}}}
      #   {"score": 70}                           {"band": [60, 80]}
      #   {"list": ["apple", "pear"]}             {"checks": [{"type": "any_item", "any_of": ["apple"]}, ...]}
      #   {"winner": "a"}                         {"winner": "a"}
      def gold_for(values, kind = nil)
        return nil unless values.is_a?(Hash) && values.any?

        case kind || LABEL_KINDS.fetch(values.keys, 'fields')
        when 'fields' then { 'fields' => values.transform_values { |value| field_gold(value) } }
        when 'band' then band_gold(values['score'])
        when 'list' then list_gold(values['list'])
        when 'winner' then { 'winner' => values['winner'] } if Graders::Winner::SIDES.include?(values['winner'])
        end
      end

      def field_gold(value)
        Matchers.absent?(value) ? { 'present' => false } : { 'present' => true, 'check' => 'eq', 'value' => value }
      end

      # The labeled score ± BAND_MARGIN (both scores of a twin label), kept within 0..100 when the
      # scores are.
      def band_gold(score)
        scores = (score.is_a?(Hash) ? score.values : [score]).map { |s| Matchers.number(s) }
        return nil if scores.empty? || scores.any?(&:nil?)

        lo = scores.min - BAND_MARGIN
        hi = scores.max + BAND_MARGIN
        if scores.all? { |s| s.between?(0, 100) }
          lo = [lo, 0].max
          hi = [hi, 100].min
        end
        { 'band' => [lo, hi].map { |n| n == n.to_i ? n.to_i : n } }
      end

      def list_gold(list)
        items = Array(list).map { |item| item.to_s.strip }.reject(&:empty?).uniq
        { 'checks' => items.map { |item| { 'type' => 'any_item', 'any_of' => [item] } } } if items.any?
      end

      # What `eval:accept` stores for an output, as a label's values, or nil when it can't be a gold.
      def values_for(output, kind)
        case kind
        when 'fields' then output.is_a?(Hash) ? output : { 'value' => output }
        when 'band' then { 'score' => output.is_a?(Hash) ? output['score'] : output }
        when 'list' then { 'list' => output } if output.is_a?(Array)
        when 'winner' then { 'winner' => side(output) }
        when nil then values_by_type(output)
        end
      end

      def values_by_type(output)
        case output
        when Hash then output
        when Numeric then { 'score' => output }
        when Array then { 'list' => output }
        else { 'value' => output }
        end
      end

      # A winner output is a side, or {"ab", "ba"} sides: one gold only when both orders agree.
      def side(output)
        return output unless output.is_a?(Hash)

        sides = output.values_at('ab', 'ba').uniq
        sides.first if sides.one?
      end
    end
  end
end
