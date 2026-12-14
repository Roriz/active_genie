# frozen_string_literal: true

require 'json'
require 'uri'
require_relative 'base_provider'
require_relative 'aws_sigv4'
require_relative 'usage_logger'
require_relative 'tool_arguments'

module ActiveGenie
  module Providers
    # Provider for AWS Bedrock using the Converse API (`/model/{modelId}/converse`).
    # Authenticates with either a Bedrock API key (`Authorization: Bearer`) or IAM SigV4.
    class BedrockProvider < BaseProvider
      LABEL = 'AWS Bedrock'
      SERVICE = 'bedrock'
      USAGE_KEYS = { input: 'inputTokens', output: 'outputTokens', total: 'totalTokens' }.freeze
      BLOCKED_STOP_REASONS = %w[guardrail_intervened content_filtered].freeze

      def function_calling(messages, function, **_options)
        payload = build_payload(messages, function)
        response = request_allowing_tool_choice_fallback(payload)
        parsed = extract_result(response, function)

        ActiveGenie.logger.call(
          { code: :function_calling, fine_tune: true, payload:, parsed_response: parsed },
          config: @config
        )

        parsed
      end

      private

      def build_payload(messages, function)
        system_blocks, converse_messages = convert_messages(messages)
        payload = {
          messages: converse_messages,
          inferenceConfig: { temperature: @config.llm.temperature },
          toolConfig: build_tool_config(function)
        }
        payload[:system] = system_blocks unless system_blocks.empty?
        payload
      end

      def build_tool_config(function)
        {
          tools: [{
            toolSpec: {
              name: function[:name],
              description: function[:description] || function[:name],
              inputSchema: { json: function[:parameters] }
            }
          }],
          toolChoice: { tool: { name: function[:name] } }
        }
      end

      # Bedrock Converse requires alternating user/assistant turns, so consecutive messages with
      # the same role are merged into multiple content blocks under one turn.
      def convert_messages(messages)
        system_messages, chat_messages = messages.partition { |m| m[:role].to_s == 'system' }
        system_blocks = system_messages.map { |m| { text: m[:content] } }
        turns = chat_messages.each_with_object([]) do |msg, list|
          append_turn(list, msg[:role].to_s == 'assistant' ? 'assistant' : 'user', msg[:content])
        end
        [system_blocks, turns]
      end

      def append_turn(turns, role, content)
        if turns.last && turns.last[:role] == role
          turns.last[:content] << { text: content }
        else
          turns << { role:, content: [{ text: content }] }
        end
      end

      def request_allowing_tool_choice_fallback(payload)
        retry_with_backoff { request(payload) }
      rescue ProviderUnknownError => e
        msg = e.message.downcase
        raise if payload.dig(:toolConfig, :toolChoice)&.key?(:auto) || !msg.include?('toolchoice')

        payload[:toolConfig][:toolChoice] = { auto: {} }
        retry_with_backoff { request(payload) }
      end

      def request(payload)
        response = post(url, payload, headers: request_headers(payload))
        UsageLogger.call(response['usage'], keys: USAGE_KEYS, model:, config: @config) if response
        response
      end

      def extract_result(response, function)
        stop_reason = response&.dig('stopReason')
        raise_if_unusable(stop_reason)

        parsed = parse_blocks(Array(response&.dig('output', 'message', 'content')), function)
        return parsed if parsed

        raise provider_error(InvalidResponseError, detail: "no toolUse block (stopReason: #{stop_reason.inspect})")
      end

      def parse_blocks(blocks, function)
        tool_input = blocks.find { |b| b['toolUse'] }&.dig('toolUse', 'input')
        return ToolArguments.unwrap(tool_input, function) if tool_input.is_a?(Hash)

        text = blocks.filter_map { |b| b['text'] }.join("\n")
        ToolArguments.parse(text, function)
      end

      def raise_if_unusable(stop_reason)
        if BLOCKED_STOP_REASONS.include?(stop_reason)
          raise provider_error(RefusalError, detail: "stopReason: #{stop_reason}")
        end
        return unless stop_reason == 'max_tokens'

        raise provider_error(TruncatedResponseError, detail: 'stopReason: max_tokens')
      end

      def request_headers(payload)
        return bearer_headers unless provider_config.api_key.to_s.empty?

        AwsSigv4.sign(
          url:, body: payload.to_json, region: provider_config.region, service: SERVICE,
          credentials: {
            access_key_id: provider_config.access_key_id,
            secret_access_key: provider_config.secret_access_key,
            session_token: provider_config.session_token
          }
        )
      end

      def bearer_headers
        { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{provider_config.api_key}" }
      end

      def url
        "#{provider_config.api_url.chomp('/')}/model/#{URI.encode_uri_component(model.to_s)}/converse"
      end

      def model = @config.llm.model
      def provider_config = @config.providers.bedrock
    end
  end
end
