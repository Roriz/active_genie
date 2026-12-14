# frozen_string_literal: true

# Adds real negation-reasoning cases to extractor_with_litote from CondaQA (Apache-2.0, see
# NOTICE.md in this folder): passages whose meaning hinges on a negation cue, with a yes / no
# question; "DON'T KNOW" becomes absent gold (the extractor answers null when the passage gives no
# basis to answer).
#
#   bundle exec ruby tasks/eval_sources/condaqa/build.rb
#
# Downloads the test split at a pinned commit into tmp/datasets/condaqa (gitignored), checks its
# SHA-256, and picks balanced YES / NO / DON'T KNOW questions from distinct passages in a stable
# hash order for both dev (9 cases) and test (45 cases).
#
# This folder is in tasks/, which the gem doesn't ship; the checkpoint keeps only the NOTICE.md.

require 'fileutils'
require_relative '../../../lib/active_genie'
require_relative '../../../lib/active_genie/eval'

module CondaqaSource
  REVISION = '3c9caa2f2f6960711e7f4d2e800581def2b6c183'
  URL = "https://huggingface.co/datasets/lasha-nlp/CONDAQA/resolve/#{REVISION}/test.json".freeze
  SHA256 = 'ffd7f4ad85689b2317283430a226cd759c3ccc40070e6a32652e7ae84ae90e8e'
  REPO = File.expand_path('../../..', __dir__)
  FILE = File.join(REPO, 'tmp', 'datasets', 'condaqa', 'test.json')

  POOLS = {
    'dev' => { 'YES' => 4, 'NO' => 4, "DON'T KNOW" => 1 },
    'test' => { 'YES' => 18, 'NO' => 18, "DON'T KNOW" => 9 }
  }.freeze
  ANSWERS = { 'YES' => 'yes', 'NO' => 'no', "DON'T KNOW" => nil }.freeze
  MAX_CHARS = 1500

  module_function

  def run
    download unless File.exist?(FILE)
    verify!

    source_rows = File.readlines(FILE, chomp: true).reject(&:empty?).map { |line| JSON.parse(line) }
    picked = pick(source_rows)

    ActiveGenie::Eval.app_root = REPO
    definition = ActiveGenie::Eval.fetch('extractor_with_litote')
    if ActiveGenie::Eval::Checkpoint.frozen?(definition.dir)
      abort "#{definition.ref} is frozen by its baseline. Start a new checkpoint first: " \
            'rake active_genie:eval:checkpoint EVAL=extractor_with_litote SLUG=condaqa'
    end

    rows = ActiveGenie::Eval::Store.stored_rows(definition).reject { |r| r['source'] == 'condaqa' }
    added = picked.map { |pool, rec| row(pool, rec) }
    ActiveGenie::Eval::Store.write_jsonl(definition.path('cases.jsonl'), (rows + added).sort_by { |r| r['id'] })
    puts "#{definition.ref}: #{added.size} CondaQA cases written " \
         "(#{added.count { |r| r['pool'] == 'dev' }} dev, #{added.count { |r| r['pool'] == 'test' }} test)"
  end

  def download
    FileUtils.mkdir_p(File.dirname(FILE))
    system('curl', '-sSL', '-o', FILE, URL, exception: true)
  end

  def verify!
    return if Digest::SHA256.file(FILE).hexdigest == SHA256

    raise "#{FILE}: SHA-256 mismatch, it no longer matches #{URL}; delete it and re-run"
  end

  def pick(rows)
    eligible = rows.select { |r| ANSWERS.key?(r['label']) && r['sentence1'].size <= MAX_CHARS }
                   .sort_by { |r| Digest::SHA256.hexdigest(r['SampleID'].to_s) }
    used = {}
    POOLS.flat_map do |pool, counts|
      counts.flat_map do |label, limit|
        eligible.select { |r| r['label'] == label }.each_with_object([]) do |rec, out|
          next if used[rec['PassageID']] || out.size >= limit

          used[rec['PassageID']] = true
          out << [pool, rec]
        end
      end
    end
  end

  def row(pool, rec)
    description = "#{rec['sentence2']} Answer yes or no. Null only if the passage gives no basis to answer."
    schema = { 'answer' => { 'type' => 'string', 'enum' => %w[yes no], 'description' => description } }
    { 'id' => "condaqa_#{rec['SampleID']}", 'pool' => pool, 'source' => 'condaqa',
      'tags' => { 'domain' => 'general', 'difficulty' => 'adversarial', 'negation_cue' => rec['original cue'] },
      'input' => { 'text' => rec['sentence1'], 'schema' => schema },
      'gold' => { 'fields' => { 'answer' => answer_gold(ANSWERS.fetch(rec['label'])) } },
      'why' => "CondaQA crowd label #{rec['label']} for a passage that hinges on the negation cue " \
               "\"#{rec['original cue']}\"." }
  end

  def answer_gold(answer)
    answer ? { 'present' => true, 'check' => 'eq', 'value' => answer } : { 'present' => false }
  end
end

CondaqaSource.run if $PROGRAM_NAME == __FILE__
