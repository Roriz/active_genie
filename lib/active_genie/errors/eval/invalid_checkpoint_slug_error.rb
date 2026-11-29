# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # `rake active_genie:eval:checkpoint EVAL=name SLUG=slug` was given no slug, or one that isn't snake_case.
    class InvalidCheckpointSlugError < Error
      CODE = 'AG-E228'
      MESSAGE = 'A new checkpoint of %<eval>s needs a snake_case slug that says what changes, given %<slug>s.'
      FIX = <<~FIX
        Name the change, in lowercase letters, digits and underscores, starting with a letter:

          rake active_genie:eval:checkpoint EVAL=%<eval>s SLUG=%<suggestion>s

        The checkpoint folder is evals/%<eval>s/<timestamp>_<slug>/.
      FIX

      def initialize(eval_name, slug)
        suggestion = slug.to_s.strip.empty? ? 'more_cases' : Error.snake_case(slug)
        super(eval: eval_name, slug: slug.inspect, suggestion:)
      end
    end
  end
end
