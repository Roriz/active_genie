# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Reads and writes a checkpoint's committed data:
    #
    #   evals/<name>/<checkpoint>/cases.jsonl   one row per case: id, input, and optionally pool, gold,
    #                                           status, tags and why
    #   evals/<name>/<checkpoint>/labels.jsonl  the labels: blind agent passes, or outputs a person accepted
    module Store
      # What a row may say. A row with no status gets one computed from labels.jsonl (see Labeling).
      # `decided` and `excluded` are set by a person.
      STORED = %w[decided excluded].freeze
      # What labels.jsonl makes of a row, each time it is read.
      COMPUTED = %w[no_gold one_label agreed disagreed dropped decided].freeze
      # Every case runs but these: left out by a person, or dropped on a disagreement.
      LEFT_OUT = %w[excluded dropped].freeze
      # The share of cases, in percent, that go to the test pool when a row has no pool.
      TEST_SHARE = 30

      module_function

      def read_jsonl(file)
        return [] unless File.exist?(file)

        File.readlines(file, chomp: true).each_with_index.filter_map do |line, index|
          next if line.strip.empty?

          JSON.parse(line)
        rescue JSON::ParserError => e
          raise InvalidJsonlError.new(file, index + 1, e.message)
        end
      end

      # Through a .tmp file, so an interrupted write never truncates a committed file.
      def write_jsonl(file, rows)
        FileUtils.mkdir_p(File.dirname(file))
        tmp = "#{file}.tmp"
        File.write(tmp, rows.map { |row| "#{JSON.generate(row)}\n" }.join)
        File.rename(tmp, file)
      end

      # One line at the end of a .jsonl file, as an agent labeling by hand would add it.
      def append_jsonl(file, row)
        FileUtils.mkdir_p(File.dirname(file))
        text = File.exist?(file) ? File.read(file) : ''
        File.write(file, "#{"\n" unless text.empty? || text.end_with?("\n")}#{JSON.generate(row)}\n", mode: 'a')
      end

      def write_json(file, data)
        FileUtils.mkdir_p(File.dirname(file))
        tmp = "#{file}.tmp"
        File.write(tmp, JSON.pretty_generate(data))
        File.rename(tmp, file)
      end

      # The rows as written in cases.jsonl.
      def stored_rows(definition)
        read_jsonl(definition.path('cases.jsonl'))
      end

      # The rows with their pool, gold and status filled in from labels.jsonl.
      def rows(definition)
        Labeling.statuses(definition).rows
      end

      def labels(definition)
        read_jsonl(definition.path('labels.jsonl'))
      end

      # Every row of the checkpoint that runs, with or without a gold.
      def cases(definition)
        rows(definition).select { |row| runs?(row) }
      end

      # A status typo keeps the row out: `check` reports it.
      def runs?(row)
        row['status'].nil? || (COMPUTED - LEFT_OUT).include?(row['status'])
      end

      # The pool of a row that names none: a stable TEST_SHARE percent go to test, picked from a hash of
      # the id, so a case never moves when rows are added.
      def pool(id)
        Digest::SHA256.hexdigest(id.to_s)[0, 8].to_i(16) % 100 < TEST_SHARE ? 'test' : 'dev'
      end
    end
  end
end
