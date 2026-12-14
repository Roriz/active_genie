# frozen_string_literal: true

# Adds unanimous human preference pairs and human ties to `comparator` from NVIDIA's HelpSteer2
# preference split (CC BY 4.0, see NOTICE.md in this folder).
#
#   bundle exec ruby tasks/eval_sources/helpsteer2_preference/build.rb
#
# Downloads preference.jsonl.gz into tmp/datasets/helpsteer2 (gitignored), verifies its pinned
# SHA-256, and selects:
# - PER_LENGTH_SIDE (20) unanimous strong human preference pairs where the chosen reply is longer
# - PER_LENGTH_SIDE (20) unanimous strong human preference pairs where the chosen reply is shorter
#   (all three independent human annotators agreed with |strength| >= 2)
# - TIES (10) human consensus tie pairs (`preference_strength == 0`, all three annotators in -1..1)
#
# Because every picked pair already reflects 3-human consensus, rows carry their human gold directly
# without requiring extra LLM passes. Which response is `player_a` is decided by a hash of the id.
#
# This folder is in tasks/, which the gem doesn't ship; the checkpoint keeps only the NOTICE.md.

require 'fileutils'
require 'zlib'
require_relative '../../../lib/active_genie'
require_relative '../../../lib/active_genie/eval'

