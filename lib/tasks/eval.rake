# frozen_string_literal: true

# Evals for your own LLM features. See the README that `active_genie:eval:install` writes to evals/.
#
#   rake active_genie:eval EVAL=<name>             the dev pool (MODE=full for every case, REPEAT=n)
#
# A run first shows the eval and what it would call, cost and take, then asks before spending.
# EVAL=<name> is the eval's newest checkpoint; EVAL=<name>/<timestamp> (or the full folder name) pins one.
Rake::Task.define_task(:environment) unless Rake::Task.task_defined?(:environment)

module ActiveGenieEvalTasks
  module_function

  def eval_lib
    require_relative '../active_genie'
    require_relative '../active_genie/eval'
    ActiveGenie::Eval
  end

  def definition
    name = ENV.fetch('EVAL') { abort "EVAL=<name> is required, one of: #{eval_lib.load!.keys.sort.join(', ')}" }
    eval_lib.fetch(name)
  end

  def guard
    yield
  rescue ActiveGenie::Error => e # the eval engine's errors and any other error the gem raises
    abort e.message
  end

  def check!(ref)
    check = eval_lib::Check.new.run(only: ref)
    return if check.ok?

    puts check.report
    abort 'active_genie:eval:check failed; fix the data before spending money.'
  end

  # One eval's run, planned: what it would call before anything is asked.
  Planned = Struct.new(:definition, :system, :items, :runners, keyword_init: true)

  # EVAL=<name>, EVAL=a,b or EVAL=all (the newest checkpoint of every eval); any name can pin a
  # checkpoint, as <name>/<timestamp>.
  def definitions
    names = ENV.fetch('EVAL') { abort "EVAL=<name> (or a,b or all) is required, one of: #{eval_lib.load!.keys.sort.join(', ')}" }
    return eval_lib.load!.values.sort_by(&:name) if names == 'all'

    names.split(',').map { |name| eval_lib.fetch(name.strip) }
  end

  # Shows each eval and the plan, asks once before spending (YES=1 skips the question; without a
  # terminal, YES=1 is required), runs with a progress line, then prints and saves each report. A
  # suite (several evals) ends with one summary table.
  def run(mode, replicates: 1)
    definitions = self.definitions
    definitions.each { |definition| check!(definition.ref) }
    plans = definitions.filter_map { |definition| plan(definition, mode, replicates) }
    abort "No #{mode} cases to run." if plans.empty?
    plans.flat_map(&:runners).each(&:check_providers!) # a provider without a key stops here, before the question
    puts "All #{plans.size} evals: #{eval_lib::Overview.cost(plans.flat_map(&:runners).map(&:estimate))}", '' if plans.size > 1
    return unless confirmed?(plans.flat_map(&:runners))

    boards = plans.map do |planned|
      puts "Running #{planned.definition.ref}..." if plans.size > 1
      planned.runners.each { |runner| runner.run!(judge: true) }
      puts
      report(planned.system, planned.items, mode, exit_on_stop: plans.size == 1)
    end
    summary(boards, mode) if plans.size > 1
  end

  def plan(definition, mode, replicates)
    system = eval_lib::System.from_env(definition)
    items = eval_lib::Selection.call(definition, mode)
    overview = eval_lib::Overview.new(system:)
    if items.empty?
      puts overview.report.to_text, '', "No #{mode} cases in #{definition.ref} yet.", ''
      return
    end

    runners = (1..replicates).map { |r| eval_lib::Runner.new(system:, items:, replicate: r) }
    puts overview.report.concat(overview.plan(mode:, runners:)).to_text, ''
    Planned.new(definition:, system:, items:, runners:)
  end

  # One row per eval (and per variant), and the mean of their rates: each counts the same, however many
  # cases it has.
  def summary(boards, mode)
    rows = boards.flat_map { |board| board.summary_rows.map { |row| row.merge(verdict: board.verdict) } }
    pct = ->(v) { v.nil? ? '-' : format('%.1f%%', v * 100) }
    # `fields` is the share of fields right, next to the case rate, for the evals graded by fields.
    table = rows.map do |row|
      [row[:name], row[:checkpoint], row[:cases], pct.call(row[:rate]), pct.call(row[:fields]),
       row[:delta] ? format('%+.1f', row[:delta] * 100) : '-', mode == 'quick' ? row[:verdict] : '']
    end
    rates = rows.filter_map { |row| row[:rate] }
    report = eval_lib::Report.new.heading("Summary (#{mode})")
    report.table(%w[eval checkpoint cases rate fields delta verdict], table)
    report.line("mean of #{rates.size} rates: #{pct.call(rates.sum / rates.size)}") if rates.any?
    puts '', report.to_text
    exit 1 if mode == 'quick' && boards.any? { |b| b.verdict == 'STOP' }
  end

  def confirmed?(runners)
    paid = runners.sum { |r| r.estimate['cases'] }.positive? || runners.any? { |r| r.unjudged.any? }
    return true if !paid || ENV['YES'] == '1'

    unless $stdin.tty? && $stdout.tty?
      puts 'Nothing was called. Re-run with YES=1 to spend it.'
      return false
    end

    print 'Run it? [y/N] '
    return true if $stdin.gets.to_s.strip.match?(/\Ay(es)?\z/i)

    puts 'Nothing was called.'
    false
  end

  # REPEAT=n: how many replicates to run, 1 or more.
  def replicates
    value = ENV.fetch('REPEAT', '1')
    count = Integer(value, 10, exception: false)
    abort "REPEAT is a number of runs, 1 or more, not #{value.inspect}" unless count&.positive?
    count
  end

  # The report goes to the terminal and, next to the run, to report-<mode>.md (pasteable into a pull
  # request) and report-<mode>.json.
  def report(system, items, mode, exit_on_stop: true)
    board = eval_lib::Scoreboard.new(system:, items:, mode:)
    puts board.report
    FileUtils.mkdir_p(system.run_root)
    markdown = File.join(system.run_root, "report-#{mode}.md")
    File.write(markdown, board.markdown)
    eval_lib::Store.write_json(File.join(system.run_root, "report-#{mode}.json"),
                               { 'text' => board.report, 'verdict' => board.verdict })
    puts '', "report: #{markdown.delete_prefix("#{eval_lib.app_root}/")}"
    exit 1 if exit_on_stop && mode == 'quick' && board.verdict == 'STOP'
    board
  end

  # With EVAL=<name>: that checkpoint's size and diversity. Without: one line per eval, for its newest
  # checkpoint.
  def status
    return puts eval_lib::Overview.new(system: eval_lib::System.from_env(definition)).report.to_text if ENV['EVAL']

    eval_lib.load!.each_value.sort_by(&:name).each do |definition|
      counts = eval_lib::Store.rows(definition).map { |r| "#{r['pool'] || '-'}/#{r['status'] || '-'}" }.tally
      system = eval_lib::System.from_env(definition)
      state = eval_lib::Checkpoint.frozen?(definition.dir) ? 'frozen' : 'draft'
      saved = system.baseline_replicates.any? ? "baseline for #{system.name}" : "no baseline for #{system.name}"
      puts format('%-28s %s (%s): %s; %s', definition.name, definition.checkpoint, state,
                  counts.sort.map { |k, n| "#{k} #{n}" }.join(', '), saved)
    end
  end

  # Promotes the full run to the checkpoint's baseline, which freezes it. Rows still waiting for labels
  # are left out of it, and from then on only a new checkpoint can label them, so they are listed.
  def save
    definition = self.definition
    system = eval_lib::System.from_env(definition)
    saved_by = ENV['BY'] || eval_lib.git('config', 'user.name')
    items = eval_lib::Selection.call(definition, 'full')
    waiting = eval_lib::Baseline.save!(system, items, saved_by:, force: ENV['FORCE'] == '1')
    puts "Saved the baseline of #{definition.ref} for #{system.name}. The checkpoint is frozen now."
    return if waiting.empty?

    puts "WARN  #{waiting.size} row(s) still wait for labels and are left out of this baseline: " \
         "#{waiting.map { |r| "#{r['id']} (#{r['status']})" }.join(', ')}",
         '      To label them, start a new checkpoint: ' \
         "rake \"active_genie:eval:checkpoint[#{definition.name},labeled]\""
  end

  # Copies the newest checkpoint of an eval into a new draft and prints what differs (nothing yet).
  def checkpoint(name, slug)
    dir = eval_lib::Checkpoint.create!(name.to_s, slug)
    puts "  create  #{dir.delete_prefix("#{eval_lib.app_root}/")}/",
         *eval_lib::Checkpoint.diff(dir).map { |line| "  #{line}" },
         'Edit it, then `rake active_genie:eval:check` shows the diff against the checkpoint before it.'
  end

  # Compares the blind passes with the gold. Statuses are computed every time a checkpoint is read, so
  # this only reports them, with the fields that wait for a person.
  def label
    definition = self.definition
    raise eval_lib::CustomGraderLabelingError, definition.ref if definition.custom_grader?

    result = eval_lib::Labeling.statuses(definition)
    waiting = result.count('draft').positive? ? ", #{result.count('draft')} still waiting for a blind pass" : ''
    dropped = result.count('dropped').positive? ? ", #{result.count('dropped')} dropped as unclear" : ''
    puts "#{definition.ref}: #{result.count('confirmed')} confirmed, #{result.count('queued')} waiting for a " \
         "decision#{dropped}#{waiting}"
    result.queue.each do |q|
      puts "  #{q['id']}.#{q['field']}: gold #{JSON.generate(q['gold'])} | A #{q['pass_a'].inspect} | B #{q['pass_b'].inspect}"
    end
    puts 'Settle a queued row: edit its gold if needed and set "status": "decided".' if result.count('queued').positive?
  end
