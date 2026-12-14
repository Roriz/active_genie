# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Reads and writes a checkpoint's committed data:
    #
    #   evals/<name>/<checkpoint>/cases.jsonl   one row per case: pool, status, tags, input, gold and why
    #   evals/<name>/<checkpoint>/labels.jsonl  the blind labeling passes of the drafted rows
    module Store
      # What a row may say. A row with no status has no labeling step and always runs. `draft` marks a
      # row to label: its status is then computed from labels.jsonl (see Labeling). `decided` and
      # `excluded` are set by a person.
      STORED = %w[draft decided excluded].freeze
      # What labels.jsonl makes of a `draft` row, each time it is read.
      COMPUTED = %w[draft queued confirmed dropped].freeze
      # A row runs with no status, or once labeling confirmed it or a person decided it.
      RUNNING = %w[confirmed decided].freeze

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

      # The rows with each drafted row's status computed from its labels.
      def rows(definition)
        Labeling.statuses(definition).rows
      end

      def labels(definition)
        read_jsonl(definition.path('labels.jsonl'))
      end

      # Every row of the checkpoint that runs.
      def cases(definition)
        rows(definition).select { |row| runs?(row) }
      end

      def runs?(row)
        row['status'].nil? || RUNNING.include?(row['status'])
      end
    end
  end
end
