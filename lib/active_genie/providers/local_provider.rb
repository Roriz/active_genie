# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for local OpenAI-compatible servers (Ollama, llama.cpp `llama-server`, LM Studio, vLLM).
    # Falls back to JSON-object structured output when a small local model rejects or omits tool calls.
    class LocalProvider < OpenaiCompatibleProvider
      LABEL = 'Local'

      private

      def provider_name
        :local
      end

      def allow_json_fallback?
        true
      end
    end
  end
end
