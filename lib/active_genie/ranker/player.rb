# frozen_string_literal: true

require 'digest'

module ActiveGenie
  module Ranker
    class Player
      BASE_ELO = 1000
      NAME_PREVIEW_LENGTH = 30
      ATTRIBUTES = %i[
        id name content
        score elo
        ffa_win_count ffa_lose_count ffa_draw_count
        eliminated ffa_score sort_value
      ].freeze

      def initialize(params)
        @params = if params.respond_to?(:transform_keys)
                    params.transform_keys(&:to_sym)
                  else
                    { content: params }
                  end
      end

      def content
        @content ||= @params.key?(:content) ? @params[:content] : @params
      end

      def name
        @name ||= @params[:name] ||
                  (content.is_a?(Hash) && content[:name]) ||
                  content.to_s[0, NAME_PREVIEW_LENGTH]
      end

      def id
        @id ||= @params[:id] || Digest::MD5.hexdigest(content.to_s)
      end

      def score
        @score ||= @params[:score]
      end

      def elo
        @elo = @elo || @params[:elo] || generate_elo_by_score
      end

      def ffa_win_count
        @ffa_win_count ||= @params[:ffa_win_count] || 0
      end

      def ffa_lose_count
        @ffa_lose_count ||= @params[:ffa_lose_count] || 0
      end

      def ffa_draw_count
        @ffa_draw_count ||= @params[:ffa_draw_count] || 0
      end

      def eliminated
        @eliminated ||= @params[:eliminated]
      end

      def score=(value)
        @score = value
        @elo = generate_elo_by_score
      end

      def elo=(value)
        @elo = value || BASE_ELO
      end

      attr_writer :eliminated

      def draw!
        @ffa_draw_count = ffa_draw_count + 1
      end

      def win!
        @ffa_win_count = ffa_win_count + 1
      end

      def lose!
        @ffa_lose_count = ffa_lose_count + 1
      end

      def ffa_score
        (ffa_win_count * 3) + ffa_draw_count
      end

      def sort_value
        (ffa_score * 1_000_000) + ((elo || 0) * 100) + (score || 0)
      end

      def [](key)
        attr_name = key.to_sym
        return unless ATTRIBUTES.include?(attr_name)

        public_send(attr_name)
      end

      def to_json(*_args)
        to_h.to_json
      end

      def to_h
        {
          id:, name:, content:,

          score:, elo:,
          ffa_win_count:, ffa_lose_count:, ffa_draw_count:,
          eliminated:, ffa_score:, sort_value:
        }
      end

      def to_s
        content.to_s
      end

      private

      def generate_elo_by_score
        return BASE_ELO if @score.nil?

        BASE_ELO + (@score - 50)
      end
    end
  end
end
