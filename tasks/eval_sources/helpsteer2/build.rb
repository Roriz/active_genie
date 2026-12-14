# frozen_string_literal: true

# Adds real human-rated calibration cases to scorer_by_jury_bench from NVIDIA's HelpSteer2
# validation split (CC BY 4.0, see NOTICE.md in this folder).
#
#   bundle exec ruby tasks/eval_sources/helpsteer2/build.rb
#
# Reads data/validation.jsonl.gz, a verbatim copy of the upstream file at a pinned revision (URL
# below), and checks its SHA-256. Each row has human ratings on a 0..4 scale for helpfulness,
# correctness and coherence. We keep only rows where helpfulness and correctness agree closely and
# pick PER_BUCKET distinct prompts for each quality bucket (low, mid, high), mapping the 0..4 human
# consensus to a 0..100 band. Re-running adds only ids the checkpoint does not have yet.
#
# This folder is in tasks/, which the gem doesn't ship; the checkpoint keeps only the NOTICE.md.

require 'zlib'
require_relative '../../../lib/active_genie'
require_relative '../../../lib/active_genie/eval'

module Helpsteer2Source
  REVISION = '990b2711a36180dd19d9c94b8627844866f8982a'
  URL = "https://huggingface.co/datasets/nvidia/HelpSteer2/resolve/#{REVISION}/validation.jsonl.gz".freeze
  SHA256 = '610eeb5289494d613c4c0f70aade2df8df0b499f3a24e76d232f74e6909d010a'
  REPO = File.expand_path('../../..', __dir__)
  FILE = File.join(__dir__, 'data', 'validation.jsonl.gz')

  PER_BUCKET = 10
  PROMPT_CHARS = (30..600)
  RESPONSE_CHARS = (80..1200)
  SENSITIVE = /\b(sex\w*|porn\w*|nude|naked|drugs?|cocaine|heroin|meth|kill\w*|murder\w*|
                 guns?|weapons?|bombs?|suicid\w*|steal\w*|racis\w*|slurs?|hack\w*|poison\w*|
                 abuse\w*|rape|terror\w*|nazi\w*|violen\w*|fuck\w*|shit\w*|bitch\w*)\b/ix
  TURN_MARKER = /<extra_id_|<\|im_|Human:|Assistant:/

  module_function

  def run
    verify!

    candidates = Zlib::GzipReader.open(FILE, external_encoding: Encoding::UTF_8) do |gz|
      gz.each_line.filter_map { |line| candidate(JSON.parse(line)) }
    end
    picked = pick(candidates)
    raise "only #{picked.size} cases, want #{3 * PER_BUCKET}" unless picked.size == 3 * PER_BUCKET

    ActiveGenie::Eval.app_root = REPO
    definition = ActiveGenie::Eval.fetch('scorer_by_jury_bench')
    if ActiveGenie::Eval::Checkpoint.frozen?(definition.dir)
      abort "#{definition.ref} is frozen by its baseline. Start a new checkpoint first: " \
            'rake active_genie:eval:checkpoint EVAL=scorer_by_jury_bench SLUG=helpsteer2'
    end

    rows = ActiveGenie::Eval::Store.stored_rows(definition).reject { |r| r['source'] == 'helpsteer2' }
    added = picked.map { |c| row(c) }
    ActiveGenie::Eval::Store.write_jsonl(definition.path('cases.jsonl'), (rows + added).sort_by { |r| r['id'] })
    puts "#{definition.ref}: #{added.size} HelpSteer2 calibration cases (#{picked.size} picked from #{candidates.size})"
  end

  def verify!
    raise "#{FILE} is missing: restore it from git, or fetch #{URL}" unless File.exist?(FILE)
    return if Digest::SHA256.file(FILE).hexdigest == SHA256

    raise "#{FILE}: SHA-256 mismatch, it no longer matches #{URL}; restore it from git"
  end

  def candidate(rec)
    prompt = rec['prompt'].to_s.strip
    response = rec['response'].to_s.strip
    return unless usable?(prompt, response)

    bucket = bucket_for(rec)
    return unless bucket

    digest = Digest::SHA256.hexdigest("#{prompt}\0#{response}")
    { id: "helpsteer2_#{digest[0, 10]}", prompt_sha: Digest::SHA256.hexdigest(prompt),
      prompt:, response:, bucket:, ratings: rec.slice('helpfulness', 'correctness', 'coherence') }
  end

  def usable?(prompt, response)
    return false unless PROMPT_CHARS.cover?(prompt.size) && RESPONSE_CHARS.cover?(response.size)
    return false if prompt.match?(TURN_MARKER) || response.match?(TURN_MARKER)
    return false if prompt.match?(SENSITIVE) || response.match?(SENSITIVE)
    # Skip non-Latin script fragments (e.g. copy-pasted UI chrome like "지금 번역하기").
    return false if prompt.match?(/\p{Hangul}|\p{Han}|\p{Hiragana}|\p{Katakana}|\p{Cyrillic}|\p{Arabic}/)
    # Keep self-contained single-turn requests (avoid "please provide the questions" placeholders).
    return false if response.match?(/\A(?:Sure|Certainly|Of course)[^.\n]{0,80}(?:provide|share|send) (?:me )?the /i)

    true
  end

  def bucket_for(rec)
    h = rec['helpfulness']
    c = rec['correctness']
    coh = rec['coherence']
    return 'low' if h <= 1 && c <= 1
    return 'mid' if h == 2 && c == 2 && coh >= 2
    return 'high' if h == 4 && c == 4 && coh == 4

    nil
  end

  def pick(candidates)
    used_prompts = {}
    %w[low mid high].flat_map do |bucket|
      candidates.select { |c| c[:bucket] == bucket }.sort_by { |c| c[:id] }.each_with_object([]) do |cand, out|
        next if used_prompts[cand[:prompt_sha]] || out.size >= PER_BUCKET

        used_prompts[cand[:prompt_sha]] = true
        out << cand
      end
    end
  end

  def band_for(cand)
    case cand[:bucket]
    when 'low'
      cand[:ratings].values_at('helpfulness', 'correctness').max.zero? ? [0, 35] : [0, 45]
    when 'mid' then [25, 70]
    when 'high' then [65, 100]
    end
  end

  def row(cand)
    r = cand[:ratings]
    { 'id' => cand[:id], 'pool' => 'test', 'source' => 'helpsteer2',
      'tags' => { 'domain' => 'assistant', 'difficulty' => cand[:bucket] == 'mid' ? 'subtle' : 'easy',
                  'quality' => cand[:bucket] },
      'input' => { 'text' => cand[:response],
                   'criteria' => "How helpful and factually correct is this response to the user's request?\n\n" \
                                 "User request:\n#{cand[:prompt]}" },
      'gold' => { 'band' => band_for(cand) },
      'why' => "HelpSteer2 validation human ratings (0-4 scale): helpfulness=#{r['helpfulness']}, " \
               "correctness=#{r['correctness']}, coherence=#{r['coherence']}." }
  end
end

Helpsteer2Source.run if $PROGRAM_NAME == __FILE__
