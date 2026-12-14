# frozen_string_literal: true

require_relative '../test_helper'

module ActiveGenie
  module Ranker
    class PlayersTest < Minitest::Test
      def test_tier_calculations_with_correct_indexing
        players_data = (0..19).map do |i|
          { id: "player_#{i}", content: "Player #{i}", score: 100 - i }
        end

        players = Players.new(players_data)
        sorted = players.sorted

        assert_equal 'player_0', sorted.first.id
        assert_equal 'player_19', sorted.last.id

        lower_tier = players.calc_lower_tier

        assert_equal 10, lower_tier.size
        assert_equal 'player_10', lower_tier.first.id
        assert_equal 'player_19', lower_tier.last.id

        higher_tier = players.calc_higher_tier

        assert_equal 10, higher_tier.size
        assert_equal 'player_0', higher_tier.first.id
        assert_equal 'player_9', higher_tier.last.id
      end

      def test_sorted_deterministic_tie_breaker
        players_data = [
          { id: 'player_c', content: 'Player C', score: 50 },
          { id: 'player_a', content: 'Player A', score: 50 },
          { id: 'player_b', content: 'Player B', score: 50 }
        ]

        players = Players.new(players_data)
        sorted = players.sorted

        assert_equal %w[player_a player_b player_c], sorted.map(&:id)
      end

      def test_duplicate_items_receive_distinct_deterministic_ids
        players = Players.new(%w[apple apple apple banana])

        assert_equal 4, players.size
        assert_equal 4, players.map(&:id).uniq.size
        assert_equal "#{players[0].id}_2", players[1].id
        assert_equal "#{players[0].id}_3", players[2].id
        assert_equal %w[apple apple apple banana], players.map(&:content)
      end

      def test_enumerable_interface_without_forwarding_array_mutators
        players = Players.new(%w[alpha beta gamma])

        assert_kind_of Enumerable, players
        assert_equal 3, players.size
        assert_equal 3, players.length
        refute_empty players
        assert_equal 'alpha', players[0].content
        assert_equal 'gamma', players.last.content
        assert_equal %w[beta gamma], players.last(2).map(&:content)
        assert_equal %w[alpha beta gamma], players.map(&:content)
        assert_raises(NoMethodError) { players.push('delta') }
        refute_respond_to players, :push
      end
    end
  end
end
