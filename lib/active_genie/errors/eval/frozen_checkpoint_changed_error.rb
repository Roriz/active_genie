# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # A checkpoint with a saved baseline was edited: its baseline no longer ran on these files.
    class FrozenCheckpointChangedError < Error
      CODE = 'AG-E227'
      MESSAGE = 'evals/%<ref>s is frozen by its baseline, but %<files>s changed since the baseline was saved.'
      FIX = <<~FIX
        A baseline is only compared on the cases it ran on, so a frozen checkpoint never changes.
        Undo the change (`git checkout -- evals/%<ref>s`), then make a new checkpoint and edit that:

          rake active_genie:eval:checkpoint EVAL=%<name>s SLUG=what_changes

        It copies eval.rb, cases.jsonl, labels.jsonl and NOTICE.md into a new draft and reuses the
        cached outputs of every case that didn't change.
      FIX

      def initialize(ref, files)
        super(ref:, name: ref.to_s.split('/').first, files: files.join(', '))
      end
    end
  end
end
