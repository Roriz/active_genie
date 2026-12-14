# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Free checks, no model calls: evals/config.yml, the checkpoints of each eval, and in the newest
    # checkpoint (or the one EVAL= pins) its eval.rb and the integrity of its cases.jsonl and
    # labels.jsonl. A typo in a gold would not fail loudly at run time: it would silently grade wrong.
    # A frozen checkpoint (one with a baseline) whose files changed fails; a draft one prints what it
    # changed since the checkpoint before it. Cases without a gold, and labels that disagree, are
    # warnings: they never stop a run.
    class Check
      ISO_DATE = /\A\d{4}-\d{2}-\d{2}\z/
      ID = /\A[a-z0-9_]+\z/

      attr_reader :errors, :warnings, :notes

      def initialize
        @errors = []
        @warnings = []
        @notes = []
      end

      # `only`: an EVAL= value, "name" or "name/<checkpoint>" ("all" or nil: every eval).
      def run(only: nil)
        check_config
        Eval.load!
        definitions = only && only != 'all' ? [Eval.fetch(only)] : Eval.definitions.values
        @warnings << 'no evals yet: create one with `rake active_genie:eval:new EVAL=name`' if definitions.empty?
        definitions.each do |definition|
          check_checkpoints(definition)
          check_eval(definition)
        end
        self
      rescue UnknownEvalError, UnknownCheckpointError => e
        @errors << e.message.lines.first.chomp
        self
      # An eval.rb that raises anything at load time (a typo, a missing require) is reported, not a crash.
      rescue StandardError, ScriptError => e
        @errors << "#{e.class}: #{e.message}"
        self
      end

      def ok?
        errors.empty?
      end

      def report
        [*notes, *errors.map { |e| "ERROR #{e}" }, *warnings.map { |w| "WARN  #{w}" },
         ok? ? 'check passed' : "check failed: #{errors.size} error(s)"].join("\n")
      end

      private

      # Every key is optional: without `dev:` a run uses the app's own ActiveGenie config.
      def check_config
        config = Eval.config
        %w[concurrency keep_checkpoints].each do |key|
          value = config[key]
          next if value.nil? || (value.is_a?(Integer) && value.positive?)

          @errors << "evals/config.yml: #{key} must be a positive integer, not #{value.inspect}"
        end
      end

      # Every checkpoint of the eval: named <timestamp>_<slug>, unchanged since its baseline froze it, and
      # no more of them than keep_checkpoints. A draft checkpoint shows its diff against the one before.
      # Only files are read: an older checkpoint's eval.rb is never loaded.
      def check_checkpoints(definition)
        name = definition.name
        dirs = Checkpoint.dirs(name)
        dirs.each do |dir|
          checkpoint = File.basename(dir)
          unless checkpoint.match?(Checkpoint::PATTERN)
            @errors << "evals/#{name}/#{checkpoint}: a checkpoint folder is named <YYYYMMDDHHMMSS>_<slug>, " \
                       'like 20260101120000_initial'
          end
          changed = Checkpoint.changed(dir)
          @errors << FrozenCheckpointChangedError.new("#{name}/#{checkpoint}", changed).message if changed.any?
        end
        keep = Checkpoint.keep
        if dirs.size > keep
          oldest = dirs.first(dirs.size - keep).map { |d| d.delete_prefix("#{Eval.app_root}/") }
          @warnings << "#{name} has #{dirs.size} checkpoints, more than keep_checkpoints (#{keep}) in " \
                       "evals/config.yml: delete the oldest by hand (#{oldest.join(', ')})"
        end
        return if Checkpoint.frozen?(definition.dir)

        @notes.concat(Checkpoint.diff(definition.dir))
      end

      # Rubric golds and `judge: true` fields need the judge; without one a paid run grades nothing.
      def check_judge(definition, rows)
        judge = Eval.config['judge']
        missing = %w[provider model].reject { |key| judge.is_a?(Hash) && judge[key] }
        return if missing.empty?

        needs = rows.select { |row| Judge.asks?(definition, row['gold']) }.map { |row| row['id'] }
        return if needs.empty?

        @errors << JudgeConfigMissingError.new("judge: { #{missing.join(', ')} }",
                                               "#{definition.name}/#{needs.first} (a rubric gold or a " \
                                               "`judge: true` field#{", and #{needs.size - 1} more" if needs.size > 1})")
                                          .message
      end

      def check_eval(definition)
        name = definition.name
        @errors << "#{name}: eval.rb has no `call` block or variants" unless definition.runnable?
        if definition.subject && definition.variants.any?
          @warnings << "#{name}: eval.rb has both a `call` block and variants; only the variants run"
        end
        grader = definition.grader
        unless grader.nil? || definition.custom_grader? || Definition::GRADERS.include?(grader)
          @errors << UnknownGraderError.new(name, grader).message.lines.first.chomp
        end
        definition.watch.each do |glob|
          @warnings << "#{name}: watch #{glob.inspect} matches no file" if Dir.glob(File.join(Eval.app_root, glob)).empty?
        end
        check_rows(definition)
      end

      def check_rows(definition)
        name = definition.name
        stored = Store.stored_rows(definition)
        @warnings << "#{name}: no cases yet in evals/#{definition.ref}/cases.jsonl" if stored.empty?
        ids = stored.map { |r| r['id'] }
        ids.tally.each { |id, n| @errors << "#{name}/#{id}: id appears #{n} times in cases.jsonl" if n > 1 }
        stored.each { |row| check_row(row, "#{name}/#{row['id']}") }
        result = check_labels(definition, ids)
        return unless result

        graded = result.rows.select { |row| row['gold'].is_a?(Hash) }
        check_shapes(definition, graded)
        graded.each { |row| check_gold(definition, row, "#{name}/#{row['id']}") }
        check_judge(definition, graded)
        label_warnings(definition, result)
      end

      # What a row says as written. Only `id` and `input` are required.
      def check_row(row, where)
        @errors << "#{where}: id must be snake_case" unless row['id'].to_s.match?(ID)
        @errors << "#{where}: pool must be dev or test (or absent)" unless [nil, 'dev', 'test'].include?(row['pool'])
        unless row['status'].nil? || Store::STORED.include?(row['status'])
          @errors << "#{where}: status must be #{Store::STORED.join(' or ')} (or absent); " \
                     "#{(Store::COMPUTED - Store::STORED).join(', ')} are computed from labels.jsonl"
        end
        if row.key?('on_disagreement') && row['on_disagreement'] != 'drop'
          @errors << "#{where}: on_disagreement takes only \"drop\""
        end
        @errors << "#{where}: needs an input" unless row.key?('input')
        @errors << "#{where}: gold must be an object" unless row['gold'].nil? || row['gold'].is_a?(Hash)
      end

      # Every gold of an eval (written, or made from pass a) has one shape, the one that picks the
      # grader, and it is the grader eval.rb names, when it names one.
      def check_shapes(definition, rows)
        return if definition.custom_grader?

        by_shape = rows.group_by { |row| Graders.shape(row['gold']) }.transform_values { |rs| rs.map { |r| r['id'] } }
        unknown = by_shape.delete(nil)
        if unknown
          where = "#{definition.name}/#{unknown.first(5).join(', ')}#{', ...' if unknown.size > 5}"
          gold = rows.find { |row| row['id'] == unknown.first }['gold']
          @errors << UnknownGoldShapeError.new(where, gold).message
        end
        named = definition.grader
        return unless by_shape.size > 1 || (named && by_shape.any? && by_shape.keys != [named])

        shapes = named ? { "grader :#{named} in eval.rb" => [] }.merge(by_shape) : by_shape
        @errors << MixedGoldShapesError.new(definition.name, shapes.transform_keys(&:to_s)).message
      end

      def check_gold(definition, row, where)
        twin = twin_problem(definition, row)
        @errors << "#{where}: #{twin}" if twin
        return if definition.custom_grader?

        gold = row['gold']
        problem = case Graders.shape(gold)
                  when 'fields' then fields_problem(gold)
                  when 'band' then band_problem(gold)
                  when 'list' then list_problem(gold)
                  when 'rubric' then rubric_problem(gold)
                  when 'winner' then winner_problem(gold)
                  end
        @errors << "#{where}: #{problem}" if problem
      end

      # A twin is a Hash merged over the input that changes it; `max_gap` (a number) only means
      # something for a twin scored by band or rubric.
      def twin_problem(definition, row)
        twin = row['twin']
        gap = row['gold'].key?('max_gap')
        if twin.nil?
          return gap ? 'max_gap needs a twin: the same input with one change that should not matter' : nil
        end
        return 'twin must be an object merged over the input, e.g. {"text": "..."}' unless twin.is_a?(Hash) && twin.any?
        # Merged at run time: on any other input the twin call would fail after the first one was paid.
        return 'a twin needs an object input to merge over' unless row['input'].is_a?(Hash)
        return 'twin must change the input' if row['input'].merge(twin) == row['input']
        return unless gap

        unless %w[band rubric].include?(Graders.kind(definition, row['gold']))
          return 'max_gap only applies to band and rubric golds'
        end

        'max_gap must be a number >= 0' unless row['gold']['max_gap'].is_a?(Numeric) && row['gold']['max_gap'] >= 0
      end

      def winner_problem(gold)
        "winner must be one of #{Graders::Winner::SIDES.join(', ')}" unless Graders::Winner::SIDES.include?(gold['winner'])
      end

      # Then computes the statuses, as every run does: a label the grader can't read fails here, free.
      def check_labels(definition, ids)
        where = "#{definition.name}/labels.jsonl"
        Store.labels(definition).each do |label|
          @errors << "#{where}: #{label['id']} is not a row of cases.jsonl" unless ids.include?(label['id'])
          @errors << "#{where}/#{label['id']}: pass must be a or b" unless %w[a b].include?(label['pass'])
          next if label['error'] || label['values'].is_a?(Hash)

          @errors << "#{where}/#{label['id']}: values must be an object, like {\"intent\": \"refund\"}"
        end
        Labeling.statuses(definition)
      rescue Error => e
        @errors << "#{where}: #{e.message.lines.first.chomp}"
        nil
      end

      # Never errors: a case without a gold runs (it doesn't count), and a disagreement runs on the
      # first label.
      def label_warnings(definition, result)
        name = definition.name
        ids = ->(status) { result.rows.select { |r| r['status'] == status }.map { |r| r['id'] } }
        if (no_gold = ids.call('no_gold')).any?
          @warnings << "#{name}: #{no_gold.size} case(s) have no gold yet (#{brief(no_gold)}). They run but don't " \
                       'count, and eval:save waits for them. Label them with two agents (evals/LABELING.md), or ' \
                       "accept outputs: rake active_genie:eval:accept EVAL=#{name}"
        end
        if (one = ids.call('one_label')).any?
          @warnings << "#{name}: #{one.size} case(s) have only pass a (#{brief(one)}): a second agent labels them " \
                       "as pass b (evals/LABELING.md, rake active_genie:eval:blind EVAL=#{name})"
        end
        disagreed = ids.call('disagreed')
        return if disagreed.empty?

        @warnings << "#{name}: the labels disagree on #{disagreed.size} case(s). They run on the first label " \
                     '(the written gold, else pass a). Settling them is optional: fix the gold in cases.jsonl if ' \
                     'needed and set "status": "decided" (or "excluded")'
        result.disagreements.select { |open| disagreed.include?(open['id']) }.each do |open|
          values = open['values'].map { |pass, value| "#{pass} #{JSON.generate(value)}" }.join(' | ')
          @warnings << "#{name}/#{open['id']}: #{open['field']}: gold #{JSON.generate(open['gold'])} | #{values}"
        end
      end

      def brief(ids)
        ids.first(5).join(', ') + (ids.size > 5 ? ", and #{ids.size - 5} more" : '')
      end

      def fields_problem(gold)
        fields = gold['fields']
        return 'a fields gold needs a non-empty "fields" hash' unless fields.is_a?(Hash) && fields.any?

        unknown = fields.reject { |_n, spec| spec.is_a?(Hash) && (spec['present'] == false || Matchers::CHECKS.include?(spec['check'])) }
        return "unknown or missing check for #{unknown.keys.join(', ')} (checks: #{Matchers::CHECKS.join(', ')})" if unknown.any?

        odd = fields.reject { |_n, spec| [true, false, 'optional'].include?(spec['present']) }
        return "present must be true, false or \"optional\" for #{odd.keys.join(', ')}" if odd.any?

        malformed = fields.reject { |_n, spec| spec['present'] == false || value_problem(spec).nil? }
        if malformed.any?
          return malformed.map { |name, spec| "#{name}: #{spec['check']} #{value_problem(spec)}" }.join('; ')
        end

        dates = fields.select { |_n, spec| spec['check'] == 'date' && !spec['value'].to_s.match?(ISO_DATE) }
        return "date checks need an ISO value (YYYY-MM-DD) for #{dates.keys.join(', ')}" if dates.any?

        unasked = fields.select { |_n, spec| spec['judge'] && spec['question'].to_s.strip.empty? }
        "judge fields need a question: #{unasked.keys.join(', ')}" if unasked.any?
      end

      # A check's `value` the matcher can't use would crash the report after a paid run, or (a `between`
      # without [lo, hi]) grade every output wrong.
      def value_problem(spec)
        value = spec['value']
        case spec['check']
        when 'regex' then regex_problem(value)
        when 'contains_any', 'contains_all' then 'needs a list of texts' unless terms?(Array(value))
        when 'gte', 'lte' then 'needs a number' unless value.is_a?(Numeric)
        when 'between' then 'needs [lo, hi] numbers with lo <= hi' unless band?(value)
        when 'near'
          delta = spec['delta']
          'needs a number and a "delta" >= 0' unless value.is_a?(Numeric) && delta.is_a?(Numeric) && delta >= 0
        end
      end

      def band?(value)
        value.is_a?(Array) && value.size == 2 && value.all?(Numeric) && value[0] <= value[1]
      end

      def regex_problem(value)
        return 'needs a pattern text' unless value.is_a?(String)

        Regexp.new(value)
        nil
      rescue RegexpError => e
        "is not a valid pattern (#{e.message})"
      end

      def band_problem(gold)
        lo, hi = gold['band']
        'band must be [lo, hi] with lo <= hi' unless [lo, hi].all?(Numeric) && lo <= hi
      end

      def rubric_problem(gold)
        return 'a rubric gold needs a "rubric" text' unless gold['rubric'].is_a?(String) && !gold['rubric'].strip.empty?

        lo, hi = gold['band']
        return if [lo, hi].all?(Numeric) && lo <= hi && lo >= 0 && hi <= 100

        'a rubric gold needs a band [lo, hi] within 0..100'
      end

      def list_problem(gold)
        checks = gold['checks']
        return 'a list gold needs a non-empty "checks" array' unless checks.is_a?(Array) && checks.any?
        return 'each list check must be an object with a type' unless checks.all? { |c| c.is_a?(Hash) && c['type'] }

        unknown = checks.map { |c| c['type'] } - Graders::List::CHECKS.keys
        return "unknown list checks #{unknown.join(', ')}" if unknown.any?

        checks.filter_map { |c| list_check_problem(c) }.first || list_size_problem(checks)
      end

      # A min_items above a max_items fails every output, so the row could never pass.
      def list_size_problem(checks)
        least = checks.filter_map { |c| c['n'] if c['type'] == 'min_items' }.max
        most = checks.filter_map { |c| c['n'] if c['type'] == 'max_items' }.min
        "min_items #{least} is more than max_items #{most}" if least && most && least > most
      end

      # A check takes exactly its settings: a misspelled key would otherwise be ignored by the grader.
      def list_check_problem(check)
        type = check['type']
        settings = Graders::List::CHECKS.fetch(type)
        odd = check.keys - ['type'] - settings
        return "#{type} takes #{settings.join(' and ')}, not #{odd.join(', ')}" if odd.any?
        return feud_problem(check) if type == 'feud_score'

        bad = settings.reject do |key|
          value = check[key]
          case key
          when 'k', 'min', 'n' then value.is_a?(Integer) && value.positive?
          when 'any_of' then terms?(value)
          when 'groups' then value.is_a?(Array) && value.any? && value.all? { |g| terms?(g) }
          end
        end
        return "#{type} needs a well-formed #{bad.join(' and ')}" if bad.any?
        return unless type == 'min_groups' && check['min'] > check['groups'].size

        "min_groups min #{check['min']} is more than its #{check['groups'].size} groups"
      end

      # The crowd's answers in clusters, each with how many people gave it; `min` is a share of the best board.
      def feud_problem(check)
        clusters = check['clusters']
        unless clusters.is_a?(Array) && clusters.any?
          return 'feud_score needs clusters: a non-empty list of {"answers": [...], "count": n}'
        end

        bad = clusters.index do |cluster|
          !(cluster.is_a?(Hash) && cluster.keys.sort == %w[answers count] && terms?(cluster['answers']) &&
            cluster['count'].is_a?(Integer) && cluster['count'].positive?)
        end
        return "feud_score cluster #{bad} needs only answers (a list of texts) and a count > 0" if bad
        return 'feud_score needs a k > 0' unless check['k'].is_a?(Integer) && check['k'].positive?

        min = check['min']
        return if min.is_a?(Numeric) && min.positive? && min <= 1

        'feud_score needs a min above 0 and at most 1 (a share of the best board)'
      end

      def terms?(value)
        value.is_a?(Array) && value.any? && value.all? { |t| t.is_a?(String) && !t.strip.empty? }
      end
    end
  end
end