end

namespace :active_genie do
  desc 'Run EVAL=<name> (or a,b or all): shows the cases and the estimate, asks, runs, reports. MODE=quick|full'
  task eval: :environment do
    mode = ENV.fetch('MODE', 'quick')
    abort "MODE is quick or full, not #{mode.inspect}" unless %w[quick full].include?(mode)

    ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.run(mode, replicates: ActiveGenieEvalTasks.replicates) }
  end

  namespace :eval do
    desc 'Free: check evals/config.yml, the checkpoints, and each eval.rb, cases.jsonl and labels.jsonl. ' \
         'EVAL=<name> for one'
    task check: :environment do
      check = ActiveGenieEvalTasks.eval_lib::Check.new.run(only: ENV.fetch('EVAL', nil))
      puts check.report
      exit 1 unless check.ok?
    end

    desc 'Free: start a new draft checkpoint of an eval from its newest one. ' \
         'Usage: active_genie:eval:checkpoint[name,slug]'
    task :checkpoint, %i[name slug] => :environment do |_t, args|
      name = args[:name] || ENV.fetch('EVAL') do
        abort 'Usage: rake "active_genie:eval:checkpoint[ticket_router,more_refunds]"'
      end
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.checkpoint(name, args[:slug]) }
    end

    desc 'Free: each eval\'s newest checkpoint, its cases and baselines; EVAL=<name> for its size and diversity'
    task status: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.status }
    end

    desc 'Paid: the dev pool of EVAL=<name> against its baseline -> GO / LOOK / STOP (asks first)'
    task quick: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.run('quick', replicates: ActiveGenieEvalTasks.replicates) }
    end

    desc 'Paid: every case of EVAL=<name>. REPEAT=3 measures the noise floor (asks first)'
    task full: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.run('full', replicates: ActiveGenieEvalTasks.replicates) }
    end

    desc 'Free: re-print the report of EVAL=<name> from cached outputs. MODE=quick|full'
    task report: :environment do
      ActiveGenieEvalTasks.guard do
        definition = ActiveGenieEvalTasks.definition
        mode = ENV.fetch('MODE', 'full')
        system = ActiveGenieEvalTasks.eval_lib::System.from_env(definition)
        ActiveGenieEvalTasks.report(system, ActiveGenieEvalTasks.eval_lib::Selection.call(definition, mode), mode)
      end
    end

    desc 'Free: promote the complete full run of EVAL=<name> to its baseline, which freezes the checkpoint. BY=name'
    task save: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.save }
    end

    desc 'Free: print the drafts of EVAL=<name> without their gold, for a blind labeler'
    task blind: :environment do
      ActiveGenieEvalTasks.guard do
        lib = ActiveGenieEvalTasks.eval_lib
        lib::Labeling.blind(ActiveGenieEvalTasks.definition).each do |row|
          puts JSON.generate(row)
        end
      end
    end

    desc 'Free: report how the blind labels of EVAL=<name> compare with the gold, and what waits for a decision'
    task label: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.label }
    end
  end
end
