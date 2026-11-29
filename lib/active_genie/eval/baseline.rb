# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Promotes a complete run to the committed baseline of its checkpoint, provider and model. The first
    # baseline freezes the checkpoint: BASE.json records a hash of its eval.rb, cases.jsonl and
    # labels.jsonl, which `check` compares from then on (see Checkpoint).
    module Baseline
      module_function

      # Returns the rows still waiting for labels (draft or queued): the baseline leaves them out, and
      # once frozen they can only be labeled in a new checkpoint, so the caller warns about them.
      def save!(system, items, saved_by:, force: false)
        Checkpoint.verify!(system.definition)
        validate!(system, items, force:)
        FileUtils.rm_rf(system.baseline_dir)
        FileUtils.mkdir_p(system.baseline_dir)
        system.replicates.each { |r| FileUtils.cp_r(system.run_dir(r), File.join(system.baseline_dir, "r#{r}")) }
        Store.write_json(File.join(system.baseline_dir, 'BASE.json'), meta(system, items, saved_by))
        Labeling.waiting(system.definition)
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
        return if force || !system.git['dirty']

        raise DirtyWorktreeError, ref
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
