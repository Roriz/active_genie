# frozen_string_literal: true

require_relative '../test_helper'
require 'tmpdir'
require_relative '../../../lib/active_genie/eval'
require_relative 'eval_install_helper'
require_relative 'eval_tasks_helper'

# The free tasks of lib/tasks/eval.rake that read or label an eval: `check` (with what `status` used
# to print), `blind` for an agent, and `accept` for a person. The call blocks are the fake model:
# nothing is paid.
class EvalTasksTest < Minitest::Test
  Eval = ActiveGenie::Eval
  CHECKPOINT = '20260101000000_initial'

  class << self
    attr_accessor :answers
  end

  def setup
    @app = Dir.mktmpdir
    Eval.reset!
    Eval.app_root = @app
    EvalInstallTasks.config!("concurrency: 1\n")
    File.write(File.join(@app, 'router.rb'), 'v1')
    self.class.answers = { 'refund me' => { 'intent' => 'refund', 'order_id' => nil },
                           'where is it' => { 'intent' => 'delivery', 'order_id' => '12' } }
  end

  def teardown
    Eval.app_root = nil
    Eval.reset!
    FileUtils.rm_rf(@app)
    super
  end

  def test_there_is_no_status_or_label_task
    %w[status label].each { |task| refute EvalTasks::APPLICATION.lookup("active_genie:eval:#{task}") }
  end

  def test_save_skips_already_cached_replicate_without_printing_nothing_to_run
    write_router([{ 'id' => 'refund_me', 'pool' => 'dev', 'input' => { 'text' => 'refund me' }, 'gold' => intent('refund') }])
    run_router

    out, = with_env('EVAL' => 'router', 'YES' => '1', 'FORCE' => '1') { capture_io { EvalTasks.invoke('save') } }

    assert_includes out, 'Saved the baseline of router'
    refute_includes out, 'Nothing to run: every selected case is cached.'
  end

  def test_check_prints_each_eval_then_the_checks
    write_router([{ 'id' => 'refund_me', 'pool' => 'dev', 'input' => { 'text' => 'refund me' } },
                  { 'id' => 'where_is_it', 'pool' => 'test', 'input' => { 'text' => 'where is it' }, 'gold' => intent('delivery') }])
    out, = capture_io { EvalTasks.invoke('check') }

    assert_match(/\Arouter\s+#{CHECKPOINT} \(draft\): 2 cases \(1 dev, 1 test\), 1 without gold; no baseline for default\n/, out)
    assert_match(/WARN  router: 1 case\(s\) have no gold yet \(refund_me\)/, out)
    assert_match(/check passed\n\z/, out)

    out, = with_env('EVAL' => 'router') { capture_io { EvalTasks.invoke('check') } }

    assert_match(%r{\Arouter/#{CHECKPOINT} \(draft\) · default model}, out, 'with EVAL=, the size and diversity')
    assert_match(/^  with gold\s+0\s+1\s+1$/, out)
    assert_match(/^  no gold yet\s+1\s+0\s+1$/, out)
  end

  def test_blind_prints_the_inputs_and_the_answer_shape_for_an_agent
    write_router([{ 'id' => 'refund_me', 'input' => { 'text' => 'refund me' } },
                  { 'id' => 'where_is_it', 'input' => { 'text' => 'where is it' }, 'gold' => intent('delivery') }])
    out, = with_env('EVAL' => 'router') { capture_io { EvalTasks.invoke('blind') } }

    assert_includes out, "router/#{CHECKPOINT}: 1 case(s) to label. Follow evals/LABELING.md. For each case, append one " \
                         "line to evals/router/#{CHECKPOINT}/labels.jsonl:"
    assert_includes out, '{"id": "<id>", "pass": "<pass>", "labeler": "<your name>", "values": <your answer>}'
    assert_includes out, "case refund_me, pass a\n  input:  {\"text\":\"refund me\"}\n  values: {\"intent\": ...}"
    refute_includes out, 'where_is_it', 'a case with its labels is not listed'
    refute_includes out, 'delivery', 'no gold is shown'
  end

  def test_accept_stores_the_outputs_you_accept_as_gold
    write_router(%w[refund_me where_is_it].map { |id| { 'id' => id, 'input' => { 'text' => id.tr('_', ' ') } } })
    run_router
    write_router(Eval::Store.stored_rows(router) + [{ 'id' => 'not_run', 'input' => { 'text' => 'new' } }])
    out = accept("a\nq\n")

    assert_match(/1 case\(s\) without a gold have no output for this code yet/, out)
    assert_includes out, "[1/2] refund_me\n  input:     {\"text\":\"refund me\"}\n  output:    " \
                         '{"intent":"refund","order_id":null}'
    assert_includes out, 'Accepted 1: their gold is in labels.jsonl now (labeler "you").'
    assert_equal [{ 'id' => 'refund_me', 'pass' => 'a', 'labeler' => 'you', 'values' => { 'intent' => 'refund', 'order_id' => nil } }],
                 Eval::Store.labels(router)
    row = Eval::Store.rows(router).find { |r| r['id'] == 'refund_me' }

    assert_equal 'decided', row['status'], 'a person settled it: no second pass is asked for'
    assert_equal({ 'fields' => { 'intent' => { 'present' => true, 'check' => 'eq', 'value' => 'refund' },
                                 'order_id' => { 'present' => false } } }, row['gold'])
    assert_equal(%w[where_is_it not_run], Eval::Labeling.blind(router).map { |r| r['id'] })
  end

  def test_accept_without_a_terminal_explains_and_writes_nothing
    write_router([{ 'id' => 'refund_me', 'input' => { 'text' => 'refund me' } }])
    run_router
    _, err = with_env('EVAL' => 'router') do
      ActiveGenieEvalTasks.stub(:interactive?, false) do
        capture_io { assert_raises(SystemExit) { ActiveGenieEvalTasks.accept } }
      end
    end

    assert_includes err, 'active_genie:eval:accept asks about each case, so it needs a terminal'
    assert_includes err, 'evals/LABELING.md'
    assert_empty Eval::Store.labels(router)
  end

  # A twin row gives its own input's output, and a variant is read on its own: the first unless named.
  def test_accept_reads_one_variant_and_a_twin_rows_own_output
    write_eval('scorer', <<~RUBY, [{ 'id' => 'wordy', 'input' => { 'text' => 'plain' }, 'twin' => { 'text' => 'plain!!' } }])
      ActiveGenie::Eval.define('scorer') do
        variant(:long) { |input| input['text'].size * 10 }
        variant(:flat) { |_input| 0 }
        watch 'router.rb'
      end
    RUBY
    definition = Eval.fetch('scorer')
    Eval::Runner.new(system: system(definition), items: Eval::Selection.call(definition, 'full'), io: StringIO.new)
                .run!(judge: false)

    flat = with_env('VARIANT' => 'flat') { accept("q\n", eval: 'scorer') }
    long = accept("a\n", eval: 'scorer')

    assert_includes flat, '[1/1] wordy (variant flat)'
    assert_includes flat, 'gold:      {"band":[0,10]}'
    assert_includes long, '[1/1] wordy (variant long)'
    assert_includes long, 'gold:      {"band":[40,60]}', 'the score of "plain" (50), not of its twin (70)'
    assert_includes accept('', eval: 'scorer'), 'every case has a gold. Nothing to accept.'
    _, err = with_env('VARIANT' => 'nope') { capture_io { assert_raises(SystemExit) { accept('', eval: 'scorer') } } }

    assert_includes err, 'VARIANT=nope is not a variant of scorer (variants: long, flat)'
  end

  private

  def router = Eval.fetch('router')

  def system(definition) = Eval::System.new(definition:, provider: nil, model: nil)

  def intent(value) = { 'fields' => { 'intent' => { 'present' => true, 'check' => 'eq', 'value' => value } } }

  def write_router(rows)
    write_eval('router', <<~RUBY, rows)
      ActiveGenie::Eval.define('router') do
        call { |input| EvalTasksTest.answers.fetch(input['text']) }
        watch 'router.rb'
      end
    RUBY
  end

  def write_eval(name, source, rows)
    dir = Eval.path(name, CHECKPOINT)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'eval.rb'), source)
    Eval::Store.write_jsonl(File.join(dir, 'cases.jsonl'), rows)
    Eval.reset!
    Eval.app_root = @app
  end

  def run_router
    Eval::Runner.new(system: system(router), items: Eval::Selection.call(router, 'full'), io: StringIO.new).run!(judge: false)
  end

  def accept(answers, eval: 'router')
    output = StringIO.new
    with_env('EVAL' => eval) do
      ActiveGenieEvalTasks.stub(:interactive?, true) do
        ActiveGenieEvalTasks.accept(input: StringIO.new(answers), output:)
      end
    end
    output.string
  end

  def with_env(values)
    previous = values.keys.to_h { |key| [key, ENV.fetch(key, nil)] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end
end
