# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Promotes complete full runs to the committed baseline of its checkpoint, provider and model. The
    # first baseline freezes the checkpoint: BASE.json records a hash of its eval.rb, cases.jsonl and
    # labels.jsonl, which `check` compares from then on (see Checkpoint). A baseline is "the code in
    # this commit", on any branch, and merges with it.
    module Baseline
      # Full runs a baseline needs, so the report can tell a real change from noise.
      REPLICATES = 3

      module_function

      # What must hold before `eval:save` spends anything on the runs it is missing: the checkpoint is
      # unchanged since it froze, every case has a gold, and the watched files are committed.
      def ready!(system, items, force: false)
        definition = system.definition
        Checkpoint.verify!(definition)
        no_gold = items.reject(&:gold).map(&:id).uniq
        raise MissingGoldError.new(definition.name, no_gold) if no_gold.any?
        raise DirtyWorktreeError, definition.ref if !force && system.git['dirty']
      end

      # Returns the rows saved on labels that disagree: settling them later takes a new checkpoint.
      def save!(system, items, saved_by:, force: false)
        ready!(system, items, force:)
        validate!(system, items, force:)
        FileUtils.rm_rf(system.baseline_dir)
        FileUtils.mkdir_p(system.baseline_dir)
        system.replicates.each { |r| FileUtils.cp_r(system.run_dir(r), File.join(system.baseline_dir, "r#{r}")) }
        Store.write_json(File.join(system.baseline_dir, 'BASE.json'), meta(system, items, saved_by))
        items.map(&:case).uniq.select { |row| row['status'] == 'disagreed' }
      end

      def validate!(system, items, force:)
        ref = system.definition.ref
        raise NoRunToBaselineError, ref if system.replicates.empty?

        system.replicates.each do |r|
          results = Results.load(system.definition, system.run_root, items, replicate: r)
          bad = results.missing + results.errors
          raise IncompleteRunError.new(ref, replicate: r, count: bad.size, example: bad.first.key) if bad.any?
          next if force

          unjudged = results.rows.count { |row| row.grade.unjudged? }
          raise UnjudgedRunError.new(ref, replicate: r, count: unjudged) if unjudged.positive?
        end
      end

      def meta(system, items, saved_by)
        system.git.merge(
          'eval' => system.definition.name, 'checkpoint' => system.definition.checkpoint,
          'provider' => system.provider, 'model' => system.model, 'code_hash' => system.code_hash,
          'files' => Checkpoint.hashes(system.definition.dir), 'replicates' => system.replicates,
          'cases' => items.size, 'saved_by' => saved_by, 'saved_at' => Time.now.utc.iso8601
        )
      end
    end
  end
end
