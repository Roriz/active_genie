# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for Groq via its OpenAI-compatible Chat Completions API.
    class GroqProvider < OpenaiCompatibleProvider
      LABEL = 'Groq'

      private

      def provider_name
        :groq
      end
    end
  end
end
