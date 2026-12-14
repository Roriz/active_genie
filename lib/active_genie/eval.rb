# frozen_string_literal: true

require 'json'
require 'yaml'
require 'digest'
require 'fileutils'
require 'time'

Dir[File.join(__dir__, 'errors/eval/*.rb')].each { |file| require file }

module ActiveGenie
  # Evals for your own LLM features: run your real code (prompt building, the LLM call, parsing) on
  # cases you keep in `evals/<name>/`, grade every answer against its gold, and compare each change
  # with a frozen baseline, with statistics that tell a real change from model noise.
  #
  # Your app owns the data (`evals/config.yml`, and for each eval its checkpoints,
  # `evals/<name>/<timestamp>_<slug>/` with eval.rb, cases, labels and baselines); this module is the
  # engine that runs it. Start with `rake active_genie:eval:new EVAL=name`, then read the README it
  # writes into evals/.
  module Eval
    class << self
      attr_writer :app_root

      # The app's root folder: Rails.root in a Rails app, else the current directory.
      def app_root
        @app_root ||= if defined?(::Rails) && ::Rails.respond_to?(:root) && ::Rails.root
                        ::Rails.root.to_s
                      else
                        Dir.pwd
                      end
      end

      def root
        File.join(app_root, 'evals')
      end

      def path(*parts)
        File.join(root, *parts)
      end

      def config
        @config ||= begin
          file = path('config.yml')
          raise ConfigMissingError, file unless File.exist?(file)

          YAML.safe_load_file(file) || {}
        rescue Psych::Exception => e
          raise ConfigSyntaxError.new(file, e.message)
        end
      end

      # Registers one checkpoint of an eval. Called from evals/<name>/<checkpoint>/eval.rb, which
      # `load!` (or `fetch`, for a pinned checkpoint) reads.
      def define(name, &)
        dir = @loading || raise(DefineOutsideLoadError, name)
        name = name.to_s
        folder = File.basename(File.dirname(dir))
        raise EvalNameMismatchError.new(folder:, checkpoint: File.basename(dir), name:) unless name == folder

        definition = Definition.new(name:, dir:)
        Definition::Builder.new(definition).instance_eval(&)
        loaded_checkpoints[dir] = definition
      end

      # { name => its newest checkpoint }, the one EVAL=<name> runs.
      def definitions
        @definitions ||= {}
      end

      # Loads the eval.rb of each eval's newest checkpoint, once. An older checkpoint's eval.rb is loaded
      # only when EVAL= pins it, so a broken old one can't break the eval: what covers every checkpoint
      # (frozen files, folder names, keep_checkpoints, reused outputs) reads and hashes files only.
      def load!
        return definitions if @loaded

        # A checkpoint folder starts with its timestamp, so the sorted paths end with the newest.
        Dir.glob(path('*', '*', 'eval.rb')).group_by { |file| File.dirname(file, 2) }.each_value do |files|
          definition = load_checkpoint(File.dirname(files.last))
          definitions[definition.name] = definition if definition
        end
        @loaded = true
        definitions
      end

      # "name" is the eval's newest checkpoint. "name/<checkpoint>", or "name/<timestamp>", pins one.
      def fetch(ref)
        name, pin = ref.to_s.split('/', 2)
        newest = load!.fetch(name) { raise UnknownEvalError.new(name, definitions.keys) }
        return newest if pin.to_s.empty?

        dir = pinned_dir(name, pin)
        loaded_checkpoints[dir] || load_checkpoint(dir)
      end

      def pinned_dir(name, pin)
        names = Checkpoint.dirs(name).map { |dir| File.basename(dir) }
        checkpoint = names.find { |n| n == pin || n.start_with?("#{pin}_") } ||
                     raise(UnknownCheckpointError.new(name, pin, names))
        path(name, checkpoint)
      end

      # Forgets the loaded evals and config; tests point app_root at a temporary app.
      def reset!
        @config = nil
        @definitions = nil
        @loaded_checkpoints = nil
        @loaded = false
        Judge.current = nil
      end

      # The checkpoints whose eval.rb is loaded: { dir => definition }.
      def loaded_checkpoints
        @loaded_checkpoints ||= {}
      end

      def load_checkpoint(dir)
        @loading = dir
        load File.join(dir, 'eval.rb')
        loaded_checkpoints[dir]
      ensure
        @loading = nil
      end

      def git(*args)
        out = IO.popen(['git', '-C', app_root, *args], err: File::NULL, &:read).to_s.strip
        Process.last_status&.success? ? out : ''
      rescue SystemCallError
        ''
      end
    end
  end
end

require_relative 'eval/definition'
require_relative 'eval/checkpoint'
require_relative 'eval/store'
require_relative 'eval/matchers'
require_relative 'eval/stats'
require_relative 'eval/judge'
require_relative 'eval/graders'
require_relative 'eval/system'
require_relative 'eval/selection'
require_relative 'eval/progress'
require_relative 'eval/runner'
require_relative 'eval/results'
require_relative 'eval/report'
require_relative 'eval/matrices'
require_relative 'eval/scoreboard'
require_relative 'eval/overview'
require_relative 'eval/baseline'
require_relative 'eval/labeling'
require_relative 'eval/accept'
require_relative 'eval/check'
