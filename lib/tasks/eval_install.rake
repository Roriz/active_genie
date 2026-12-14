# frozen_string_literal: true

require 'erb'
require 'fileutils'

# Writes a new eval into the app, from templates/eval/, with the files every eval shares when they are
# missing. It never overwrites a file that exists: once written, they are the app's to edit.
module ActiveGenieEvalInstall
  TEMPLATES = File.join(__dir__, 'templates', 'eval')
  NAME = /\A[a-z][a-z0-9_]*\z/

  module_function

  # The engine says where evals/ is (Rails.root, else the current directory).
  def eval_lib
    require_relative '../active_genie'
    require_relative '../active_genie/eval'
    ActiveGenie::Eval
  end

  # The files every eval shares: evals/config.yml (all of it optional), the guide for people, the one
  # for labeling agents, and evals/.gitignore.
  SHARED = { 'config.yml' => 'config.yml', 'README.md' => 'README.md', 'LABELING.md' => 'LABELING.md',
             '.gitignore' => 'gitignore' }.freeze

  # A gem error, such as a bad eval name, prints its message without a backtrace, as eval.rake's do.
  def guard
    yield
  rescue ActiveGenie::Error => e
    abort e.message
  end

  # The eval's first checkpoint, evals/<name>/<timestamp>_<slug>/, with its eval.rb and a starting
  # cases.jsonl of example inputs, and the shared files that are missing. An eval that has checkpoints
  # already keeps them: its newest one is left as it is (a new checkpoint is
  # `active_genie:eval:checkpoint EVAL=name SLUG=slug`).
  def new_eval(name, slug = 'initial')
    raise eval_lib::InvalidEvalNameError, name unless name.match?(NAME)

    dir = checkpoint_dir(name, slug)
    SHARED.each { |file, template| write(file, read(template)) unless File.exist?(eval_lib.path(file)) }
    write(File.join(dir, 'eval.rb'), eval_rb(name))
    write(File.join(dir, 'cases.jsonl'), read('cases.jsonl'))
  end

  # <name>/ and the eval's newest checkpoint, else a new one named for now.
  def checkpoint_dir(name, slug)
    raise eval_lib::InvalidCheckpointSlugError.new(name, slug) unless slug.match?(NAME)

    newest = eval_lib::Checkpoint.dirs(name).last
    File.join(name, newest ? File.basename(newest) : "#{Time.now.utc.strftime('%Y%m%d%H%M%S')}_#{slug}")
  end

  def eval_rb(name)
    class_name = name.split('_').map(&:capitalize).join
    ERB.new(read('eval.rb.erb'), trim_mode: '-').result_with_hash(name:, class_name:)
  end

  def read(template)
    File.read(File.join(TEMPLATES, template))
  end

  # `relative` is under evals/.
  def write(relative, content)
    file = eval_lib.path(relative)
    shown = file.delete_prefix("#{eval_lib.app_root}/")
    return puts("  exists  #{shown}") if File.exist?(file)

    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content)
    puts "  create  #{shown}"
  end
end

namespace :active_genie do
  namespace :eval do
    desc 'Free: start a new eval, evals/<name>/<timestamp>_initial/ with eval.rb and cases.jsonl, and write ' \
         'evals/config.yml, README.md, LABELING.md and .gitignore when missing. EVAL=<name>'
    task :new, %i[name slug] do |_t, args|
      name = args[:name] || ENV.fetch('EVAL') { abort 'Usage: rake active_genie:eval:new EVAL=ticket_router' }
      ActiveGenieEvalInstall.guard do
        ActiveGenieEvalInstall.new_eval(name, args[:slug] || ENV.fetch('SLUG', 'initial'))
      end
    end
  end
end
