# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # evals/config.yml doesn't exist under the app root.
    class ConfigMissingError < Error
      CODE = 'AG-E201'
      MESSAGE = '%<path>s is missing, so there is no eval setup to read.'
      FIX = <<~FIX
        Start an eval from the app root: `rake active_genie:eval:new EVAL=ticket_router`. It writes
        evals/config.yml (every setting in it is optional), the guides and the eval's first checkpoint,
        and never overwrites a file.
      FIX

      def initialize(path)
        super(path:)
      end
    end
  end
end
