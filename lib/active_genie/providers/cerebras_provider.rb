# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for Cerebras via its OpenAI-compatible Chat Completions API.
    class CerebrasProvider < OpenaiCompatibleProvider
      LABEL = 'Cerebras'

      private

      def provider_name
        :cerebras
      end
    end
  end
end
