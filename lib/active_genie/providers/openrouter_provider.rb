# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for OpenRouter (https://openrouter.ai/api/v1).
    class OpenrouterProvider < OpenaiCompatibleProvider
      LABEL = 'OpenRouter'

      private

      def provider_name
        :openrouter
      end

      def extra_headers
        {
          'HTTP-Referer' => provider_config.http_referer,
          'X-Title' => provider_config.app_title
        }.compact
      end
    end
  end
end
