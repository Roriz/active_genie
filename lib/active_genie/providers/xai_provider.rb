# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for xAI (Grok) via its OpenAI-compatible Chat Completions API.
    class XaiProvider < OpenaiCompatibleProvider
      LABEL = 'xAI'

      private

      def provider_name
        :xai
      end
    end
  end
end
