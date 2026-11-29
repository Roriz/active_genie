# frozen_string_literal: true

module ActiveGenie
  module Eval
    # Grades the cached records of one run (or baseline) replicate against the rows' gold. A case with
    # no gold yet is left out: it runs, so its output can be read, but it never counts.
    class Results
      Row = Struct.new(:item, :record, :grade, keyword_init: true) do
        def pass? = grade.pass
        def key = item.key
      end

      attr_reader :rows

      def self.load(definition, root, items, replicate: 1)
        rows = items.select(&:gold).map do |item|
          record = item.cached_record(File.join(root, "r#{replicate}", item.file))
          Row.new(item:, record:, grade: Graders.grade(definition, item.gold, record))
        end
        new(rows)
      end

      def initialize(rows)
        @rows = rows
      end

      def by_key
        @by_key ||= rows.to_h { |r| [r.key, r] }
      end

      def missing
        rows.select { |r| r.record.nil? }
      end

      def errors
        rows.select { |r| r.record&.fetch('error', nil) }
      end
    end
  end
end
