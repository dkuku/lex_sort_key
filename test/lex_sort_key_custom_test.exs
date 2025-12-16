defmodule LexSortKeyCustomTest do
  use ExUnit.Case

  # ---------------------------------------------------------------------------
  # Fractional Index Encoding Tests with custom encodings
  # ---------------------------------------------------------------------------

  describe "midpoint/3" do
    test "calculates midpoints correctly with base10 encoding" do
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
        assert LexSortKeyCustom.midpoint(a_opt, b_opt, encoding) == expected
      end
    end
  end
end
