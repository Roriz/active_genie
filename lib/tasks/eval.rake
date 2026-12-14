# frozen_string_literal: true

# Evals for your own LLM features. See the README that `active_genie:eval:new` writes to evals/.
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
      runners = planned.runners
      to_run = runners.size > 1 ? runners.select { |r| r.pending.any? || r.unjudged.any? } : runners
      (to_run.empty? ? [runners.first] : to_run).each { |runner| runner.run!(judge: true) }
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

    unless interactive?
      puts 'Nothing was called. Re-run with YES=1 to spend it.'
      return false
    end

    print 'Run it? [y/N] '
    return true if $stdin.gets.to_s.strip.match?(/\Ay(es)?\z/i)

    puts 'Nothing was called.'
    false
  end

  def interactive?
    $stdin.tty? && $stdout.tty?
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

  # What `check` prints before its checks. With EVAL=<name>: that checkpoint's size and diversity.
  # Without: one line per eval, for its newest checkpoint.
  def status(only)
    if only && only != 'all'
      return eval_lib::Overview.new(system: eval_lib::System.from_env(eval_lib.fetch(only))).report.to_text
    end

    eval_lib.load!.each_value.sort_by(&:name).map { |definition| status_line(definition) }.join("\n")
  end

  def status_line(definition)
    rows = eval_lib::Store.rows(definition)
    pools = rows.map { |r| r['pool'] }.tally
    statuses = rows.map { |r| r['status'] }.tally
    parts = { 'without gold' => statuses['no_gold'].to_i, 'with labels that disagree' => statuses['disagreed'].to_i,
              'left out' => rows.count { |r| !eval_lib::Store.runs?(r) } }
    details = parts.select { |_label, n| n.positive? }.map { |label, n| "#{n} #{label}" }
    system = eval_lib::System.from_env(definition)
    state = eval_lib::Checkpoint.frozen?(definition.dir) ? 'frozen' : 'draft'
    saved = system.baseline_replicates.any? ? "baseline for #{system.name}" : "no baseline for #{system.name}"
    format('%-24s %s (%s): %d cases (%d dev, %d test)%s; %s', definition.name, definition.checkpoint, state,
           rows.size, pools['dev'].to_i, pools['test'].to_i, details.any? ? ", #{details.join(', ')}" : '', saved)
  end

  # Saves the checkpoint's baseline, which freezes it. It first runs what the baseline is missing
  # (Baseline::REPLICATES complete full runs), after the same question as a run.
  def save
    definition = self.definition
    check!(definition.ref)
    system = eval_lib::System.from_env(definition)
    items = eval_lib::Selection.call(definition, 'full')
    force = ENV['FORCE'] == '1'
    eval_lib::Baseline.ready!(system, items, force:) # before anything is spent
    return unless complete?(system, items)

    disagreed = eval_lib::Baseline.save!(system, items, saved_by: ENV['BY'] || eval_lib.git('config', 'user.name'),
                                                        force:)
    puts "Saved the baseline of #{definition.ref} for #{system.name}. The checkpoint is frozen now."
    return if disagreed.empty?

    puts "WARN  #{disagreed.size} case(s) were saved on the first label, where the labels disagree: " \
         "#{disagreed.map { |r| r['id'] }.join(', ')}. To settle them later, start a new checkpoint: " \
         "rake active_genie:eval:checkpoint EVAL=#{definition.name} SLUG=settled"
  end

  # Runs the full runs a baseline still needs, or returns false when the answer is no.
  def complete?(system, items)
    runners = (1..eval_lib::Baseline::REPLICATES).map { |r| eval_lib::Runner.new(system:, items:, replicate: r) }
    return true if runners.none? { |r| r.pending.any? || r.unjudged.any? }

    runners.each(&:check_providers!)
    plan = eval_lib::Overview.new(system:).plan(mode: 'full', runners:).to_text
    puts "A baseline needs #{runners.size} complete full runs, to tell a real change from noise. " \
         'This runs what is missing, then saves:', '', plan, ''
    return false unless confirmed?(runners)

    runners.select { |r| r.pending.any? || r.unjudged.any? }.each { |runner| runner.run!(judge: true) }
    true
  end

  # Copies the newest checkpoint of an eval into a new draft and prints what differs (nothing yet).
  def checkpoint(name, slug)
    dir = eval_lib::Checkpoint.create!(name.to_s, slug)
    puts "  create  #{dir.delete_prefix("#{eval_lib.app_root}/")}/",
         *eval_lib::Checkpoint.diff(dir).map { |line| "  #{line}" },
         'Edit it, then `rake active_genie:eval:check` shows the diff against the checkpoint before it.'
  end

  # What a blind labeler gets: the cases still missing a pass, their input and the answer's shape.
  def blind
    definition = self.definition
    cases = eval_lib::Labeling.blind(definition)
    return puts("#{definition.ref}: every case has its labels. Nothing to label.") if cases.empty?

    labels = definition.path('labels.jsonl').delete_prefix("#{eval_lib.app_root}/")
    puts "#{definition.ref}: #{cases.size} case(s) to label. Follow evals/LABELING.md. For each case, append one line " \
         "to #{labels}:", '  {"id": "<id>", "pass": "<pass>", "labeler": "<your name>", "values": <your answer>}', ''
    cases.each do |row|
      puts "case #{row['id']}, pass #{row['pass']}", "  input:  #{JSON.generate(row['input'])}"
      puts "  twin:   #{JSON.generate(row['twin'])} (merged over the input: answer for both)" if row['twin']
      puts "  values: #{row['values']}", ''
    end
  end

  # Shows each case without a gold with its last output, and stores the ones you accept as their gold.
  def accept(input: $stdin, output: $stdout)
    definition = self.definition
    accept = eval_lib::Accept.new(system: eval_lib::System.from_env(definition), variant: variant(definition))
    candidates = accept.candidates
    return output.puts("#{definition.ref}: every case has a gold. Nothing to accept.") if accept.items.empty?

    if accept.unrun.any?
      output.puts "#{accept.unrun.size} case(s) without a gold have no output for this code yet: run " \
                  "`rake active_genie:eval EVAL=#{definition.name} MODE=full` to see them."
    end
    return if candidates.empty?

    unless interactive?
      abort 'active_genie:eval:accept asks about each case, so it needs a terminal. Run it in one, or have two ' \
            'agents label the cases instead (evals/LABELING.md).'
    end

    review(accept, candidates, input:, output:)
  end

  def variant(definition)
    name = ENV.fetch('VARIANT', nil)
    return name if name.nil? || definition.variants.key?(name)

    abort "VARIANT=#{name} is not a variant of #{definition.name} (variants: #{definition.variants.keys.join(', ')})"
  end

  def review(accept, candidates, input:, output:)
    accepted = 0
    candidates.each_with_index do |candidate, index|
      output.puts '', "[#{index + 1}/#{candidates.size}] #{candidate.item.id}#{" (variant #{accept.variant})" if accept.variant}",
                  "  input:     #{JSON.generate(candidate.item.input)}"
      next output.puts("  #{candidate.problem}") if candidate.problem

      output.puts "  output:    #{JSON.generate(candidate.output)}"
      output.puts "  reasoning: #{candidate.reasoning}" if candidate.reasoning
      output.puts "  gold:      #{JSON.generate(candidate.gold)}"
      output.print '[a]ccept / [s]kip / [q]uit: '
      answer = input.gets.to_s.strip.downcase
      break if answer.start_with?('q')
      next unless answer.start_with?('a')

      accept.accept!(candidate)
      accepted += 1
    end
    output.puts '', "Accepted #{accepted}: their gold is in labels.jsonl now (labeler \"you\")."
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
    desc 'Free: each eval\'s cases and baselines, then the checks of evals/config.yml, the checkpoints, eval.rb, ' \
         'cases.jsonl and labels.jsonl. EVAL=<name> for one, with its size and diversity'
    task check: :environment do
      only = ENV.fetch('EVAL', nil)
      check = ActiveGenieEvalTasks.eval_lib::Check.new.run(only:)
      ActiveGenieEvalTasks.guard { puts ActiveGenieEvalTasks.status(only), '' } if check.ok?
      puts check.report
      exit 1 unless check.ok?
    end

    desc 'Free: start a new draft checkpoint from the newest one. EVAL=<name> SLUG=<what_changes>'
    task :checkpoint, %i[name slug] => :environment do |_t, args|
      name = args[:name] || ENV.fetch('EVAL') do
        abort 'Usage: rake active_genie:eval:checkpoint EVAL=ticket_router SLUG=more_refunds'
      end
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.checkpoint(name, args[:slug] || ENV.fetch('SLUG', nil)) }
    end

    desc 'Paid: the dev pool of EVAL=<name> against its baseline -> GO / LOOK / STOP (asks first)'
    task quick: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.run('quick', replicates: ActiveGenieEvalTasks.replicates) }
    end

    desc 'Paid: every case of EVAL=<name>. REPEAT=n runs it n times (asks first)'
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

    desc 'Save the baseline of EVAL=<name>, which freezes the checkpoint. Runs what is missing first ' \
         '(paid, asks first). BY=name'
    task save: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.save }
    end

    desc 'Free: print the cases of EVAL=<name> still missing a label, without gold or outputs, for a blind labeler'
    task blind: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.blind }
    end

    desc 'Free: show each case of EVAL=<name> without a gold, with its last output, and accept it as the gold. ' \
         'VARIANT=name'
    task accept: :environment do
      ActiveGenieEvalTasks.guard { ActiveGenieEvalTasks.accept }
    end
  end
end
