# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for Mistral AI via its OpenAI-compatible Chat Completions API.
    class MistralProvider < OpenaiCompatibleProvider
      LABEL = 'Mistral'

      private

      def provider_name
        :mistral
      end
    end
  end
end
