# frozen_string_literal: true

require_relative '../test_helper'

module ActiveGenie
  module Ranker
    class PlayerTest < Minitest::Test
      def test_initialization_with_string_keys
        params = { 'name' => 'Alice', 'content' => 'Alice is a writer', 'score' => 80 }
        player = Player.new(params)

        assert_equal 'Alice', player.name
        assert_equal 'Alice is a writer', player.content
        assert_equal 80, player.score
      end

      def test_initialization_with_symbol_keys
        params = { name: 'Bob', content: 'Bob is a designer', score: 90 }
        player = Player.new(params)

        assert_equal 'Bob', player.name
        assert_equal 'Bob is a designer', player.content
        assert_equal 90, player.score
      end

      def test_no_circular_reference_in_serialization
        params = { 'name' => 'Charlie', 'details' => 'A developer' }
        player = Player.new(params)

        hash = player.to_h

        assert_equal 'Charlie', hash[:name]
        assert_equal params.transform_keys(&:to_sym), hash[:content]

        assert_silent do
          JSON.generate(hash)
        end
      end

      def test_fallback_name_when_content_is_hash
        params = { 'details' => 'Something important' }
        player = Player.new(params)

        assert_match(/^\{:?details/, player.name)
        assert_operator player.name.length, :<=, Player::NAME_PREVIEW_LENGTH
      end

      def test_fallback_name_truncates_long_string_to_preview_length
        long_text = 'A' * 50
        player = Player.new(long_text)

        assert_equal 'A' * Player::NAME_PREVIEW_LENGTH, player.name
      end

      def test_fallback_name_handles_non_string_content
        player = Player.new(42)

        assert_equal 42, player.content
        assert_equal '42', player.name
      end

      def test_bracket_reads_whitelisted_attributes_only
        player = Player.new(id: 'p1', name: 'Alice', content: 'Writer', score: 85)

        assert_equal 'p1', player[:id]
        assert_equal 'Alice', player['name']
        assert_equal 85, player[:score]
        assert_equal 1035, player[:elo]
        assert_nil player[:unknown_key]
        assert_nil player[:object_id]
        assert_nil player[:win!]
        assert_equal 0, player.ffa_win_count
      end
    end
  end
end
