# frozen_string_literal: true

require_relative '../test_helper'
require 'tmpdir'
require_relative '../../../lib/active_genie/eval'
require_relative 'eval_install_helper'

# active_genie:eval:new writes an eval's first checkpoint into a throwaway app, plus the files every
# eval shares when they are missing, and never overwrites one.
class EvalInstallTest < Minitest::Test
  Eval = ActiveGenie::Eval
  SHARED = %w[config.yml README.md LABELING.md .gitignore].freeze

  def setup
    @app = Dir.mktmpdir
    Eval.reset!
    Eval.app_root = @app
  end

  def teardown
    Eval.app_root = nil
    Eval.reset!
    FileUtils.rm_rf(@app)
    super
  end

  def test_there_is_no_install_task
    refute EvalInstallTasks::APPLICATION.lookup('active_genie:eval:install'), 'eval:new writes the shared files'
  end

  def test_new_writes_the_shared_files_and_a_first_checkpoint_and_never_overwrites
    out, = with_env('EVAL' => 'ticket_router') { capture_io { EvalInstallTasks.invoke('new') } }
    eval_rbs = Dir.glob(File.join(@app, 'evals', 'ticket_router', '*', 'eval.rb'))
    eval_rb = eval_rbs.first
    checkpoint = File.basename(File.dirname(eval_rb))

    assert_equal 1, eval_rbs.size
    assert_match(/\A\d{14}_initial\z/, checkpoint, 'a Rails-migration-style folder: <timestamp>_initial')
    SHARED.each { |file| assert_includes out, "create  evals/#{file}\n" }
    assert_equal File.read(File.join(ActiveGenieEvalInstall::TEMPLATES, 'gitignore')), File.read(Eval.path('.gitignore'))
    assert_match(%r{create  evals/ticket_router/#{checkpoint}/cases.jsonl}, out)
    assert_match(/ActiveGenie::Eval.define 'ticket_router'/, File.read(eval_rb))
    assert_match(/TicketRouter.new/, File.read(eval_rb), 'the template gets the class name')
    refute_match(/^\s*grader/, File.read(eval_rb), 'the gold picks the grader')

    File.write(eval_rb, '# mine')
    File.write(Eval.path('LABELING.md'), '# ours')
    out, = capture_io { EvalInstallTasks.invoke('new', 'ticket_router') }

    assert_equal '# mine', File.read(eval_rb)
    assert_equal '# ours', File.read(Eval.path('LABELING.md'))
    assert_equal "  exists  evals/ticket_router/#{checkpoint}/eval.rb\n  exists  evals/ticket_router/#{checkpoint}/cases.jsonl\n",
                 out, 'an eval with a checkpoint keeps it, and the shared files stay as they are'
  end

  def test_a_second_eval_writes_only_the_shared_file_that_is_missing
    capture_io { EvalInstallTasks.invoke('new', 'ticket_router') }
    File.delete(Eval.path('LABELING.md'))
    out, = capture_io { EvalInstallTasks.invoke('new', 'reply_writer') }

    assert_includes out, "create  evals/LABELING.md\n"
    refute_includes out, 'evals/config.yml'
  end

  def test_new_takes_a_slug_for_the_first_checkpoint
    capture_io { EvalInstallTasks.invoke('new', 'ticket_router', 'baseline_set') }

    assert_match(%r{/\d{14}_baseline_set/eval.rb\z}, Dir.glob(File.join(@app, 'evals', 'ticket_router', '*', 'eval.rb')).join)
  end

  def test_new_rejects_a_name_that_is_not_snake_case
    _, err = capture_io do
      assert_raises(SystemExit) { EvalInstallTasks.invoke('new', 'Ticket Router') }
    end

    assert_equal "#{Eval::InvalidEvalNameError.new('Ticket Router').message}\n", err
    assert_includes err, 'rake active_genie:eval:new EVAL=ticket_router'
    assert_match(/#ag-e206\n\z/, err)
    refute_path_exists File.join(@app, 'evals')
  end

  # Day one: the config is all comments, the cases are inputs only, and the call isn't written yet.
  def test_the_new_eval_passes_the_check_with_an_empty_config_and_input_only_cases
    capture_io { EvalInstallTasks.invoke('new', 'ticket_router') }
    check = Eval::Check.new.run

    assert_empty Eval.config, 'every setting in the template is commented out'
    assert_predicate check, :ok?, check.report
    assert_match(/ticket_router: 3 case\(s\) have no gold yet/, check.warnings.join("\n"))
    refute_match(/dev:/, check.warnings.join("\n"), 'no dev model is fine: runs use the app\'s own config')
    rows = Eval::Store.stored_rows(Eval.fetch('ticket_router'))

    assert(rows.all? { |row| row.keys.sort == %w[id input] }, 'the starting cases are id and input only')
  end

  private

  def with_env(values)
    previous = values.keys.to_h { |key| [key, ENV.fetch(key, nil)] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end
end
