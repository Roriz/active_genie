# frozen_string_literal: true

require_relative '../test_helper'
require 'tmpdir'
require_relative '../../../lib/active_genie/eval'
require_relative '../tasks/eval_install_helper'
require_relative '../tasks/eval_tasks_helper'

# Checkpoints, evals/<name>/<timestamp>_<slug>/: EVAL=<name> runs the newest one and a pin picks
# another, a baseline freezes one, a new one is copied from the newest, and a new one pays only for the
# cases it changed. No model is called.
class AppEvalCheckpointTest < Minitest::Test
  Eval = ActiveGenie::Eval
  FIRST = '20260101000000_initial'
  SECOND = '20260201000000_more_cases'
  SOURCE = <<~RUBY
    ActiveGenie::Eval.define('router') do
      call { |input| AppEvalCheckpointTest.answer(input) }
      watch 'router.rb'
    end
  RUBY

  class << self
    attr_accessor :calls

    def answer(input)
      self.calls += 1
      { 'intent' => input['text'].include?('refund') ? 'refund' : 'delivery' }
    end
  end

  def setup
    @app = Dir.mktmpdir
    Eval.reset!
    Eval.app_root = @app
    EvalInstallTasks.config!
    File.write(Eval.path('config.yml'), "concurrency: 1\n") # no dev model: runs call no provider
    File.write(File.join(@app, 'router.rb'), 'v1')
    self.class.calls = 0
  end

  def teardown
    Eval.app_root = nil
    Eval.reset!
    FileUtils.rm_rf(@app)
    super
  end

  def test_an_eval_runs_its_newest_checkpoint_and_a_pin_picks_another
    write_checkpoint(FIRST, rows)
    write_checkpoint(SECOND, rows)

    assert_equal ['router'], Eval.load!.keys
    assert_equal SECOND, Eval.fetch('router').checkpoint
    assert_equal FIRST, Eval.fetch("router/#{FIRST}").checkpoint
    assert_equal FIRST, Eval.fetch('router/20260101000000').checkpoint, 'the timestamp alone pins it'
    assert_equal "router/#{SECOND}", Eval::System.new(definition: Eval.fetch('router'), provider: nil, model: nil)
                                                 .describe[%r{\Arouter/\S+}]
    error = assert_raises(Eval::UnknownCheckpointError) { Eval.fetch('router/1999') }

    assert_includes error.message, "checkpoints: #{FIRST}, #{SECOND}"
  end

  def test_a_broken_eval_rb_in_an_older_checkpoint_does_not_break_the_newest
    write_checkpoint(FIRST, rows, source: "ActiveGenie::Eval.define('router') do\n  call { |input|\n")
    write_checkpoint(SECOND, rows)
    check = Eval::Check.new.run

    assert_predicate check, :ok?, check.report
    assert_equal SECOND, Eval.fetch('router').checkpoint
    run_full

    assert_equal 3, self.class.calls, 'the newest checkpoint runs'
    assert_raises(SyntaxError) { Eval.fetch("router/#{FIRST}") } # only a pin loads the old eval.rb
  end

  def test_a_baseline_freezes_the_checkpoint_and_an_edit_fails_the_check
    write_checkpoint(FIRST, rows)
    run_full

    assert_empty Eval::Baseline.save!(system, items, saved_by: 'test', force: true), 'no row waits for labels'
    assert Eval::Checkpoint.frozen?(Eval.path('router', FIRST))
    assert_predicate Eval::Check.new.run, :ok?

    File.write(Eval.path('router', FIRST, 'cases.jsonl'), "\n", mode: 'a')
    check = Eval::Check.new.run

    refute_predicate check, :ok?
    assert_match(%r{router/#{FIRST} is frozen by its baseline, but cases.jsonl changed}, check.report)
    assert_includes check.report, 'rake active_genie:eval:checkpoint EVAL=router SLUG=what_changes'
    assert_raises(Eval::FrozenCheckpointChangedError) { Eval::Baseline.save!(system, items, saved_by: 'test', force: true) }
  end

  # The call block is the fake model here: YES=1 only answers the question, nothing is paid.
  def test_save_runs_the_missing_repeats_then_saves_and_warns_about_disagreements
    write_checkpoint(FIRST, rows + [row('split', 'refund please', 'refund')],
                     labels: [{ 'id' => 'split', 'pass' => 'a', 'values' => { 'intent' => 'billing' } }])
    run_full

    assert_equal 4, self.class.calls

    out = with_env('EVAL' => 'router', 'BY' => 'test', 'YES' => '1') { capture_io { EvalTasks.invoke('save') }.first }

    assert_equal 12, self.class.calls, 'r2 and r3 ran: a baseline is three complete full runs'
    assert_match(/A baseline needs 3 complete full runs/, out)
    assert_match(/full: 4 cases × 3 replicates, 4 cached, 8 to call/, out)
    assert_match(%r{Saved the baseline of router/#{FIRST} for default\. The checkpoint is frozen now\.}, out)
    assert_match(/WARN  1 case\(s\) were saved on the first label, where the labels disagree: split/, out)
    base = JSON.parse(File.read(Eval.path('router', FIRST, 'baselines', 'default', 'BASE.json')))

    assert_equal FIRST, base['checkpoint']
    assert_equal [1, 2, 3], base['replicates']
    assert_equal %w[cases.jsonl eval.rb labels.jsonl], base['files'].keys.sort
  end

  def test_save_asks_before_running_and_without_a_terminal_calls_nothing
    write_checkpoint(FIRST, rows)
    run_full
    out = with_env('EVAL' => 'router', 'YES' => nil) do
      ActiveGenieEvalTasks.stub(:interactive?, false) { capture_io { EvalTasks.invoke('save') }.first }
    end

    assert_match(/Nothing was called\. Re-run with YES=1 to spend it\./, out)
    assert_equal 3, self.class.calls
    refute_path_exists Eval.path('router', FIRST, 'baselines')
  end

  def test_save_refuses_while_a_case_has_no_gold_before_it_spends
    write_checkpoint(FIRST, rows + [{ 'id' => 'unlabeled', 'input' => { 'text' => 'refund' } }])
    run_full
    _, err = with_env('EVAL' => 'router', 'YES' => '1') do
      capture_io { assert_raises(SystemExit) { EvalTasks.invoke('save') } }
    end

    assert_includes err, 'Not saved: 1 case(s) of router have no gold yet: unlabeled.'
    assert_includes err, 'evals/LABELING.md'
    assert_includes err, 'rake active_genie:eval:accept EVAL=router'
    assert_equal 4, self.class.calls, 'nothing ran for the save'
    refute_path_exists Eval.path('router', FIRST, 'baselines')
  end

  def test_the_checkpoint_task_needs_a_slug_and_copies_only_the_data
    write_checkpoint(FIRST, rows, labels: [{ 'id' => 'refund_me', 'pass' => 'a', 'values' => {} }])
    File.write(Eval.path('router', FIRST, 'NOTICE.md'), '# source')
    FileUtils.mkdir_p(Eval.path('router', FIRST, 'runs', 'default-abc', 'r1'))
    FileUtils.mkdir_p(Eval.path('router', FIRST, 'baselines', 'default'))

    _, err = capture_io { assert_raises(SystemExit) { EvalTasks.invoke('checkpoint', 'router') } }

    assert_equal "#{Eval::InvalidCheckpointSlugError.new('router', nil).message}\n", err
    assert_match(/#ag-e228\n\z/, err)

    out, = capture_io { EvalTasks.invoke('checkpoint', 'router', 'more_cases') }
    Eval.reset!
    newest = Eval.fetch('router')

    assert_match(/\A\d{14}_more_cases\z/, newest.checkpoint)
    assert_operator newest.checkpoint, :>, FIRST
    assert_includes out, "create  evals/router/#{newest.checkpoint}/"
    assert_includes out, "router: #{FIRST} -> #{newest.checkpoint}: no changes yet"
    assert_equal %w[NOTICE.md cases.jsonl eval.rb labels.jsonl], Dir.children(newest.dir).sort

    with_env('EVAL' => 'router', 'SLUG' => 'from_env') { capture_io { EvalTasks.invoke('checkpoint') } }
    Eval.reset!

    assert_match(/\A\d{14}_from_env\z/, Eval.fetch('router').checkpoint, 'EVAL= and SLUG= work like the brackets')
  end

  def test_check_shows_a_draft_checkpoints_diff_against_the_one_before
    write_checkpoint(FIRST, rows)
    changed = rows.drop(1).map { |r| r['id'] == 'where_is_it' ? r.merge('gold' => gold('refund'), 'why' => 'x') : r }
    write_checkpoint(SECOND, changed + [row('new_one', 'new', 'delivery')], source: "#{SOURCE}# v2\n")

    notes = Eval::Check.new.run.notes

    assert_equal ["router: #{FIRST} -> #{SECOND}:", '  + new_one', '  - refund_me', '  ~ where_is_it: gold, why',
                  '  eval.rb changed'], notes
  end

  def test_check_warns_past_keep_checkpoints
    File.write(Eval.path('config.yml'), "concurrency: 1\nkeep_checkpoints: 2\n")
    %w[20260101000000_a 20260102000000_b 20260103000000_c].each { |checkpoint| write_checkpoint(checkpoint, rows) }
    check = Eval::Check.new.run

    assert_predicate check, :ok?
    assert_includes check.warnings.join, 'router has 3 checkpoints, more than keep_checkpoints (2) in evals/config.yml: ' \
                                         'delete the oldest by hand (evals/router/20260101000000_a)'
  end

  def test_a_new_checkpoint_reuses_the_outputs_of_unchanged_cases
    write_checkpoint(FIRST, rows)
    run_full

    assert_equal 3, self.class.calls

    second = Eval::Checkpoint.create!('router', 'more_cases')
    edited = Eval::Store.stored_rows(Eval.fetch("router/#{FIRST}"))
    edited[0]['input'] = { 'text' => 'refund me now' }
    Eval::Store.write_jsonl(File.join(second, 'cases.jsonl'), edited)
    Eval.reset!
    runner = Eval::Runner.new(system:, items:, io: StringIO.new)

    assert_equal %w[refund_me], runner.pending.map(&:id), 'only the edited case runs'
    runner.run!(judge: false)

    assert_equal 4, self.class.calls
    assert_equal 3, Dir.glob(File.join(second, 'runs', '*', 'r1', '*.json')).count { |f| !f.end_with?('manifest.json') },
                 'the reused outputs are copied in: the run holds every case'

    third = Eval::Checkpoint.create!('router', 'new_prompt')
    File.write(File.join(third, 'eval.rb'), "#{SOURCE}# the call changed\n")
    Eval.reset!

    assert_equal 3, Eval::Runner.new(system:, items:, io: StringIO.new).pending.size, 'a changed eval.rb reuses nothing'
  end

  def test_a_new_checkpoint_reuses_a_baseline_of_the_same_code
    write_checkpoint(FIRST, rows)
    run_full
    Eval::Baseline.save!(system, items, saved_by: 'test', force: true)
    FileUtils.rm_rf(Eval.path('router', FIRST, 'runs'))
    Eval::Checkpoint.create!('router', 'more_cases')
    Eval.reset!

    assert_empty Eval::Runner.new(system:, items:, io: StringIO.new).pending
  end

  private

  def gold(intent) = { 'fields' => { 'intent' => { 'present' => true, 'check' => 'eq', 'value' => intent } } }

  def row(id, text, intent) = { 'id' => id, 'pool' => 'dev', 'input' => { 'text' => text }, 'gold' => gold(intent) }

  def rows
    [row('refund_me', 'refund me', 'refund'), row('where_is_it', 'where is it', 'delivery'),
     row('refund_again', 'refund it again', 'refund')]
  end

  def write_checkpoint(checkpoint, cases, labels: nil, source: SOURCE)
    dir = Eval.path('router', checkpoint)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'eval.rb'), source)
    Eval::Store.write_jsonl(File.join(dir, 'cases.jsonl'), cases)
    Eval::Store.write_jsonl(File.join(dir, 'labels.jsonl'), labels) if labels
    Eval.reset!
  end

  def system = Eval::System.new(definition: Eval.fetch('router'), provider: nil, model: nil)

  def items = Eval::Selection.call(Eval.fetch('router'), 'full')

  def run_full = Eval::Runner.new(system:, items:, io: StringIO.new).run!(judge: false)

  def with_env(values)
    previous = values.keys.to_h { |key| [key, ENV.fetch(key, nil)] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end
end
