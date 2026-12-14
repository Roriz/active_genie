# frozen_string_literal: true

# Adds the lister_with_feud test cases from ProtoQA's crowdsourced dev set (CC BY 4.0, see NOTICE.md
# in this folder).
#
#   bundle exec ruby tasks/eval_sources/protoqa/build.rb
#
# Reads data/dev.crowdsourced.jsonl, a verbatim copy of the upstream file at a pinned commit (URL
# below), and checks its SHA-256. Each line is one Family Feud style question that about 100
# crowdworkers answered (umass-crowdsource), with their answers clustered by hand and counted. The
# counts are the gold, so the rows need no labeling: they have no status and run as they are. Each
# row's gold is one `feud_score` check: the crowd count the first five items earn, over the count of
# the five biggest clusters, must reach half.
# Re-running adds only ids the checkpoint does not have yet, so it never touches an existing row.
#
# This folder is in tasks/, which the gem doesn't ship; the checkpoint keeps only the NOTICE.md.

require_relative '../../../lib/active_genie'
require_relative '../../../lib/active_genie/eval'

module ProtoqaSource
  # Provenance: FILE is this upstream file, unmodified. Fetch it and compare SHA-256s to check.
  COMMIT = 'c6c5696cd0cc18d990499a431c2923cef8003104'
  URL = "https://raw.githubusercontent.com/iesl/protoqa-data/#{COMMIT}/data/dev/dev.crowdsourced.jsonl".freeze
  SHA256 = 'cd3bec04e9ec9294ebf5b75eda6eb0d5abcffec926407eaf852be9c744c67ce5'
  REPO = File.expand_path('../../..', __dir__)
  FILE = File.join(__dir__, 'data', 'dev.crowdsourced.jsonl')

  K = 5
  MIN = 0.5

  module_function

  def run
    verify!

    questions = File.readlines(FILE, chomp: true).reject { |line| line.strip.empty? }.map { |line| JSON.parse(line) }
    ActiveGenie::Eval.app_root = REPO
    definition = ActiveGenie::Eval.fetch('lister_with_feud')
    if ActiveGenie::Eval::Checkpoint.frozen?(definition.dir)
      abort "#{definition.ref} is frozen by its baseline. Start a new checkpoint first: " \
            'rake active_genie:eval:checkpoint EVAL=lister_with_feud SLUG=protoqa'
    end

    rows = ActiveGenie::Eval::Store.stored_rows(definition)
    known = rows.to_set { |r| r['id'] }
    added = questions.map { |q| row(q) }.reject { |r| known.include?(r['id']) }
    ActiveGenie::Eval::Store.write_jsonl(definition.path('cases.jsonl'), (rows + added).sort_by { |r| r['id'] })
    puts "#{definition.ref}: #{added.size} new test cases (#{questions.size} ProtoQA questions)"
  end

  def verify!
    raise "#{FILE} is missing: restore it from git, or fetch #{URL}" unless File.exist?(FILE)
    return if Digest::SHA256.file(FILE).hexdigest == SHA256

    raise "#{FILE}: SHA-256 mismatch, it no longer matches #{URL}; restore it from git"
  end

  # Every cluster is kept, in upstream order: an item that names a small cluster still scores.
  def row(question)
    clusters = question.dig('answers', 'clusters').values.map do |cluster|
      { 'answers' => cluster.fetch('answers'), 'count' => cluster.fetch('count') }
    end
    counts = clusters.map { |c| c['count'] }
    { 'id' => "protoqa_#{question.dig('metadata', 'id')}", 'pool' => 'test', 'source' => 'protoqa',
      'tags' => { 'domain' => 'crowd', 'difficulty' => 'subtle' },
      'input' => { 'theme' => question.dig('question', 'original') },
      'gold' => { 'checks' => [{ 'type' => 'feud_score', 'k' => K, 'min' => MIN, 'clusters' => clusters }] },
      'why' => "ProtoQA crowdsourced dev: #{counts.sum} crowd answers in #{clusters.size} clusters; the " \
               "#{K} biggest hold #{counts.max(K).sum}, and the first #{K} items must earn at least half of that." }
  end
end

ProtoqaSource.run if $PROGRAM_NAME == __FILE__
