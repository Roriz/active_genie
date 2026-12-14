# frozen_string_literal: true

require_relative 'error'

module ActiveGenie
  module Eval
    # ActiveGenie::Eval.define ran from somewhere other than an evals/<name>/<checkpoint>/eval.rb that
    # load! reads.
    class DefineOutsideLoadError < Error
      CODE = 'AG-E203'
      MESSAGE = 'ActiveGenie::Eval.define(%<name>s) ran outside of an evals/<name>/<checkpoint>/eval.rb file.'
      FIX = <<~FIX
        Put the define block in a checkpoint of the eval, such as
        evals/%<folder>s/20260101000000_initial/eval.rb (`rake active_genie:eval:new EVAL=%<folder>s` writes
        one). The rake tasks load the newest evals/<name>/*/eval.rb of each eval through
        ActiveGenie::Eval.load!, so don't require or load that file yourself.
      FIX

      def initialize(name)
        super(name: name.to_s.inspect, folder: Error.snake_case(name))
      end
    end
  end
end
