defmodule LexSortKeyComparisonTest do
  @moduledoc """
  Tests that verify LexSortKey and LexSortKeyCustom
  produce identical results when using the same base62 encoding.
  """
  use ExUnit.Case
  use ExUnitProperties

  @base62 "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

  # ---------------------------------------------------------------------------
  # Midpoint Comparison Tests
  # ---------------------------------------------------------------------------

  describe "midpoint comparison" do
    test "midpoint produces same results for various inputs" do
      test_cases = [
        {nil, nil},
        {"0", nil},
        {"V", nil},
        {"z", nil},
        {nil, "V"},
        {nil, "z"},
        {"0", "z"},
        {"0", "V"},
        {"V", "z"},
        {"a", "b"},
        {"abc", "abd"},
        {"000", "001"}
      ]

      for {a, b} <- test_cases do
        main_result = LexSortKey.midpoint(a, b)
        custom_result = LexSortKeyCustom.midpoint(a, b, @base62)

        assert main_result == custom_result,
               "midpoint(#{inspect(a)}, #{inspect(b)}) differs: main=#{inspect(main_result)}, custom=#{inspect(custom_result)}"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Integer Encoding Comparison Tests
  # ---------------------------------------------------------------------------

  describe "increment_integer comparison" do
    test "increment_integer produces same results" do
      test_cases = [
        "a0",
        "a1",
        "az",
        "b00",
        "bzz",
        "Zz",
        "Z0",
        "Y00",
        "Xzzz"
      ]

      for input <- test_cases do
        main_result = LexSortKey.increment_integer(input)
        custom_result = LexSortKeyCustom.increment_integer(input, @base62)

        assert main_result == custom_result,
               "increment_integer(#{inspect(input)}) differs: main=#{inspect(main_result)}, custom=#{inspect(custom_result)}"
      end
    end

    test "increment_integer overflow produces same result" do
      max_int = "zzzzzzzzzzzzzzzzzzzzzzzzzzz"
      assert LexSortKey.increment_integer(max_int) ==
               LexSortKeyCustom.increment_integer(max_int, @base62)
    end
  end

  describe "decrement_integer comparison" do
    test "decrement_integer produces same results" do
      test_cases = [
        "a1",
        "a2",
        "b00",
        "b10",
        "c000",
        "a0",
        "Z0",
        "Y00"
      ]

      for input <- test_cases do
        main_result = LexSortKey.decrement_integer(input)
        custom_result = LexSortKeyCustom.decrement_integer(input, @base62)

        assert main_result == custom_result,
               "decrement_integer(#{inspect(input)}) differs: main=#{inspect(main_result)}, custom=#{inspect(custom_result)}"
      end
    end

    test "decrement_integer underflow produces same result" do
      min_int = "A00000000000000000000000000"
      assert LexSortKey.decrement_integer(min_int) ==
               LexSortKeyCustom.decrement_integer(min_int, @base62)
    end
  end

  # ---------------------------------------------------------------------------
  # Generate Key Between Comparison Tests
  # ---------------------------------------------------------------------------

  describe "generate_key_between comparison" do
    test "generate_key_between produces same results for various inputs" do
      test_cases = [
        {nil, nil},
        {nil, "a0"},
        {"a0", nil},
        {"a0", "a1"},
        {"Zz", "a0"},
        {"Zz", "a1"},
        {nil, "Y00"},
        {"bzz", nil},
        {"a0", "a0V"},
        {"a0", "a0G"},
        {"b125", "b129"},
        {"a0", "a1V"},
        {"Zz", "a01"},
        {nil, "a0V"},
        {nil, "b999"}
      ]

      for {a, b} <- test_cases do
        main_result = LexSortKey.generate_key_between(a, b)
        custom_result = LexSortKeyCustom.generate_key_between(a, b, @base62)

        assert main_result == custom_result,
               "generate_key_between(#{inspect(a)}, #{inspect(b)}) differs: main=#{inspect(main_result)}, custom=#{inspect(custom_result)}"
      end
    end

    test "generate_key_between error cases produce same results" do
      error_cases = [
        {"a00", nil},
        {"a00", "a1"},
        {"0", "1"},
        {"a1", "a0"},
        {nil, "A00000000000000000000000000"}
      ]

      for {a, b} <- error_cases do
        main_result = LexSortKey.generate_key_between(a, b)
        custom_result = LexSortKeyCustom.generate_key_between(a, b, @base62)

        assert main_result == custom_result,
               "generate_key_between(#{inspect(a)}, #{inspect(b)}) error differs: main=#{inspect(main_result)}, custom=#{inspect(custom_result)}"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Property-Based Comparison Tests
  # ---------------------------------------------------------------------------

  describe "property-based comparison tests" do
    # Generator for valid keys using n_first
    defp valid_key_gen do
      gen all(n <- StreamData.integer(1..50)) do
        LexSortKey.n_first(n) |> Enum.random()
      end
    end

    property "increment_integer produces identical results" do
      check all(key <- valid_key_gen()) do
        main_result = LexSortKey.increment_integer(key)
        custom_result = LexSortKeyCustom.increment_integer(key, @base62)
        assert main_result == custom_result
      end
    end

    property "decrement_integer produces identical results" do
      check all(key <- valid_key_gen()) do
        main_result = LexSortKey.decrement_integer(key)
        custom_result = LexSortKeyCustom.decrement_integer(key, @base62)
        assert main_result == custom_result
      end
    end

    property "generate_key_between(key, nil) produces identical results" do
      check all(key <- valid_key_gen()) do
        main_result = LexSortKey.generate_key_between(key, nil)
        custom_result = LexSortKeyCustom.generate_key_between(key, nil, @base62)
        assert main_result == custom_result
      end
    end

    property "generate_key_between(nil, key) produces identical results" do
      check all(key <- valid_key_gen()) do
        main_result = LexSortKey.generate_key_between(nil, key)
        custom_result = LexSortKeyCustom.generate_key_between(nil, key, @base62)
        assert main_result == custom_result
      end
    end

    property "generate_key_between(key1, key2) produces identical results for ordered pairs" do
      check all(
              n <- StreamData.integer(2..30),
              i <- StreamData.integer(0..(n - 2))
            ) do
        keys = LexSortKey.n_first(n)
        key1 = Enum.at(keys, i)
        key2 = Enum.at(keys, i + 1)

        main_result = LexSortKey.generate_key_between(key1, key2)
        custom_result = LexSortKeyCustom.generate_key_between(key1, key2, @base62)
        assert main_result == custom_result
      end
    end

    property "midpoint produces identical results" do
      # Generate valid fractional parts (base62 characters)
      base62_chars = String.graphemes(@base62)
      base62_char = StreamData.member_of(base62_chars)

      frac_part =
        gen all(chars <- StreamData.list_of(base62_char, max_length: 5)) do
          Enum.join(chars)
        end

      check all(
              a <- frac_part,
              b <- frac_part
            ) do
        a_opt = if a == "", do: nil, else: a
        b_opt = if b == "", do: nil, else: b

        # Only compare when a < b or one is nil (valid midpoint inputs)
        if is_nil(a_opt) or is_nil(b_opt) or a_opt < b_opt do
          main_result = LexSortKey.midpoint(a_opt, b_opt)
          custom_result = LexSortKeyCustom.midpoint(a_opt, b_opt, @base62)
          assert main_result == custom_result
        end
      end
    end
  end
end
