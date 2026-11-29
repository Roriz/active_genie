# frozen_string_literal: true

require_relative '../test_helper'
require 'tmpdir'
require_relative '../../../lib/active_genie/eval'
require_relative '../tasks/eval_install_helper'

# Where a case's gold comes from (its row, else pass a of labels.jsonl), how the other labels are
# graded against it, the pool a row without one gets, and the gold shapes `check` accepts. No model is
# called.
class AppEvalLabelingTest < Minitest::Test
  Eval = ActiveGenie::Eval
  Labeling = Eval::Labeling
  CHECKPOINT = '20260101000000_initial'

  def setup
    @app = Dir.mktmpdir
    Eval.reset!
    Eval.app_root = @app
    EvalInstallTasks.config!("concurrency: 1\n")
  end

  def teardown
    Eval.app_root = nil
    Eval.reset!
    FileUtils.rm_rf(@app)
    super
  end

  def test_the_gold_is_pass_a_and_pass_b_is_graded_against_it
    write_eval(%w[agreed split half none person settled].map { |id| { 'id' => id, 'input' => { 'text' => id } } }
               .tap { |rows| rows.last['status'] = 'decided' } +
               [{ 'id' => 'written', 'input' => {}, 'gold' => intent('delivery') }])
    write_labels(label('agreed', 'a', 'refund'), label('agreed', 'b', 'Refund'),
                 label('split', 'a', 'refund'), label('split', 'b', 'billing'),
                 label('half', 'a', 'refund'), label('person', 'a', 'refund', labeler: 'you'),
                 label('written', 'a', 'refund'))
    cases = File.read(Eval.path('router', CHECKPOINT, 'cases.jsonl'))
    rows = Eval::Store.rows(router).to_h { |row| [row['id'], row] }

    assert_equal({ 'agreed' => 'agreed', 'split' => 'disagreed', 'half' => 'one_label', 'none' => 'no_gold',
                   'person' => 'decided', 'settled' => 'decided', 'written' => 'disagreed' },
                 rows.transform_values { |row| row['status'] })
    assert_equal intent('refund'), rows['split']['gold'], 'a disagreement keeps the first label as the gold'
    assert_equal intent('delivery'), rows['written']['gold'], 'a gold written in the row wins over pass a'
    assert_nil rows['none']['gold']
    assert_equal rows.keys.sort, Eval::Store.cases(router).map { |r| r['id'] }.sort, 'every one of them runs'
    assert_equal cases, File.read(Eval.path('router', CHECKPOINT, 'cases.jsonl')), 'cases.jsonl is never rewritten'
  end

  def test_on_disagreement_drop_still_drops_a_row_whose_gold_is_a_label
    write_eval([{ 'id' => 'noisy', 'input' => {}, 'on_disagreement' => 'drop' }])
    write_labels(label('noisy', 'a', 'refund'), label('noisy', 'b', 'billing'))

    assert_equal(['dropped'], Eval::Store.rows(router).map { |r| r['status'] })
    assert_empty Eval::Store.cases(router)
  end

  # A noisy source (hh-rlhf's crowdworker picks): the written gold counts only once both passes agree.
  def test_a_written_gold_marked_drop_counts_only_once_both_passes_agree
    noisy = ->(id) { { 'id' => id, 'input' => {}, 'gold' => intent('refund'), 'on_disagreement' => 'drop' } }
    write_eval(%w[unlabeled half agreed split].map(&noisy))
    write_labels(label('half', 'a', 'refund'), label('agreed', 'a', 'refund'), label('agreed', 'b', 'refund'),
                 label('split', 'a', 'billing'))
    rows = Eval::Store.rows(router).to_h { |row| [row['id'], row] }

    assert_equal({ 'unlabeled' => 'no_gold', 'half' => 'no_gold', 'agreed' => 'agreed', 'split' => 'dropped' },
                 rows.transform_values { |row| row['status'] })
    assert_nil rows['half']['gold'], 'it does not count yet'
    assert_equal([%w[unlabeled a], %w[half b]], Labeling.blind(router).map { |row| row.values_at('id', 'pass') })
  end

  def test_blind_lists_only_the_cases_missing_a_pass_without_their_labels
    write_eval([{ 'id' => 'none', 'input' => { 'text' => 'refund me' } }, { 'id' => 'half', 'input' => { 'text' => 'x' } },
                { 'id' => 'done', 'input' => {} }, { 'id' => 'written', 'input' => {}, 'gold' => intent('refund') }])
    write_labels(label('half', 'a', 'billing'), label('done', 'a', 'refund'), label('done', 'b', 'refund'))
    blind = Labeling.blind(router)

    assert_equal([%w[none a], %w[half b]], blind.map { |row| row.values_at('id', 'pass') })
    assert_equal({ 'text' => 'refund me' }, blind.first['input'])
    assert_equal '{"intent": ...} (null when a field has no answer)', blind.first['values'],
                 'the field names come from the golds written in cases.jsonl'
    refute_includes JSON.generate(blind), 'billing', 'pass b never sees pass a'
  end

  def test_gold_for_turns_label_values_into_a_full_form_gold
    assert_equal({ 'fields' => { 'intent' => { 'present' => true, 'check' => 'eq', 'value' => 'refund' },
                                 'order_id' => { 'present' => false }, 'tags' => { 'present' => false } } },
                 Labeling.gold_for({ 'intent' => 'refund', 'order_id' => nil, 'tags' => [] }))
    assert_equal({ 'band' => [60, 80] }, Labeling.gold_for({ 'score' => 70 }))
    assert_equal({ 'band' => [0, 15] }, Labeling.gold_for({ 'score' => 5 }), 'kept within 0..100')
    assert_equal({ 'band' => [140, 160] }, Labeling.gold_for({ 'score' => 150 }), 'a score past 100 is not clamped')
    assert_equal({ 'band' => [50, 80] }, Labeling.gold_for({ 'score' => { 'text' => 60, 'twin' => 70 } }))
    assert_equal({ 'checks' => [{ 'type' => 'any_item', 'any_of' => ['apple'] }, { 'type' => 'any_item', 'any_of' => ['pear'] }] },
                 Labeling.gold_for({ 'list' => ['apple', ' ', 'pear', 'apple'] }))
    assert_equal({ 'winner' => 'b' }, Labeling.gold_for({ 'winner' => 'b' }))
    assert_equal({ 'fields' => { 'score' => { 'present' => true, 'check' => 'eq', 'value' => 7 } } },
                 Labeling.gold_for({ 'score' => 7 }, 'fields'), 'a named grader wins over the keys')
    [[{ 'list' => [] }, nil], [{ 'winner' => 'c' }, nil], [{}, nil], [{ 'score' => 70 }, 'rubric']].each do |values, kind|
      assert_nil Labeling.gold_for(values, kind), "#{values.inspect} can't be a gold"
    end
  end

  def test_values_for_turns_an_output_into_label_values
    assert_equal({ 'intent' => 'refund' }, Labeling.values_for({ 'intent' => 'refund' }, nil))
    assert_equal({ 'value' => 'refund' }, Labeling.values_for('refund', nil))
    assert_equal({ 'score' => 72 }, Labeling.values_for(72, nil))
    assert_equal({ 'list' => %w[a b] }, Labeling.values_for(%w[a b], nil))
    assert_equal({ 'score' => 72 }, Labeling.values_for({ 'score' => 72, 'why' => 'x' }, 'band'))
    assert_equal({ 'winner' => 'a' }, Labeling.values_for({ 'ab' => 'a', 'ba' => 'a' }, 'winner'))
    assert_nil Labeling.gold_for(Labeling.values_for({ 'ab' => 'a', 'ba' => 'b' }, 'winner'), 'winner'),
               'the two orders disagree: no gold'
  end

  def test_a_row_without_a_pool_gets_a_stable_one
    ids = (1..1000).map { |n| "case_#{n}" }
    test_share = ids.count { |id| Eval::Store.pool(id) == 'test' } / 1000.0

    assert_in_delta 0.3, test_share, 0.05
    write_eval(ids.first(20).map { |id| { 'id' => id, 'input' => {} } } + [{ 'id' => 'mine', 'pool' => 'test', 'input' => {} }])
    before = Eval::Store.rows(router).to_h { |row| [row['id'], row['pool']] }
    write_eval(Eval::Store.stored_rows(router) + [{ 'id' => 'new_one', 'input' => {} }])
    after = Eval::Store.rows(router).to_h { |row| [row['id'], row['pool']] }

    assert_equal before, after.except('new_one'), 'adding a row never moves another'
    assert_equal 'test', after['mine'], 'a written pool wins'
    assert_equal(ids.first(20).map { |id| Eval::Store.pool(id) }, ids.first(20).map { |id| after[id] })
  end

  def test_check_wants_one_known_gold_shape_per_eval
    write_eval([{ 'id' => 'typo', 'input' => {}, 'gold' => { 'expected' => 'refund' } },
                { 'id' => 'fields', 'input' => {}, 'gold' => intent('refund') },
                { 'id' => 'score', 'input' => {}, 'gold' => { 'band' => [0, 10] } }])
    errors = Eval::Check.new.run.errors.join("\n")

    assert_includes errors, 'router/typo: the gold {"expected":"refund"} has no key that says how to grade it.'
    assert_includes errors, 'router: its golds are graded different ways (fields: fields; band: score).'
    assert_includes errors, '#ag-e231'
  end

  def test_a_label_gold_counts_as_a_shape_and_a_named_grader_must_match
    write_eval([{ 'id' => 'fields', 'input' => {}, 'gold' => intent('refund') }, { 'id' => 'scored', 'input' => {} }],
               grader: 'fields')

    assert_predicate Eval::Check.new.run, :ok?, 'a named grader maps every label to its shape'

    write_eval([{ 'id' => 'scored', 'input' => {} }, { 'id' => 'listed', 'input' => {} }])
    write_labels({ 'id' => 'scored', 'pass' => 'a', 'values' => { 'score' => 50 } },
                 { 'id' => 'listed', 'pass' => 'a', 'values' => { 'list' => ['x'] } })

    assert_match(/its golds are graded different ways \(band: scored; list: listed\)/, Eval::Check.new.run.errors.join)

    write_eval([{ 'id' => 'fields', 'input' => {}, 'gold' => intent('refund') }], grader: 'band')

    assert_match(/graded different ways \(grader :band in eval.rb; fields: fields\)/, Eval::Check.new.run.errors.join)
  end

  def test_check_warns_about_cases_without_gold_one_label_and_disagreements_but_passes
    write_eval([{ 'id' => 'none', 'input' => {} }, { 'id' => 'half', 'input' => {} }, { 'id' => 'split', 'input' => {} }])
    write_labels(label('half', 'a', 'refund'), label('split', 'a', 'refund'), label('split', 'b', 'billing'))
    check = Eval::Check.new.run
    warnings = check.warnings.join("\n")

    assert_predicate check, :ok?
    assert_match(/router: 1 case\(s\) have no gold yet \(none\)\. They run but don't count/, warnings)
    assert_match(/router: 1 case\(s\) have only pass a \(half\)/, warnings)
    assert_match(/router: the labels disagree on 1 case\(s\)\. They run on the first label/, warnings)
    assert_includes warnings, 'router/split: intent: gold {"present":true,"check":"eq","value":"refund"} | b "billing"'
  end

  def test_the_judge_is_needed_only_by_a_gold_that_asks_for_it
    write_eval([{ 'id' => 'plain', 'input' => {}, 'gold' => intent('refund') }])

    assert_predicate Eval::Check.new.run, :ok?, 'no judge: in config.yml, and none needed'

    write_eval([{ 'id' => 'reply', 'input' => {}, 'gold' => { 'rubric' => 'Polite.', 'band' => [70, 100] } }])
    errors = Eval::Check.new.run.errors.join("\n")

    assert_includes errors, 'evals/config.yml has no judge: { provider, model }, and router/reply (a rubric gold'
  end

  private

  def router = Eval.fetch('router')

  def intent(value) = { 'fields' => { 'intent' => { 'present' => true, 'check' => 'eq', 'value' => value } } }

  def label(id, pass, intent, labeler: 'agent')
    { 'id' => id, 'pass' => pass, 'labeler' => labeler, 'values' => { 'intent' => intent } }
  end

  def write_eval(rows, grader: nil)
    dir = Eval.path('router', CHECKPOINT)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, 'eval.rb'), "ActiveGenie::Eval.define('router') do\n  call { |input| input }\n" \
                                          "#{"  grader :#{grader}\n" if grader}end\n")
    Eval::Store.write_jsonl(File.join(dir, 'cases.jsonl'), rows)
    FileUtils.rm_f(File.join(dir, 'labels.jsonl'))
    Eval.reset!
    Eval.app_root = @app
  end

  def write_labels(*labels)
    Eval::Store.write_jsonl(Eval.path('router', CHECKPOINT, 'labels.jsonl'), labels)
  end
end
