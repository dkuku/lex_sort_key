defmodule FractionalIndexingTest do
  use ExUnit.Case
  doctest FractionalIndexing

  @base62 "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

  # ---------------------------------------------------------------------------
  # Fractional Index Encoding Tests
  # ---------------------------------------------------------------------------

  describe "midpoint/3" do
    test "calculates midpoints correctly" do
      encoding = "0123456789"

      # Tests from the fractional key midpoint strategy at:
      # https://observablehq.com/@dgreensp/implementing-fractional-indexing
      # Test results changed slightly because of the difference in rounding behavior
      # between gleam/elixir (round down) and original implementation in javascript (round up)
      ok_tests = [
        {"", "", "5"},
        {"5", "", "7"},
        {"9", "", "95"},
        {"95", "", "97"},
        {"98", "", "99"},
        {"99", "", "995"},
        {"1", "2", "15"},
        {"001", "001002", "001001"},
        {"001", "001001", "0010005"},
        {"", "5", "2"},
        {"", "3", "1"},
        {"", "2", "1"},
        {"", "1", "05"},
        {"05", "1", "07"},
        {"", "05", "02"},
        {"", "03", "01"},
        {"", "02", "01"},
        {"", "01", "005"},
        {"499", "5", "4995"}
      ]

      for {a, b, expected} <- ok_tests do
        a_opt = if a == "", do: nil, else: a
        b_opt = if b == "", do: nil, else: b
        assert FractionalIndexing.midpoint(a_opt, b_opt, encoding) == expected
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Variable Integer Encoding Tests
  # ---------------------------------------------------------------------------

  describe "increment_integer/2 and decrement_integer/2" do
    test "increment and decrement are inverse operations" do
      tests = [
        {"a0", "a1"},
        {"a1", "a2"},
        {"az", "b00"},
        {"b0z", "b10"},
        {"b1z", "b20"},
        {"bzz", "c000"},
        {"Zy", "Zz"},
        {"Zz", "a0"},
        {"Yzy", "Yzz"},
        {"Yzz", "Z0"},
        {"Xyzz", "Xz00"},
        {"Xz00", "Xz01"},
        {"Xzzz", "Y00"},
        {"dABzz", "dAC00"}
      ]

      # Increment tests
      for {input, expected} <- tests do
        assert FractionalIndexing.increment_integer(input, @base62) == expected
      end

      # Overflow returns nil
      assert FractionalIndexing.increment_integer("zzzzzzzzzzzzzzzzzzzzzzzzzzz", @base62) == nil

      # Decrement tests
      for {expected, input} <- tests do
        assert FractionalIndexing.decrement_integer(input, @base62) == expected
      end

      # Underflow returns nil
      assert FractionalIndexing.decrement_integer("A00000000000000000000000000", @base62) == nil
    end
  end

  describe "generate_key_between/3" do
    test "generates correct keys for various inputs" do
      tests = [
        {"", "", "a0"},
        {"", "a0", "Zz"},
        {"a0", "a1", "a0V"},
        {"a0", "", "a1"},
        {"Zz", "a0", "ZzV"},
        {"Zz", "a1", "a0"},
        {"", "Y00", "Xzzz"},
        {"bzz", "", "c000"},
        {"a0", "a0V", "a0F"},
        {"a0", "a0G", "a08"},
        {"b125", "b129", "b127"},
        {"a0", "a1V", "a1"},
        {"Zz", "a01", "a0"},
        {"", "a0V", "a0"},
        {"", "b999", "b99"},
        {"", "A000000000000000000000000001", "A000000000000000000000000000V"},
        {"zzzzzzzzzzzzzzzzzzzzzzzzzzy", "", "zzzzzzzzzzzzzzzzzzzzzzzzzzz"},
        {"zzzzzzzzzzzzzzzzzzzzzzzzzzz", "", "zzzzzzzzzzzzzzzzzzzzzzzzzzzV"}
      ]

      for {a, b, expected} <- tests do
        a_opt = if a == "", do: nil, else: a
        b_opt = if b == "", do: nil, else: b
        assert FractionalIndexing.generate_key_between(a_opt, b_opt, @base62) == {:ok, expected}
      end
    end

    test "returns errors for invalid inputs" do
      errors = [
        {"a00", ""},
        {"a00", "a1"},
        {"0", "1"},
        {"a1", "a0"},
        {"", "A00000000000000000000000000"}
      ]

      for {a, b} <- errors do
        a_opt = if a == "", do: nil, else: a
        b_opt = if b == "", do: nil, else: b

        result = FractionalIndexing.generate_key_between(a_opt, b_opt, @base62)
        assert match?({:error, _}, result), "Expected error for #{inspect({a, b})}, got #{inspect(result)}"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Key Sorting Tests
  # ---------------------------------------------------------------------------

  describe "key sorting" do
    test "1000 consecutive keys sort lexicographically" do
      {keys, _} =
        Enum.reduce(1..1000, {[], FractionalIndexing.first()}, fn _, {acc, prev} ->
          {:ok, next} = FractionalIndexing.key_after(prev)
          {acc ++ [next], next}
        end)

      sorted = Enum.sort(keys)
      assert keys == sorted
    end
  end

  # ---------------------------------------------------------------------------
  # Public API Tests
  # ---------------------------------------------------------------------------

  describe "first/0" do
    test "returns the zero key" do
      assert FractionalIndexing.first() == "a0"
    end
  end

  describe "key_after/1" do
    test "generates a key after the given key" do
      assert FractionalIndexing.key_after("a0") == {:ok, "a1"}
      assert FractionalIndexing.key_after("a1") == {:ok, "a2"}
    end
  end

  describe "key_before/1" do
    test "generates a key before the given key" do
      assert FractionalIndexing.key_before("a1") == {:ok, "a0"}
      assert FractionalIndexing.key_before("a2") == {:ok, "a1"}
    end
  end

  describe "between/2" do
    test "generates a key between two keys" do
      assert FractionalIndexing.between("a0", "a1") == {:ok, "a0V"}
      assert FractionalIndexing.between("a0", "a2") == {:ok, "a1"}
    end

    test "returns error when keys are in wrong order" do
      assert FractionalIndexing.between("a1", "a0") == {:error, :wrong_order}
    end

    test "returns error for invalid keys" do
      assert FractionalIndexing.between("invalid!", "a1") == {:error, :invalid}
    end
  end

  describe "n_first/1" do
    test "generates N consecutive keys starting from a0" do
      expected = ["a0", "a1", "a2", "a3"]
      assert FractionalIndexing.n_first(4) == expected
    end
  end

  describe "n_after/2" do
    test "generates N keys after the given key" do
      assert FractionalIndexing.n_after("a0", 3) == {:ok, ["a1", "a2", "a3"]}
    end
  end

  describe "n_before/2" do
    test "generates N keys before the given key" do
      {:ok, keys} = FractionalIndexing.n_before("a2", 2)
      assert length(keys) == 2
      assert Enum.all?(keys, fn k -> k < "a2" end)
    end
  end

  describe "n_between/3" do
    test "generates N keys between two keys" do
      expected = ["a0V", "a0k", "a0s"]
      assert FractionalIndexing.n_between("a0", "a1", 3) == {:ok, expected}

      # Verify all keys are in order when combined with boundaries
      full = ["a0" | expected] ++ ["a1"]
      assert full == Enum.sort(full)
    end
  end

  # ---------------------------------------------------------------------------
  # Stress Tests
  # ---------------------------------------------------------------------------

  describe "stress test: insert 1000 items at second position" do
    test "inserting 1000 items at second position maintains order" do
      # Start with two items
      initial_keys = FractionalIndexing.n_first(2)
      assert initial_keys == ["a0", "a1"]

      # Insert 1000 items at the second position (between first and second key)
      {all_second_position_keys, _} =
        Enum.reduce(1..1000, {[], hd(initial_keys)}, fn _, {acc, prev_key} ->
          # Always insert between prev_key and the original second key "a1"
          {:ok, new_key} = FractionalIndexing.between(prev_key, "a1")
          {acc ++ [new_key], new_key}
        end)

      # Combine all keys: first key + all inserted keys + last key
      all_keys = [hd(initial_keys)] ++ all_second_position_keys ++ [List.last(initial_keys)]

      # Verify all keys sort correctly
      sorted = Enum.sort(all_keys)
      assert all_keys == sorted, "Keys should maintain insertion order when sorted"

      # Verify all keys are unique
      unique_keys = Enum.uniq(all_keys)
      assert length(unique_keys) == length(all_keys), "All keys should be unique"

      # Log key length statistics for reference
      max_length = all_keys |> Enum.map(&String.length/1) |> Enum.max()
      avg_length = all_keys |> Enum.map(&String.length/1) |> Enum.sum() |> div(length(all_keys))
      # After 1000 insertions at same position, keys grow logarithmically
      # This is expected behavior - each insertion adds ~1 char every ~62 insertions
      IO.puts("Max key length after 1000 insertions: #{max_length}, avg: #{avg_length}")
    end

    test "inserting 1000 items always at second position (worst case)" do
      # This is a worst-case scenario: always inserting between first key and the NEW second key
      # This tests deep nesting
      initial_keys = FractionalIndexing.n_first(2)
      first_key = hd(initial_keys)
      second_key = List.last(initial_keys)

      {all_keys, _} =
        Enum.reduce(1..1000, {[first_key, second_key], second_key}, fn _, {acc, current_second} ->
          # Insert between first and current second
          {:ok, new_key} = FractionalIndexing.between(first_key, current_second)
          # New key becomes the new second position
          new_acc = [first_key, new_key | tl(acc)]
          {new_acc, new_key}
        end)

      # Sort and verify order is maintained
      sorted = Enum.sort(all_keys)
      assert all_keys == sorted, "Keys should maintain correct order when sorted"

      # Verify uniqueness
      unique_keys = Enum.uniq(all_keys)
      assert length(unique_keys) == length(all_keys), "All keys should be unique"
    end
  end

  describe "integration" do
    test "keys sort lexicographically in correct order" do
      items = [1, 3]
      keys = FractionalIndexing.n_first(length(items))
      [key1, key2] = keys

      {:ok, key_between} = FractionalIndexing.between(key1, key2)
      all_keys = [key1, key_between, key2]

      sorted = Enum.sort(all_keys)
      assert sorted == [key1, key_between, key2]
    end
  end
end
