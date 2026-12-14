# frozen_string_literal: true

require_relative 'openai_compatible_provider'

module ActiveGenie
  module Providers
    class DeepseekProvider < OpenaiCompatibleProvider
      LABEL = 'DeepSeek'

      private

      def provider_name
        :deepseek
      end
    end
  end
end
