# frozen_string_literal: true

require_relative 'base_config'
require_relative 'providers/openai_config'
require_relative 'providers/google_config'
require_relative 'providers/anthropic_config'
require_relative 'providers/deepseek_config'
require_relative 'providers/openrouter_config'
require_relative 'providers/trustedrouter_config'
require_relative 'providers/local_config'
require_relative 'providers/azure_config'
require_relative 'providers/mistral_config'
require_relative 'providers/xai_config'
require_relative 'providers/groq_config'
require_relative 'providers/cerebras_config'
require_relative 'providers/bedrock_config'
require_relative 'providers/vertex_config'

module ActiveGenie
  module Config
    class ProvidersConfig < BaseConfig
      # Built-in providers ActiveGenie ships with, and their default config classes.
      # `add` can replace any built-in config or register a custom OpenAI-compatible provider.
      BUILT_IN = {
        openai: Providers::OpenaiConfig,
        google: Providers::GoogleConfig,
        anthropic: Providers::AnthropicConfig,
        deepseek: Providers::DeepseekConfig,
        openrouter: Providers::OpenrouterConfig,
        trustedrouter: Providers::TrustedrouterConfig,
        local: Providers::LocalConfig,
        azure: Providers::AzureConfig,
        mistral: Providers::MistralConfig,
        xai: Providers::XaiConfig,
        groq: Providers::GroqConfig,
        cerebras: Providers::CerebrasConfig,
        bedrock: Providers::BedrockConfig,
        vertex: Providers::VertexConfig
      }.freeze

      RESERVED_KEYS = %i[default].freeze

      # Every module call rebuilds its config from `to_h`, so a provider set to
      # nil there stays removed, and `config_class` keeps a replaced or custom config's class.
      def initialize(**args)
        @all = build_providers(args)
        super(**args.slice(*RESERVED_KEYS))
      end

      def default
        @default ||= normalize_name(ENV.fetch('PROVIDER_NAME', nil))
      end

      def default=(provider)
        @default = normalize_name(provider)
      end

      def all
        @all ||= {}
      end

      # Raises unless ActiveGenie can call the default: a known provider, still configured, and
      # usable (has an API key when required, and a URL). Never silently switches to another provider.
      def check_default!
        name = default&.to_sym
        return if name.nil?
        raise InvalidProviderError, name unless known_provider?(name)

        verify_usable_default!(name)
      end

      def valid
        valid_provider_keys = @all.keys.select { |k| @all[k].valid? }
        @all.slice(*valid_provider_keys)
      end

      # Replaces a built-in provider's config, or registers a custom named OpenAI-compatible
      # provider. Accepts a ProviderBase subclass, an instance, or keyword options
      # (`api_key:`, `api_url:`, `default_model:`).
      def add(name, provider_config = nil, **options)
        name = name.to_sym
        @all[name] = case provider_config
                     when Class then options.empty? ? provider_config.new : provider_config.new(**options)
                     when Hash then instantiate_provider(provider_config.merge(options), Providers::ProviderBase)
                     when nil then Providers::ProviderBase.new(**options)
                     else provider_config
                     end
        self
      end

      # Removes providers by name, so they are never chosen for a call.
      def remove(names)
        Array(names).each { |name| @all.delete(name.to_sym) }
        self
      end

      def provider_name_by_model(model)
        return nil if model.nil?

        valid.find { |_, config| config.valid_model?(model) || config.default_model == model }&.first
      end

      def method_missing(method_name, *args, &)
        @all[method_name] || super
      end

      def respond_to_missing?(method_name, include_private = false)
        @all.key?(method_name) || super
      end

      def to_h
        keys = BUILT_IN.keys | @all.keys
        providers = keys.to_h do |name|
          config = @all[name]
          [name, config&.to_h&.merge(config_class: config.class)]
        end

        super.merge(providers)
      end

      private

      def build_providers(args)
        built_in = BUILT_IN.each_with_object({}) do |(name, default_class), all|
          next if args.key?(name) && args[name].nil?

          all[name] = instantiate_provider(args.fetch(name, {}), default_class)
        end
        built_in.merge(custom_providers(args))
      end

      def custom_providers(args)
        args.each_with_object({}) do |(name, value), custom|
          next if BUILT_IN.key?(name) || RESERVED_KEYS.include?(name) || value.nil?

          custom[name] = instantiate_provider(value, Providers::ProviderBase)
        end
      end

      def verify_usable_default!(name)
        with_key = valid.keys
        raise DefaultProviderRemovedError.new(name, with_key) unless all.key?(name)
        return if callable_without_key?(all[name])

        raise ProviderWithoutApiKeyError.new(name, with_key) unless with_key.include?(name)
      end

      def known_provider?(name)
        BUILT_IN.key?(name) || all.key?(name)
      end

      def callable_without_key?(config)
        !config.requires_api_key? && !config.api_url.to_s.empty?
      end

      def instantiate_provider(value, default_class)
        return value unless value.is_a?(Hash)

        settings = value.dup
        (settings.delete(:config_class) || default_class).new(**settings)
      end

      def normalize_name(name)
        name.to_s.downcase.strip unless name.nil?
      end
    end
  end
end
