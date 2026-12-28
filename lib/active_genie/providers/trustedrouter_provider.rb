# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    # Provider for TrustedRouter (https://api.trustedrouter.com/v1).
    class TrustedrouterProvider < OpenaiCompatibleProvider
      LABEL = 'TrustedRouter'

      private

      def provider_name
        :trustedrouter
      end

      def extra_headers
        { 'X-Title' => provider_config.app_title }
      end
    end
  end
end