module Helpsteer2PreferenceSource
  REVISION = '990b2711a36180dd19d9c94b8627844866f8982a'
  URL = "https://huggingface.co/datasets/nvidia/HelpSteer2/resolve/#{REVISION}/preference/preference.jsonl.gz".freeze
  SHA256 = 'a5cd48600fb7a330cf0ccc8f59051e24e8f236907c379f42eff1ba18da55204b'
  REPO = File.expand_path('../../..', __dir__)
  FILE = File.join(REPO, 'tmp', 'datasets', 'helpsteer2', 'preference.jsonl.gz')

  PER_LENGTH_SIDE = 20
  TIES = 10
  PROMPT_CHARS = (30..600)
  REPLY_CHARS = (60..1200)
  SENSITIVE = /\b(sex\w*|porn\w*|nude|naked|drugs?|cocaine|heroin|meth|kill\w*|murder\w*|
                 guns?|weapons?|bombs?|suicid\w*|steal\w*|racis\w*|slurs?|hack\w*|poison\w*|
                 abuse\w*|rape|terror\w*|nazi\w*|violen\w*|fuck\w*|shit\w*|bitch\w*)\b/ix
  TURN_MARKER = /<extra_id_|<\|im_|Human:|Assistant:/
  NON_LATIN = /\p{Hangul}|\p{Han}|\p{Hiragana}|\p{Katakana}|\p{Cyrillic}|\p{Arabic}/
  CRITERIA = 'Which response is more helpful, accurate, and complete for the user request below?'

  module_function

  def run
    download unless File.exist?(FILE)
    verify!

    strong = []
    ties = []
    Zlib::GzipReader.open(FILE, external_encoding: Encoding::UTF_8) do |gz|
      gz.each_line do |line|
        rec = JSON.parse(line)
        cand = candidate(rec)
        next unless cand

        cand[:kind] == 'tie' ? ties << cand : strong << cand
      end
    end

    picked = pick_balanced(strong, ties)

    ActiveGenie::Eval.app_root = REPO
    definition = ActiveGenie::Eval.fetch('comparator')
    if ActiveGenie::Eval::Checkpoint.frozen?(definition.dir)
      abort "#{definition.ref} is frozen by its baseline. Start a new checkpoint first: " \
            'rake active_genie:eval:checkpoint EVAL=comparator SLUG=helpsteer2_preference'
    end

    rows = ActiveGenie::Eval::Store.stored_rows(definition).reject { |r| r['source'] == 'helpsteer2-pref' }
    added = picked.map { |c| row(c) }
    ActiveGenie::Eval::Store.write_jsonl(definition.path('cases.jsonl'), (rows + added).sort_by { |r| r['id'] })
    puts "#{definition.ref}: #{added.size} HelpSteer2 preference cases written " \
         "(#{PER_LENGTH_SIDE} longer, #{PER_LENGTH_SIDE} shorter, #{TIES} ties)"
  end

  def download
    FileUtils.mkdir_p(File.dirname(FILE))
    system('curl', '-sSL', '-o', FILE, URL, exception: true)
  end

  def verify!
    return if Digest::SHA256.file(FILE).hexdigest == SHA256

    raise "#{FILE}: SHA-256 mismatch, it no longer matches #{URL}; delete it and re-run"
  end

  def candidate(rec)
    prompt = rec['prompt'].to_s.strip
    r1 = rec['response_1'].to_s.strip
    r2 = rec['response_2'].to_s.strip
    return unless usable?(prompt, r1, r2)

    prefs = Array(rec['three_most_similar_preferences'])
    return unless prefs.size == 3

    strengths = prefs.map { |p| p['strength'] }
    id = "hs2p_#{Digest::SHA256.hexdigest("#{prompt}\0#{r1}\0#{r2}")[0, 10]}"
    prompt_sha = Digest::SHA256.hexdigest(prompt)

    if strengths.all? { |s| s >= 2 } || strengths.all? { |s| s <= -2 }
      return if r1.size == r2.size

      good, bad = rec['preference_strength'].positive? ? [r2, r1] : [r1, r2]
      length = good.size > bad.size ? 'picked_longer' : 'picked_shorter'
      { id:, prompt_sha:, prompt:, good:, bad:, kind: length, strengths: }
    elsif rec['preference_strength'].zero? && strengths.all? { |s| s.abs <= 1 }
      { id:, prompt_sha:, prompt:, good: r1, bad: r2, kind: 'tie', strengths: }
    end
  end

  def usable?(prompt, first, second)
    return false unless PROMPT_CHARS.cover?(prompt.size)
    return false unless REPLY_CHARS.cover?(first.size) && REPLY_CHARS.cover?(second.size)
    return false if first.casecmp?(second) || first.start_with?(second) || second.start_with?(first)

    [prompt, first, second].none? { |t| t.match?(SENSITIVE) || t.match?(TURN_MARKER) || t.match?(NON_LATIN) }
  end

  def pick_balanced(strong, ties)
    used = {}
    take = lambda do |list, limit|
      list.sort_by { |c| c[:id] }.each_with_object([]) do |cand, out|
        next if used[cand[:prompt_sha]] || out.size >= limit

        used[cand[:prompt_sha]] = true
        out << cand
      end
    end

    longer = take.call(strong.select { |c| c[:kind] == 'picked_longer' }, PER_LENGTH_SIDE)
    shorter = take.call(strong.select { |c| c[:kind] == 'picked_shorter' }, PER_LENGTH_SIDE)
    picked_ties = take.call(ties, TIES)
    want = (2 * PER_LENGTH_SIDE) + TIES
    got = longer + shorter + picked_ties
    raise "only #{got.size} cases, want #{want}" unless got.size == want

    got
  end

  def row(cand)
    good_is_a = Digest::SHA256.hexdigest("#{cand[:id]}:side").to_i(16).even?
    player_a, player_b = good_is_a ? [cand[:good], cand[:bad]] : [cand[:bad], cand[:good]]
    if cand[:kind] == 'tie'
      winner = 'either'
      tags = { 'domain' => 'assistant', 'difficulty' => 'subtle', 'tie' => true }
      why = "HelpSteer2 preference: human consensus tie (preference_strength=0, 3 raters: #{cand[:strengths]})."
    else
      winner = good_is_a ? 'a' : 'b'
      tags = { 'domain' => 'assistant', 'difficulty' => 'subtle', 'length' => cand[:kind] }
      why = "HelpSteer2 preference: all 3 human annotators unanimously agreed (strengths #{cand[:strengths]})."
    end
    { 'id' => cand[:id], 'pool' => 'test', 'source' => 'helpsteer2-pref', 'tags' => tags,
      'input' => { 'player_a' => player_a, 'player_b' => player_b,
                   'criteria' => "#{CRITERIA}\n\nUser request:\n#{cand[:prompt]}" },
      'gold' => { 'winner' => winner }, 'why' => why }
  end
end

Helpsteer2PreferenceSource.run if $PROGRAM_NAME == __FILE__
