# frozen_string_literal: true

module ActiveGenie
  module Eval
    # What an eval runs against: an eval, a provider and model, and the exact contents of the files it
    # watches. Any change to those files gives a new hash, so outputs are never mixed across versions.
    class System
      attr_reader :definition, :provider, :model

      def self.from_env(definition, env = ENV)
        dev = Eval.config['dev'] || {} # `dev:` left with no value reads as nil
        new(definition:, provider: env.fetch('PROVIDER', dev['provider']), model: env.fetch('MODEL', dev['model']))
      end

      def initialize(definition:, provider:, model:)
        @definition = definition
        @provider = provider&.to_s
        @model = model&.to_s
      end

      def name
        [provider, model].compact.join('-').then { |n| n.empty? ? 'default' : n }
      end

      # eval.rb counts by its content, not its path: a new checkpoint with the same eval.rb has the same
      # code hash, so it can reuse the outputs of the checkpoints before it.
      def code_hash
        @code_hash ||= begin
          digest = Digest::SHA256.new
          (definition.watched_files - [definition.eval_file]).each do |file|
            digest << file << "\0" << File.binread(File.join(Eval.app_root, file)) << "\0"
          end
          digest << 'eval.rb' << "\0" << File.binread(definition.path('eval.rb')) << "\0"
          digest << ActiveGenie::VERSION
          digest.hexdigest
        end
      end

      # The run folder's name: the system and the first 8 characters of its code hash.
      def run_name
        "#{name}-#{code_hash[0, 8]}"
      end

      def run_root
        definition.path('runs', run_name)
      end

      def run_dir(replicate = 1)
        File.join(run_root, "r#{replicate}")
      end

      def replicates
        replicates_in(run_root)
      end

      def baseline_dir
        definition.path('baselines', name)
      end

      def baseline_replicates
        replicates_in(baseline_dir)
      end

      def git
        @git ||= begin
          files = definition.watched_files
          dirty = files.any? && !Eval.git('status', '--porcelain', '--', *files).empty?
          { 'sha' => Eval.git('rev-parse', 'HEAD'), 'branch' => Eval.git('rev-parse', '--abbrev-ref', 'HEAD'),
            'dirty' => dirty }
        end
      end

      def model_label
        [provider, model].compact.join('/').then { |label| label.empty? ? 'default model' : label }
      end

      def git_ref
        ref = [git['branch'], git['sha'].to_s[0, 8]].reject(&:empty?).join(' ')
        ref.empty? ? 'no commits yet' : ref
      end

      def describe
        dirty = git['dirty'] ? ', watched files have uncommitted changes' : ''
        "#{definition.ref} on #{model_label} @ #{git_ref} (code #{code_hash[0, 8]}#{dirty})"
      end

      private

      def replicates_in(dir)
        Dir.glob(File.join(dir, 'r*')).filter_map { |d| d[/r(\d+)\z/, 1]&.to_i }.sort
      end
    end
  end
end
