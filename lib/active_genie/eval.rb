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
  # engine that runs it. Start with `rake active_genie:eval:install`
  # and `rake "active_genie:eval:new[name]"`, then read the README it writes into evals/.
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
      # `load!` reads.
      def define(name, &)
        dir = @loading || raise(DefineOutsideLoadError, name)
        name = name.to_s
        folder = File.basename(File.dirname(dir))
        raise EvalNameMismatchError.new(folder:, checkpoint: File.basename(dir), name:) unless name == folder

        definition = Definition.new(name:, dir:)
        Definition::Builder.new(definition).instance_eval(&)
        (checkpoints[name] ||= []) << definition
        definition
      end

      # { name => its checkpoints, oldest first }.
      def checkpoints
        @checkpoints ||= {}
      end

      # { name => its newest checkpoint }, the one EVAL=<name> runs.
      def definitions
        checkpoints.transform_values(&:last)
      end

      # Loads every evals/<name>/<checkpoint>/eval.rb, once. A checkpoint folder starts with its
      # timestamp, so the sorted paths list each eval's checkpoints oldest first.
      def load!
        return definitions if @loaded

        Dir.glob(path('*', '*', 'eval.rb')).each do |file|
          @loading = File.dirname(file)
          load file
        ensure
          @loading = nil
        end
        @loaded = true
        definitions
      end

      # "name" is the eval's newest checkpoint. "name/<checkpoint>", or "name/<timestamp>", pins one.
      def fetch(ref)
        name, pin = ref.to_s.split('/', 2)
        load!
        all = checkpoints.fetch(name) { raise UnknownEvalError.new(name, definitions.keys) }
        pin.to_s.empty? ? all.last : pinned(name, all, pin)
      end

      def pinned(name, all, pin)
        all.find { |d| d.checkpoint == pin || d.checkpoint.start_with?("#{pin}_") } ||
          raise(UnknownCheckpointError.new(name, pin, all.map(&:checkpoint)))
      end

      # Forgets the loaded evals and config; tests point app_root at a temporary app.
      def reset!
        @config = nil
        @checkpoints = nil
        @loaded = false
        Judge.current = nil
      end

      def git(*args)
        IO.popen(['git', '-C', app_root, *args], err: File::NULL, &:read).to_s.strip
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
require_relative 'eval/check'
