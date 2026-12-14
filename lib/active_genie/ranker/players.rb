# frozen_string_literal: true

require_relative 'player'

module ActiveGenie
  module Ranker
    class Players
      include Enumerable

      def initialize(players)
        @players = if players.is_a?(Players)
                     players.players
                   else
                     build(players)
                   end
      end

      attr_reader :players

      def each(&)
        @players.each(&)
      end

      def size
        @players.size
      end
      alias length size

      def empty?
        @players.empty?
      end

      def [](index)
        @players[index]
      end

      def last(count = nil)
        count ? @players.last(count) : @players.last
      end

      def coefficient_of_variation
        mean = score_mean

        return 0 if mean.zero?

        variance = all_scores.map { |num| (num - mean)**2 }.sum / all_scores.size
        standard_deviation = Math.sqrt(variance)

        (standard_deviation / mean) * 100
      end

      def all_scores
        eligible.map(&:score).compact
      end

      def score_mean
        return 0 if all_scores.empty?

        all_scores.sum.to_f / all_scores.size
      end

      # Since eligible is sorted in descending order (best player first),
      # lower_tier represents the worst performing players at the end of the array.
      def calc_higher_tier
        eligible[(tier_size * -2)...(tier_size * -1)]
      end

      def calc_lower_tier
        eligible[(tier_size * -1)..]
      end

      def eligible
        sorted.reject(&:eliminated)
      end

      def eligible_size
        @players.reject(&:eliminated).size
      end

      def elo_eligible?
        eligible.size > 15
      end

      def sorted
        @players.sort_by { |p| [-p.sort_value, p.id] }
      end

      def to_json(*_args)
        @players.map(&:to_h).to_json
      end

      private

      def build(param_players)
        seen = Hash.new(0)
        param_players.map do |entry|
          player = entry.is_a?(Player) ? entry : Player.new(entry)
          count = (seen[player.id] += 1)
          next player if count == 1

          disambiguated = player.to_h.slice(:name, :content, :score, :elo, :ffa_win_count, :ffa_lose_count,
                                            :ffa_draw_count, :eliminated)
          Player.new(disambiguated.merge(id: "#{player.id}_#{count}"))
        end
      end

      # Returns the number of players to debate in each round
      # based on the eligible size, start fast and go slow until top 10
      # Example:
      #   - 50 eligible, tier_size: 15
      #   - 35 eligible, tier_size: 11
      #   - 24 eligible, tier_size: 10
      #   - 14 eligible, tier_size: 4
      #  4 rounds to reach top 10 with 50 players
      def tier_size
        size = (eligible_size / 3).ceil

        if eligible_size < 10 * 2
          (eligible_size / 2).ceil
        else
          size.clamp(10, eligible_size - 10)
        end
      end
    end
  end
end
