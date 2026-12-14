# frozen_string_literal: true

module ActiveGenie
  module Eval
    # An eval is a series of checkpoints, `evals/<name>/<timestamp>_<slug>/`, named like Rails
    # migrations so they sort by age. EVAL=<name> runs the newest one.
    #
    # A checkpoint is a draft, free to edit, until `active_genie:eval:save` saves a baseline in it. That
    # freezes it: BASE.json records a hash of each of FROZEN, and `check` fails once one no longer
    # matches, so a baseline is always compared on the cases it was run on. To change a frozen eval,
    # `active_genie:eval:checkpoint EVAL=name SLUG=slug` copies the newest checkpoint into a new draft.
    module Checkpoint
      PATTERN = /\A\d{14}_[a-z][a-z0-9_]*\z/
      FROZEN = %w[eval.rb cases.jsonl labels.jsonl].freeze
      # What a new checkpoint copies from the newest one: never its runs or baselines.
      COPIED = [*FROZEN, 'NOTICE.md'].freeze
      DEFAULT_KEEP = 3

      module_function

      # The checkpoint folders of an eval, oldest first.
      def dirs(name)
        Dir.glob(Eval.path(name, '*', 'eval.rb')).map { |file| File.dirname(file) }
      end

      # How many checkpoints `check` lets an eval keep before it warns (`keep_checkpoints:`).
      def keep
        Integer(Eval.config.fetch('keep_checkpoints', DEFAULT_KEEP), exception: false) || DEFAULT_KEEP
      end

      # { file => SHA-256 of its content, or nil when it doesn't exist }.
      def hashes(dir)
        FROZEN.to_h do |file|
          path = File.join(dir, file)
          [file, File.exist?(path) ? Digest::SHA256.file(path).hexdigest : nil]
        end
      end

      def baselines(dir)
        Dir.glob(File.join(dir, 'baselines', '*', 'BASE.json')).map { |file| JSON.parse(File.read(file)) }
      end

      def frozen?(dir)
        baselines(dir).any?
      end

      # The files of a frozen checkpoint that changed since a baseline froze them.
      def changed(dir)
        now = hashes(dir)
        baselines(dir).flat_map { |meta| (meta['files'] || {}).reject { |file, sha| now[file] == sha }.keys }.uniq.sort
      end

      # Raises when a frozen checkpoint's files no longer match its baselines.
      def verify!(definition)
        changed = changed(definition.dir)
        raise FrozenCheckpointChangedError.new(definition.ref, changed) if changed.any?
      end

      # Copies the newest checkpoint of `name` into a new draft, `<timestamp>_<slug>/`, and returns it.
      def create!(name, slug, now: Time.now)
        raise InvalidCheckpointSlugError.new(name, slug) unless slug.to_s.match?(Definition::NAME)

        previous = dirs(name).last
        raise UnknownEvalError.new(name, Eval.load!.keys) unless previous

        # Always after the newest one, even when made within the same second.
        stamp = [now.utc.strftime('%Y%m%d%H%M%S').to_i, File.basename(previous).to_i + 1].max
        dir = Eval.path(name, "#{stamp}_#{slug}")
        FileUtils.mkdir_p(dir)
        COPIED.each do |file|
          FileUtils.cp(File.join(previous, file), dir) if File.exist?(File.join(previous, file))
        end
        dir
      end

      # What changed from the checkpoint before `dir`, row by row: ids added, removed, and changed
      # (with the keys that changed), then eval.rb and labels.jsonl. Empty without a predecessor.
      def diff(dir)
        name = File.basename(File.dirname(dir))
        all = dirs(name)
        index = all.index(dir)
        return [] unless index&.positive?

        previous = all[index - 1]
        old_rows = rows(previous)
        new_rows = rows(dir)
        lines = (new_rows.keys - old_rows.keys).map { |id| "+ #{id}" } +
                (old_rows.keys - new_rows.keys).map { |id| "- #{id}" }
        (new_rows.keys & old_rows.keys).each do |id|
          keys = (old_rows[id].keys | new_rows[id].keys).reject { |key| old_rows[id][key] == new_rows[id][key] }
          lines << "~ #{id}: #{keys.join(', ')}" if keys.any?
        end
        lines << 'eval.rb changed' if read(previous, 'eval.rb') != read(dir, 'eval.rb')
        lines << labels_line(previous, dir)
        title = "#{name}: #{File.basename(previous)} -> #{File.basename(dir)}"
        lines.compact.empty? ? ["#{title}: no changes yet"] : ["#{title}:", *lines.compact.map { |l| "  #{l}" }]
      end

      def rows(dir)
        Store.read_jsonl(File.join(dir, 'cases.jsonl')).to_h { |row| [row['id'], row] }
      end

      def read(dir, file)
        path = File.join(dir, file)
        File.exist?(path) ? File.read(path) : nil
      end

      def labels_line(previous, dir)
        old_lines = read(previous, 'labels.jsonl').to_s.lines
        new_lines = read(dir, 'labels.jsonl').to_s.lines
        added = (new_lines - old_lines).size
        removed = (old_lines - new_lines).size
        "labels.jsonl: #{added} added, #{removed} removed" if (added + removed).positive?
      end
    end
  end
end
