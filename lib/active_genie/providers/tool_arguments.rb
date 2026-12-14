# frozen_string_literal: true

require 'json'

module ActiveGenie
  module Providers
    module ToolArguments
      module_function

      # Parses a JSON object from tool arguments or message content, stripping markdown code
      # fences and repairing unquoted bare string values once. Returns nil when parsing fails
      # or does not produce a JSON object.
      def parse(raw_text, function)
        body = strip_code_fences(raw_text.to_s.strip)
        parsed = parse_json_object(body) || parse_json_object(quote_bare_values(body))
        return nil unless parsed

        unwrap(parsed, function)
      end

      def strip_code_fences(text)
        return text unless text.start_with?('```')

        text.sub(/\A```(?:json)?\s*/i, '').sub(/\s*```\z/, '').strip
      end

      def parse_json_object(text)
        return nil if text.empty?

        parsed = JSON.parse(text)
        parsed if parsed.is_a?(Hash)
      rescue JSON::ParserError
        nil
      end

      def quote_bare_values(text)
        text.gsub(/"(\w+)":\s*([A-Za-z][^,}\n]+)/) do
          key = Regexp.last_match(1)
          val = Regexp.last_match(2).strip
          val_quoted = val.start_with?('"') ? val : "\"#{val.gsub('"', '\"')}\""
          "\"#{key}\": #{val_quoted}"
        end
      end

      # Some models wrap tool arguments as {"message": {...}}. Unwrap only that
      # shape, so a schema that defines its own `message` field comes back intact.
      def unwrap(arguments, function)
        return arguments unless arguments.is_a?(Hash) && arguments['message'].is_a?(Hash)

        properties = function&.dig(:parameters, :properties) || {}
        return arguments if properties.key?(:message) || properties.key?('message')

        arguments['message']
      end
    end
  end
end
