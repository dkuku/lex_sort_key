defmodule LexSortKeyTest do
  use ExUnit.Case
  use ExUnitProperties
  doctest LexSortKey

  @base62 "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

  # Helper to get max key length as integer
  defp max_key_length(keys) do
    keys |> Enum.map(&String.length/1) |> Enum.max() |> max(0)
  end

  # Helper to get avg key length as integer
  defp avg_key_length(keys) do
    lengths = Enum.map(keys, &String.length/1)
    div(Enum.sum(lengths), max(length(lengths), 1))
  end

  # Helper to compare integers (avoids type checker warnings)
  defp int_lte(a, b), do: a <= b
  defp int_lt(a, b), do: a < b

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
        assert LexSortKey.increment_integer(input, @base62) == expected
      end

      # Overflow returns nil
      assert LexSortKey.increment_integer("zzzzzzzzzzzzzzzzzzzzzzzzzzz", @base62) == nil

      # Decrement tests
      for {expected, input} <- tests do
        assert LexSortKey.decrement_integer(input, @base62) == expected
      end

      # Underflow returns nil
      assert LexSortKey.decrement_integer("A00000000000000000000000000", @base62) == nil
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
        assert LexSortKey.generate_key_between(a_opt, b_opt, @base62) == {:ok, expected}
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

        result = LexSortKey.generate_key_between(a_opt, b_opt, @base62)

        assert match?({:error, _}, result),
               "Expected error for #{inspect({a, b})}, got #{inspect(result)}"
      end
    end
  end

  # ---------------------------------------------------------------------------
  # Key Sorting Tests
  # ---------------------------------------------------------------------------

  describe "key sorting" do
    test "1000 consecutive keys sort lexicographically" do
      {keys, _} =
        Enum.reduce(1..1000, {[], LexSortKey.first()}, fn _, {acc, prev} ->
          {:ok, next} = LexSortKey.key_after(prev)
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
      assert LexSortKey.first() == "a0"
    end
  end

  describe "key_after/1" do
    test "generates a key after the given key" do
      assert LexSortKey.key_after("a0") == {:ok, "a1"}
      assert LexSortKey.key_after("a1") == {:ok, "a2"}
    end
  end

  describe "key_before/1" do
    test "generates a key before the given key" do
      assert LexSortKey.key_before("a1") == {:ok, "a0"}
      assert LexSortKey.key_before("a2") == {:ok, "a1"}
    end
  end

  describe "between/2" do
    test "generates a key between two keys" do
      assert LexSortKey.between("a0", "a1") == {:ok, "a0V"}
      assert LexSortKey.between("a0", "a2") == {:ok, "a1"}
    end

    test "returns error when keys are in wrong order" do
      assert LexSortKey.between("a1", "a0") == {:error, :wrong_order}
    end

    test "returns error for invalid keys" do
      assert LexSortKey.between("invalid!", "a1") == {:error, :invalid}
    end
  end

  describe "n_first/1" do
    test "generates N consecutive keys starting from a0" do
      expected = ["a0", "a1", "a2", "a3"]
      assert LexSortKey.n_first(4) == expected
    end
  end

  describe "n_after/2" do
    test "generates N keys after the given key" do
      assert LexSortKey.n_after("a0", 3) == {:ok, ["a1", "a2", "a3"]}
    end
  end

  describe "n_before/2" do
    test "generates N keys before the given key" do
      {:ok, keys} = LexSortKey.n_before("a2", 2)
      assert length(keys) == 2
      assert Enum.all?(keys, fn k -> k < "a2" end)
    end
  end

  describe "n_between/3" do
    test "generates N keys between two keys" do
      expected = ["a0V", "a0k", "a0s"]
      assert LexSortKey.n_between("a0", "a1", 3) == {:ok, expected}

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
      initial_keys = LexSortKey.n_first(2)
      assert initial_keys == ["a0", "a1"]

      # Insert 1000 items at the second position (between first and second key)
      {all_second_position_keys, _} =
        Enum.reduce(1..1000, {[], hd(initial_keys)}, fn _, {acc, prev_key} ->
          # Always insert between prev_key and the original second key "a1"
          {:ok, new_key} = LexSortKey.between(prev_key, "a1")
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
      max_length = max_key_length(all_keys)
      avg_length = avg_key_length(all_keys)
      # After 1000 insertions at same position, keys grow logarithmically
      # This is expected behavior - each insertion adds ~1 char every ~62 insertions
      IO.puts(
        "\n[Sequential] Max key length after 1000 insertions: #{max_length}, avg: #{avg_length}"
      )
    end

    test "inserting 1000 items always at second position (worst case)" do
      # This is a worst-case scenario: always inserting between first key and the NEW second key
      # This tests deep nesting
      initial_keys = LexSortKey.n_first(2)
      first_key = hd(initial_keys)
      second_key = List.last(initial_keys)

      {all_keys, _} =
        Enum.reduce(1..1000, {[first_key, second_key], second_key}, fn _, {acc, current_second} ->
          # Insert between first and current second
          {:ok, new_key} = LexSortKey.between(first_key, current_second)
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

      max_length = max_key_length(all_keys)
      avg_length = avg_key_length(all_keys)
      IO.puts("\n[Worst case - always at second] Max: #{max_length}, avg: #{avg_length}")
    end
  end

  # ---------------------------------------------------------------------------
  # Optimization Tests
  # ---------------------------------------------------------------------------

  describe "prepend_n/2 optimization" do
    test "prepending 1000 items keeps keys short" do
      {:ok, keys} = LexSortKey.prepend_n("a0", 1000)

      # Verify order
      sorted = Enum.sort(keys)
      assert keys == sorted

      # Verify uniqueness
      assert length(Enum.uniq(keys)) == length(keys)

      # Key length should stay very short (just integer part)
      max_length = max_key_length(keys)
      avg_length = avg_key_length(keys)

      IO.puts(
        "\n[prepend_n] Max key length after 1000 prepends: #{max_length}, avg: #{avg_length}"
      )

      # Keys should be very short - mostly 2-3 chars
      assert max_length <= 4, "Prepended keys should stay short, got max: #{max_length}"
    end
  end

  describe "n_between_distributed/3 optimization" do
    test "distributes 1000 keys more evenly than sequential" do
      # Compare distributed vs sequential approach
      {:ok, sequential_keys} = LexSortKey.n_between("a0", "a1", 1000)
      {:ok, distributed_keys} = LexSortKey.n_between_distributed("a0", "a1", 1000)

      # Both should maintain order
      assert sequential_keys == Enum.sort(sequential_keys)
      assert distributed_keys == Enum.sort(distributed_keys)

      # Both should be unique
      assert length(Enum.uniq(sequential_keys)) == 1000
      assert length(Enum.uniq(distributed_keys)) == 1000

      # Compare key lengths
      seq_max = max_key_length(sequential_keys)
      seq_avg = avg_key_length(sequential_keys)

      dist_max = max_key_length(distributed_keys)
      dist_avg = avg_key_length(distributed_keys)

      IO.puts("\n[n_between sequential]    Max: #{seq_max}, avg: #{seq_avg}")
      IO.puts("[n_between_distributed]   Max: #{dist_max}, avg: #{dist_avg}")

      # Distributed should have shorter or equal max length
      assert int_lte(dist_max, seq_max), "Distributed should not have longer max keys"
    end

    test "handles edge cases" do
      assert LexSortKey.n_between_distributed("a0", "a1", 0) == {:ok, []}
      assert LexSortKey.n_between_distributed("a0", "a1", 1) == {:ok, ["a0V"]}

      {:ok, keys} = LexSortKey.n_between_distributed("a0", "a1", 2)
      assert length(keys) == 2
      assert keys == Enum.sort(keys)
    end
  end

  describe "comparison: prepend strategies" do
    test "compare prepend_n vs repeated key_before" do
      # Using prepend_n (optimized)
      {:ok, prepend_keys} = LexSortKey.prepend_n("a0", 100)

      # Using repeated key_before (naive)
      {naive_keys, _} =
        Enum.reduce(1..100, {[], "a0"}, fn _, {acc, current} ->
          {:ok, new_key} = LexSortKey.key_before(current)
          {[new_key | acc], new_key}
        end)

      # Both should produce same keys
      assert prepend_keys == naive_keys

      max_len = max_key_length(prepend_keys)
      IO.puts("\n[Prepend comparison] Both produce same keys, max length: #{max_len}")
    end
  end

  describe "integration" do
    test "keys sort lexicographically in correct order" do
      items = [1, 3]
      keys = LexSortKey.n_first(length(items))
      [key1, key2] = keys

      {:ok, key_between} = LexSortKey.between(key1, key2)
      all_keys = [key1, key_between, key2]

      sorted = Enum.sort(all_keys)
      assert sorted == [key1, key_between, key2]
    end
  end

  # ---------------------------------------------------------------------------
  # Rebalance Tests
  # ---------------------------------------------------------------------------

  describe "rebalance/1" do
    test "rebalances empty list" do
      assert LexSortKey.rebalance([]) == {:ok, []}
    end

    test "rebalances single key" do
      {:ok, [new_key]} = LexSortKey.rebalance(["a0VVVVVVVVk"])
      assert new_key == "a0"
    end

    test "rebalances multiple keys to shorter versions" do
      # Simulate keys that have grown long after many insertions
      long_keys = ["a0", "a0VVVVVV", "a0VVVVVk", "a0VVVVk", "a0VVVk", "a1"]

      {:ok, short_keys} = LexSortKey.rebalance(long_keys)

      # Same count
      assert length(short_keys) == length(long_keys)

      # Still sorted
      assert short_keys == Enum.sort(short_keys)

      # All unique
      assert length(Enum.uniq(short_keys)) == length(short_keys)

      # Much shorter
      old_max = max_key_length(long_keys)
      new_max = max_key_length(short_keys)

      IO.puts("\n[Rebalance] Old max length: #{old_max}, New max length: #{new_max}")
      assert int_lte(new_max, old_max)
    end

    test "rebalances 1000 degraded keys back to short keys" do
      # Generate 1000 keys the worst way (sequential insertion at same spot)
      {long_keys, _} =
        Enum.reduce(1..1000, {["a0", "a1"], "a0"}, fn _, {acc, prev} ->
          {:ok, new_key} = LexSortKey.between(prev, "a1")
          {acc ++ [new_key], new_key}
        end)

      # Keys are now very long
      old_max = max_key_length(long_keys)
      old_avg = avg_key_length(long_keys)

      # Rebalance them
      sorted_keys = Enum.sort(long_keys)
      {:ok, short_keys} = LexSortKey.rebalance(sorted_keys)

      # Keys should be much shorter now
      new_max = max_key_length(short_keys)
      new_avg = avg_key_length(short_keys)

      IO.puts("\n[Rebalance 1000 keys]")
      IO.puts("  Before: max=#{old_max}, avg=#{old_avg}")
      IO.puts("  After:  max=#{new_max}, avg=#{new_avg}")

      # Verify correctness
      assert length(short_keys) == length(sorted_keys)
      assert short_keys == Enum.sort(short_keys)
      assert length(Enum.uniq(short_keys)) == length(short_keys)

      # Keys should be dramatically shorter
      assert int_lt(new_max, old_max), "Max should decrease: #{new_max} < #{old_max}"
      assert new_max <= 5, "Rebalanced keys should be very short, got max: #{new_max}"
    end

    test "returns error for unsorted keys" do
      assert LexSortKey.rebalance(["a1", "a0"]) == {:error, :wrong_order}
    end
  end

  describe "rebalance/2 with bounds" do
    test "rebalances with lower bound only" do
      long_keys = ["a5VVV", "a5VVk", "a5Vk"]
      {:ok, short_keys} = LexSortKey.rebalance(long_keys, lower_bound: "a5")

      assert length(short_keys) == 3
      assert short_keys == Enum.sort(short_keys)
      assert Enum.all?(short_keys, fn k -> k > "a5" end)
    end

    test "rebalances with upper bound only" do
      long_keys = ["a0VVV", "a0VVk", "a0Vk"]
      {:ok, short_keys} = LexSortKey.rebalance(long_keys, upper_bound: "a1")

      assert length(short_keys) == 3
      assert short_keys == Enum.sort(short_keys)
      assert Enum.all?(short_keys, fn k -> k < "a1" end)
    end

    test "rebalances with both bounds" do
      long_keys = ["a0VVV", "a0VVk", "a0Vk"]

      {:ok, short_keys} =
        LexSortKey.rebalance(long_keys, lower_bound: "a0", upper_bound: "a1")

      assert length(short_keys) == 3
      assert short_keys == Enum.sort(short_keys)
      assert Enum.all?(short_keys, fn k -> k > "a0" and k < "a1" end)
    end
  end

  describe "rebalance_range/2" do
    test "rebalances a range within a list" do
      # Keys with a degraded middle section
      keys = ["a0", "a0VVVVVV", "a0VVVVVk", "a0VVVVk", "a1"]

      # Rebalance only indices 1-3
      {:ok, new_keys} = LexSortKey.rebalance_range(keys, 1..3)

      # First and last should be unchanged
      assert hd(new_keys) == "a0"
      assert List.last(new_keys) == "a1"

      # Same length
      assert length(new_keys) == length(keys)

      # Still sorted
      assert new_keys == Enum.sort(new_keys)

      # Middle keys should be shorter
      middle_keys = Enum.slice(new_keys, 1..3)
      old_middle = Enum.slice(keys, 1..3)

      old_max = max_key_length(old_middle)
      new_max = max_key_length(middle_keys)

      IO.puts("\n[Rebalance range] Middle keys: old max=#{old_max}, new max=#{new_max}")
      assert int_lt(new_max, old_max)
    end

    test "rebalances range at beginning" do
      keys = ["a0VVVV", "a0VVVk", "a0VVk", "a5", "a6"]

      {:ok, new_keys} = LexSortKey.rebalance_range(keys, 0..2)

      # Last two unchanged
      assert Enum.at(new_keys, 3) == "a5"
      assert Enum.at(new_keys, 4) == "a6"

      # First three should be shorter and still < a5
      first_three = Enum.take(new_keys, 3)
      assert Enum.all?(first_three, fn k -> k < "a5" end)
      assert first_three == Enum.sort(first_three)
    end

    test "rebalances range at end" do
      keys = ["a0", "a1", "a5VVVV", "a5VVVk", "a5VVk"]

      {:ok, new_keys} = LexSortKey.rebalance_range(keys, 2..4)

      # First two unchanged
      assert Enum.at(new_keys, 0) == "a0"
      assert Enum.at(new_keys, 1) == "a1"

      # Last three should be shorter and still > a1
      last_three = Enum.drop(new_keys, 2)
      assert Enum.all?(last_three, fn k -> k > "a1" end)
      assert last_three == Enum.sort(last_three)
    end

    test "returns error for invalid range" do
      keys = ["a0", "a1", "a2"]

      assert LexSortKey.rebalance_range(keys, 5..6) == {:error, :invalid}
      assert LexSortKey.rebalance_range(keys, -1..1) == {:error, :invalid}
      assert LexSortKey.rebalance_range(keys, 2..1//-1) == {:error, :invalid}
    end
  end

  describe "full workflow: insert then rebalance" do
    test "insert 1000 at second position, then rebalance" do
      # Start with two items
      keys = LexSortKey.n_first(2)

      # Insert 1000 items at second position (worst case)
      {degraded_keys, _} =
        Enum.reduce(1..1000, {keys, hd(keys)}, fn _, {acc, prev} ->
          {:ok, new_key} = LexSortKey.between(prev, "a1")
          # Insert in sorted position
          new_acc = Enum.sort([new_key | acc])
          {new_acc, new_key}
        end)

      # Keys are degraded
      degraded_max = max_key_length(degraded_keys)

      # Rebalance
      {:ok, fresh_keys} = LexSortKey.rebalance(degraded_keys)

      fresh_max = max_key_length(fresh_keys)

      IO.puts("\n[Full workflow: 1000 inserts + rebalance]")
      IO.puts("  After inserts: max=#{degraded_max}")
      IO.puts("  After rebalance: max=#{fresh_max}")

      # Verify
      assert length(fresh_keys) == length(degraded_keys)
      assert fresh_keys == Enum.sort(fresh_keys)
      assert fresh_max <= 5
    end
  end

  # ---------------------------------------------------------------------------
  # Property-Based Tests
  # ---------------------------------------------------------------------------

  describe "property tests" do
    # Generator for n_first keys (always valid)
    defp n_first_key_gen(max_n) do
      gen all(n <- StreamData.integer(1..max_n)) do
        LexSortKey.n_first(n)
      end
    end

    property "key_after always produces a key that sorts after the original" do
      check all(keys <- n_first_key_gen(50)) do
        for key <- keys do
          {:ok, next_key} = LexSortKey.key_after(key)
          assert next_key > key, "key_after(#{key}) = #{next_key} should be > #{key}"
        end
      end
    end

    property "key_before always produces a key that sorts before the original" do
      check all(keys <- n_first_key_gen(50)) do
        # Skip the smallest possible keys to avoid underflow
        for key <- keys, key > "A1" do
          {:ok, prev_key} = LexSortKey.key_before(key)
          assert prev_key < key, "key_before(#{key}) = #{prev_key} should be < #{key}"
        end
      end
    end

    property "between always produces a key that sorts between the two inputs" do
      check all(
              n <- StreamData.integer(3..20),
              idx1 <- StreamData.integer(0..(n - 2)),
              idx2 <- StreamData.integer((idx1 + 1)..(n - 1))
            ) do
        keys = LexSortKey.n_first(n)
        key1 = Enum.at(keys, idx1)
        key2 = Enum.at(keys, idx2)

        {:ok, between_key} = LexSortKey.between(key1, key2)

        assert between_key > key1,
               "between(#{key1}, #{key2}) = #{between_key} should be > #{key1}"

        assert between_key < key2,
               "between(#{key1}, #{key2}) = #{between_key} should be < #{key2}"
      end
    end

    property "n_first always produces sorted, unique keys" do
      check all(n <- StreamData.integer(1..200)) do
        keys = LexSortKey.n_first(n)

        assert length(keys) == n
        assert keys == Enum.sort(keys), "n_first(#{n}) should produce sorted keys"
        assert length(Enum.uniq(keys)) == n, "n_first(#{n}) should produce unique keys"
      end
    end

    property "n_between produces keys that all sort between boundaries" do
      check all(
              n <- StreamData.integer(1..50),
              gap <- StreamData.integer(1..10)
            ) do
        keys = LexSortKey.n_first(gap + 2)
        lower = hd(keys)
        upper = List.last(keys)

        {:ok, between_keys} = LexSortKey.n_between(lower, upper, n)

        assert length(between_keys) == n

        for key <- between_keys do
          assert String.to_charlist(key) > String.to_charlist(lower),
                 "#{key} should be > #{lower}"

          assert String.to_charlist(key) < String.to_charlist(upper),
                 "#{key} should be < #{upper}"
        end

        assert between_keys == Enum.sort(between_keys)
        assert length(Enum.uniq(between_keys)) == n
      end
    end

    property "n_between_distributed produces keys that all sort between boundaries" do
      check all(
              n <- StreamData.integer(1..50),
              gap <- StreamData.integer(1..10)
            ) do
        keys = LexSortKey.n_first(gap + 2)
        lower = hd(keys)
        upper = List.last(keys)

        {:ok, between_keys} = LexSortKey.n_between_distributed(lower, upper, n)

        assert length(between_keys) == n

        for key <- between_keys do
          assert String.to_charlist(key) > String.to_charlist(lower),
                 "#{key} should be > #{lower}"

          assert String.to_charlist(key) < String.to_charlist(upper),
                 "#{key} should be < #{upper}"
        end

        assert between_keys == Enum.sort(between_keys)
        assert length(Enum.uniq(between_keys)) == n
      end
    end

    property "increment and decrement are inverse operations" do
      check all(keys <- n_first_key_gen(100)) do
        for key <- keys do
          case LexSortKey.increment_integer(key, @base62) do
            nil ->
              # Overflow case, skip
              :ok

            incremented ->
              decremented = LexSortKey.decrement_integer(incremented, @base62)

              assert decremented == key,
                     "decrement(increment(#{key})) = #{decremented}, expected #{key}"
          end
        end
      end
    end

    property "rebalance preserves count and order" do
      check all(n <- StreamData.integer(1..100)) do
        original_keys = LexSortKey.n_first(n)

        # Simulate some degradation by inserting between first two keys
        degraded_keys =
          if n >= 2 do
            {:ok, extra} = LexSortKey.n_between(hd(original_keys), Enum.at(original_keys, 1), 5)
            Enum.sort(original_keys ++ extra)
          else
            original_keys
          end

        {:ok, rebalanced} = LexSortKey.rebalance(degraded_keys)

        assert length(rebalanced) == length(degraded_keys)
        assert rebalanced == Enum.sort(rebalanced)
        assert length(Enum.uniq(rebalanced)) == length(rebalanced)
      end
    end

    property "prepend_n produces sorted keys all less than the original" do
      check all(
              start_idx <- StreamData.integer(10..50),
              n <- StreamData.integer(1..20)
            ) do
        keys = LexSortKey.n_first(start_idx + 1)
        start_key = List.last(keys)

        {:ok, prepended} = LexSortKey.prepend_n(start_key, n)

        assert length(prepended) == n
        assert prepended == Enum.sort(prepended)

        for key <- prepended do
          assert key < start_key, "#{key} should be < #{start_key}"
        end
      end
    end

    property "n_after produces sorted keys all greater than the original" do
      check all(
              start_idx <- StreamData.integer(0..50),
              n <- StreamData.integer(1..20)
            ) do
        keys = LexSortKey.n_first(start_idx + 1)
        start_key = List.last(keys)

        {:ok, after_keys} = LexSortKey.n_after(start_key, n)

        assert length(after_keys) == n
        assert after_keys == Enum.sort(after_keys)

        for key <- after_keys do
          assert key > start_key, "#{key} should be > #{start_key}"
        end
      end
    end
  end
end
