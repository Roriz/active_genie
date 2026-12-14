# frozen_string_literal: true

require 'json'
require 'net/http'

require_relative 'base_provider'
require_relative 'usage_logger'
require_relative 'tool_arguments'

module ActiveGenie
  module Providers
    # Base provider for any OpenAI Chat Completions-compatible HTTP API (`/chat/completions`).
    # Subclasses typically only override `LABEL`, `provider_name`, and optionally `url`, `headers`,
    # or `allow_json_fallback?`. Custom providers added via `config.providers.add` use this class directly.
    class OpenaiCompatibleProvider < BaseProvider
      LABEL = 'OpenAI-compatible'
      USAGE_KEYS = { input: 'prompt_tokens', output: 'completion_tokens', total: 'total_tokens' }.freeze

      # Models that reject a forced tool_choice (e.g. reasoning models, some OpenRouter / local backends)
      # name tool_choice in the 400 error body; fall back to 'auto' once.
      TOOL_CHOICE_CONFLICT_HINTS = [
        'does not support this tool_choice',
        'tool_choice',
        'forced tool'
      ].freeze

      # Small local models or servers that don't support function tools at all fail with 400/404/422.
      JSON_FALLBACK_STATUSES = [400, 404, 422].freeze

      def initialize(config, provider_name: nil)
        super(config)
        @provider_name = provider_name&.to_sym
      end

      def function_calling(messages, function, **_options)
        payload = build_payload(messages, function)
        response = dispatch_request(payload, messages, function)

        if response.nil? || response.empty?
          raise provider_error(InvalidResponseError, detail: "no tool arguments: #{response.inspect}")
        end

        ActiveGenie.logger.call({ code: :function_calling, fine_tune: true, payload:, response: }, config: @config)

        response
      end

      private

      def build_payload(messages, function)
        {
          messages:,
          tools: [{ type: 'function', function: }],
          tool_choice: { type: 'function', function: { name: function[:name] } },
          stream: false,
          model:,
          temperature: @config.llm.temperature
        }
      end

      def dispatch_request(payload, messages, function)
        request_allowing_tool_choice_fallback(payload, function)
      rescue ProviderUnknownError => e
        raise unless allow_json_fallback? && JSON_FALLBACK_STATUSES.any? { |s| e.message.include?("HTTP #{s}") }

        request_json_fallback(messages, function)
      rescue InvalidResponseError
        raise unless allow_json_fallback?

        request_json_fallback(messages, function)
      end

      def request_allowing_tool_choice_fallback(payload, function)
        retry_with_backoff { request(payload, function) }
      rescue ProviderUnknownError => e
        msg = e.message.downcase
        raise if payload[:tool_choice] == 'auto' || TOOL_CHOICE_CONFLICT_HINTS.none? { |h| msg.include?(h) }

        payload[:tool_choice] = 'auto'
        retry_with_backoff { request(payload, function) }
      end

      def request_json_fallback(messages, function)
        payload = {
          messages: messages + [json_schema_instruction(function)],
          response_format: { type: 'json_object' },
          stream: false,
          model:,
          temperature: @config.llm.temperature
        }
        retry_with_backoff { request(payload, function) }
      end

      def request(payload, function)
        response = post(url, payload, headers:)
        return nil if response.nil?

        UsageLogger.call(response['usage'], keys: USAGE_KEYS, model:, config: @config)
        parse_arguments(response, function)
      end

      def parse_arguments(response, function)
        choice = response.dig('choices', 0) || {}
        message = choice['message'] || {}
        raise_if_unusable(choice, message)

        raw = extract_body(message)
        parsed = ToolArguments.parse(raw, function)
        return parsed if parsed

        raise provider_error(InvalidResponseError, detail: "tool arguments that are not a JSON object: #{raw[0, 200]}")
      end

      def raise_if_unusable(choice, message)
        declined = message['refusal']
        raise provider_error(RefusalError, detail: declined) unless declined.to_s.empty?
        if choice['finish_reason'] == 'content_filter'
          raise provider_error(RefusalError, detail: 'its content filter blocked the answer (content_filter)')
        end
        return unless choice['finish_reason'] == 'length'

        raise provider_error(TruncatedResponseError, detail: 'finish_reason: length')
      end

      def extract_body(message)
        arguments = message.dig('tool_calls', 0, 'function', 'arguments')
        (arguments.to_s.strip.empty? ? message['content'] : arguments).to_s.strip
      end

      def json_schema_instruction(function)
        schema_json = JSON.pretty_generate(function[:parameters])
        { role: 'user',
          content: 'Respond with ONLY a raw JSON object (no markdown fences or commentary) ' \
                   "matching this JSON schema:\n#{schema_json}" }
      end

      def allow_json_fallback? = false
      def extra_headers = {}
      def model = @config.llm.model
      def url = "#{provider_config.api_url.chomp('/')}/chat/completions"

      def headers
        auth = provider_config.api_key
        base = { 'Content-Type' => 'application/json' }
        base['Authorization'] = "Bearer #{auth}" unless auth.to_s.empty?
        base.merge(extra_headers).compact
      end

      def provider_label
        instance_of?(OpenaiCompatibleProvider) && @provider_name ? @provider_name.to_s : self.class::LABEL
      end

      def provider_name
        @provider_name || raise(NotImplementedError, "#{self.class} must define provider_name")
      end

      def provider_config = @config.providers.all.fetch(provider_name)
    end
  end
end
