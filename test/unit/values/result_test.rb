# frozen_string_literal: true

require_relative '../test_helper'

module ActiveGenie
  class ResultTest < Minitest::Test
    def test_exposes_data_reasoning_and_metadata
      result = Result.new(data: 85, reasoning: 'Strong evidence', metadata: { 'model' => 'gpt-5.6-luna' })

      assert_equal 85, result.data
      assert_equal 'Strong evidence', result.reasoning
      assert_equal({ 'model' => 'gpt-5.6-luna' }, result.metadata)
      refute_respond_to result, :explanation
    end

    def test_to_s_returns_data_as_string
      assert_equal '85', Result.new(data: 85, reasoning: 'Why', metadata: {}).to_s
      assert_equal 'Player A', Result.new(data: 'Player A', reasoning: 'Why', metadata: {}).to_s
    end

    def test_to_h_and_to_json
      result = Result.new(data: %w[a b], reasoning: 'Ranked', metadata: { count: 2 })

      assert_equal({ data: %w[a b], reasoning: 'Ranked', metadata: { count: 2 } }, result.to_h)
      assert_equal({ 'data' => %w[a b], 'reasoning' => 'Ranked', 'metadata' => { 'count' => 2 } },
                   JSON.parse(result.to_json))
    end

    def test_value_equality
      first = Result.new(data: 90, reasoning: 'Good', metadata: { a: 1 })
      same = Result.new(data: 90, reasoning: 'Good', metadata: { a: 1 })
      different = Result.new(data: 80, reasoning: 'Good', metadata: { a: 1 })

      assert_equal first, same
      refute_equal first, different
      refute_equal first, first.to_h
    end
  end
end
