# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # EVAL=<name>/<checkpoint> pins a checkpoint the eval doesn't have.
    class UnknownCheckpointError < Error
      CODE = 'AG-E229'
      MESSAGE = 'The eval %<name>s has no checkpoint %<pin>s (checkpoints: %<known>s).'
      FIX = <<~FIX
        Pin one of those folders of evals/%<name>s/, by its name or its timestamp:
        EVAL=%<name>s/%<example>s. Or pass EVAL=%<name>s to run the newest one.
      FIX

      def initialize(name, pin, known)
        super(name:, pin: pin.to_s.inspect, known: known.join(', '), example: known.last.to_s[/\A\d+/] || '<timestamp>')
      end
    end
  end
end
