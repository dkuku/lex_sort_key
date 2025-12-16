defmodule FractionalIndexing do
  @moduledoc """
  This library implements fractional indexing outlined in these two blog posts:
    * [Real-time Editing of Ordered Sequences](https://www.figma.com/blog/realtime-editing-of-ordered-sequences/)
    * [Implementing Fractional Indexing](https://observablehq.com/@dgreensp/implementing-fractional-indexing)

  Fractional indexing is useful in maintaining an ordered sequence of keys where you want to insert keys at
  arbitrary locations in the list. The original Figma post above outlined a system used in their product to
  achieve eventual consistency using a decimal index. For example, in a list with keys `[0, 1]` you could add
  a new item between them with index `0.5`.

  Indexing using floats runs into precision issues and starts to yield very long keys. This library
  implements a system of variable length integer encoding followed by fractional indexing to keep keys short.
  Instead of sorting items by their numerical index, these keys sort lexicographically using the algorithm
  at the second link above.

  ## Example

      iex> # start with a list of items
      iex> items = [1, 3]
      iex>
      iex> # create some keys for them using the bulk API
      iex> keys = FractionalIndexing.n_first(length(items))
      iex>
      iex> zipped = Enum.zip(keys, items)
      [{"a0", 1}, {"a1", 3}]
      iex>
      iex> # now add an item between these two values
      iex> [key1, key2] = keys
      iex> {:ok, key_between} = FractionalIndexing.between(key1, key2)
      iex> zipped = [{key_between, 2} | zipped]
      iex>
      iex> # sort them using string comparison for the keys
      iex> Enum.sort(zipped, fn {a, _}, {b, _} -> a <= b end)
      [{"a0", 1}, {"a0V", 2}, {"a1", 3}]

  """

  @base62 "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
  @integer_zero "a0"
  @smallest_integer "A00000000000000000000000000"

  @upper_a_charcode ?A
  @upper_z_charcode ?Z
  @lower_a_charcode ?a
  @lower_z_charcode ?z

  @typedoc """
  Key generation is not guaranteed under all conditions. Billions of values are possible before exhausting
  the key space. Keys are encoded using a combination of variable length integer encoding and fractional indices.
  This means that you cannot generate a key starting from an arbitrary string.
  """
  @type key_error :: :wrong_order | :invalid

  @doc """
  Generate a key that will sort later than the given key.

  ## Examples

      iex> FractionalIndexing.key_after("a0")
      {:ok, "a1"}

  """
  @spec key_after(String.t()) :: {:ok, String.t()} | {:error, key_error()}
  def key_after(key) do
    generate_key_between(key, nil, @base62)
  end

  @doc """
  Generate a key that will sort before the given key.

  ## Examples

      iex> FractionalIndexing.key_before("a1")
      {:ok, "a0"}

  """
  @spec key_before(String.t()) :: {:ok, String.t()} | {:error, key_error()}
  def key_before(key) do
    generate_key_between(nil, key, @base62)
  end

  @doc """
  Generate a key that will sort between key1 and key2.

  ## Examples

      iex> FractionalIndexing.between("a0", "a1")
      {:ok, "a0V"}

  """
  @spec between(String.t(), String.t()) :: {:ok, String.t()} | {:error, key_error()}
  def between(key1, key2) do
    generate_key_between(key1, key2, @base62)
  end

  @doc """
  Return the first key, defined as the zero-key `a0`. This is useful when assigning a key to the first
  element of a list. Note that you cannot start a list of keys from any arbitrary string because the
  encoding of the key matters.

  ## Examples

      iex> FractionalIndexing.first()
      "a0"

  """
  @spec first() :: String.t()
  def first do
    {:ok, first_key} = generate_key_between(nil, nil, @base62)
    first_key
  end

  @doc """
  Generate N consecutive keys starting from the zero key `a0`.

  ## Examples

      iex> FractionalIndexing.n_first(3)
      ["a0", "a1", "a2"]

  """
  @spec n_first(non_neg_integer()) :: [String.t()]
  def n_first(n) do
    {:ok, start} = key_before(first())
    {:ok, keys} = n_between(start, "", n)
    keys
  end

  @doc """
  Generate N keys after the given key.

  ## Examples

      iex> FractionalIndexing.n_after("a0", 3)
      {:ok, ["a1", "a2", "a3"]}

  """
  @spec n_after(String.t(), non_neg_integer()) :: {:ok, [String.t()]} | {:error, key_error()}
  def n_after(key, n) do
    n_between(key, "", n)
  end

  @doc """
  Generate N keys before the given key.

  ## Examples

      iex> FractionalIndexing.n_before("a1", 2)
      {:ok, ["a0", "a0V"]}

  """
  @spec n_before(String.t(), non_neg_integer()) :: {:ok, [String.t()]} | {:error, key_error()}
  def n_before(key, n) do
    n_between("", key, n)
  end

  @doc """
  Generate N keys between key1 and key2.

  ## Examples

      iex> FractionalIndexing.n_between("a0", "a1", 3)
      {:ok, ["a0V", "a0k", "a0s"]}

  """
  @spec n_between(String.t(), String.t(), non_neg_integer()) ::
          {:ok, [String.t()]} | {:error, key_error()}
  def n_between(key1, key2, n) do
    result =
      Enum.reduce_while(0..(n - 1), {:ok, []}, fn _, {:ok, acc} ->
        case acc do
          [] ->
            case between(key1, key2) do
              {:ok, key} -> {:cont, {:ok, [key]}}
              {:error, _} = err -> {:halt, err}
            end

          keys ->
            last = List.last(keys)

            case between(last, key2) do
              {:ok, key} -> {:cont, {:ok, keys ++ [key]}}
              {:error, _} = err -> {:halt, err}
            end
        end
      end)

    result
  end

  # Generate the key using variable length integer encoding coupled with fractional index
  # Implements the algorithm at: https://observablehq.com/@dgreensp/implementing-fractional-indexing
  @doc false
  def generate_key_between(a, b, encoding) do
    a = normalize_key(a)
    b = normalize_key(b)

    with :ok <- check_keys(a, b, encoding) do
      case do_generate_key_between(a, b, encoding) do
        nil -> {:error, :invalid}
        key -> {:ok, key}
      end
    end
  end

  defp normalize_key(""), do: nil
  defp normalize_key(key), do: key

  defp check_keys(a, b, encoding) do
    checks =
      case {a, b} do
        {a, b} when is_binary(a) and is_binary(b) ->
          [encoding_ok(a <> b, encoding), order_key_ok(a), order_key_ok(b), order_ok(a, b)]

        {a, nil} when is_binary(a) ->
          [encoding_ok(a, encoding), order_key_ok(a)]

        {nil, b} when is_binary(b) ->
          [encoding_ok(b, encoding), order_key_ok(b)]

        {nil, nil} ->
          [:ok]
      end

    Enum.reduce_while(checks, :ok, fn
      :ok, _acc -> {:cont, :ok}
      {:error, _} = err, _acc -> {:halt, err}
    end)
  end

  defp do_generate_key_between(nil, nil, _encoding), do: @integer_zero

  defp do_generate_key_between(nil, b, encoding) when is_binary(b) do
    int_part = get_integer_part(b)
    frac_part = String.slice(b, String.length(int_part), String.length(b))

    if int_part == @smallest_integer do
      frac_opt = if frac_part == "", do: nil, else: frac_part
      int_part <> midpoint(nil, frac_opt, encoding)
    else
      if int_part < b do
        int_part
      else
        decrement_integer(int_part, encoding)
      end
    end
  end

  defp do_generate_key_between(a, nil, encoding) when is_binary(a) do
    int_part = get_integer_part(a)
    frac_part = String.slice(a, String.length(int_part), String.length(a))

    case increment_integer(int_part, encoding) do
      nil ->
        frac_opt = if frac_part == "", do: nil, else: frac_part
        int_part <> midpoint(frac_opt, nil, encoding)

      next ->
        next
    end
  end

  defp do_generate_key_between(a, b, encoding) when is_binary(a) and is_binary(b) do
    int_part_a = get_integer_part(a)
    frac_part_a = String.slice(a, String.length(int_part_a), String.length(a))
    int_part_b = get_integer_part(b)
    frac_part_b = String.slice(b, String.length(int_part_b), String.length(b))

    if int_part_a == int_part_b do
      frac_a_opt = if frac_part_a == "", do: nil, else: frac_part_a
      frac_b_opt = if frac_part_b == "", do: nil, else: frac_part_b
      int_part_a <> midpoint(frac_a_opt, frac_b_opt, encoding)
    else
      case increment_integer(int_part_a, encoding) do
        nil ->
          nil

        next_int_a ->
          if next_int_a < b do
            next_int_a
          else
            frac_a_opt = if frac_part_a == "", do: nil, else: frac_part_a
            int_part_a <> midpoint(frac_a_opt, nil, encoding)
          end
      end
    end
  end

  # -----------------------------------------------------------------------------------
  # VARIABLE LENGTH INTEGER ENCODING
  # -----------------------------------------------------------------------------------

  @doc false
  def increment_integer(i, encoding) do
    case validate_integer_ok(i) do
      nil -> nil
      ^i -> do_increment_integer(i, encoding)
    end
  end

  @doc false
  def decrement_integer(i, encoding) do
    case validate_integer_ok(i) do
      nil -> nil
      ^i -> do_decrement_integer(i, encoding)
    end
  end

  defp do_increment_integer(i, encoding) do
    lut = build_encoding_lookup(encoding)
    encoding_length = String.length(encoding)

    <<head::binary-size(1), rest::binary>> = i
    digits = String.graphemes(rest)

    {updated_reversed_digits, carry} =
      digits
      |> Enum.reverse()
      |> Enum.map_reduce(true, fn c, carry ->
        c_index = Map.fetch!(lut, c)
        c_next = c_index + 1

        case {carry, c_next} do
          {true, ^encoding_length} -> {"0", true}
          {true, index} -> {String.at(encoding, index), false}
          {false, _} -> {c, false}
        end
      end)

    new_digits = updated_reversed_digits |> Enum.reverse() |> Enum.join("")

    case {carry, head} do
      {true, "Z"} ->
        @integer_zero

      {true, "z"} ->
        nil

      {true, h} ->
        <<codepoint::utf8>> = h
        next_codepoint = codepoint + 1
        next_head = <<next_codepoint::utf8>>

        if next_codepoint > @lower_a_charcode do
          next_head <> new_digits <> "0"
        else
          pop_digits = String.slice(new_digits, 0, String.length(new_digits) - 1)
          next_head <> pop_digits
        end

      {false, _} ->
        head <> new_digits
    end
  end

  defp do_decrement_integer(i, encoding) do
    lut = build_encoding_lookup(encoding)
    last_encoding_char = String.at(encoding, -1)

    <<head::binary-size(1), rest::binary>> = i
    digits = String.graphemes(rest)

    {updated_reversed_digits, borrow} =
      digits
      |> Enum.reverse()
      |> Enum.map_reduce(true, fn c, borrow ->
        c_index = Map.fetch!(lut, c)
        c_next = c_index - 1

        case {borrow, c_next} do
          {true, -1} -> {last_encoding_char, true}
          {true, index} -> {String.at(encoding, index), false}
          {false, _} -> {c, false}
        end
      end)

    new_digits = updated_reversed_digits |> Enum.reverse() |> Enum.join("")

    case {borrow, head} do
      {true, "a"} ->
        "Z" <> last_encoding_char

      {true, "A"} ->
        nil

      {true, h} ->
        <<codepoint::utf8>> = h
        next_codepoint = codepoint - 1
        next_head = <<next_codepoint::utf8>>

        if next_codepoint < @upper_z_charcode do
          next_head <> new_digits <> last_encoding_char
        else
          pop_digits = String.slice(new_digits, 0, String.length(new_digits) - 1)
          next_head <> pop_digits
        end

      {false, _} ->
        head <> new_digits
    end
  end

  defp build_encoding_lookup(encoding) do
    encoding
    |> String.graphemes()
    |> Enum.with_index()
    |> Map.new()
  end

  defp get_integer_part(key) do
    first = String.at(key, 0)
    key_length = String.length(key)

    case get_integer_length(first) do
      nil -> nil
      len when len <= key_length -> String.slice(key, 0, len)
      _ -> nil
    end
  end

  defp get_integer_length(nil), do: nil

  defp get_integer_length(first) do
    <<codepoint::utf8>> = first

    cond do
      codepoint >= @upper_a_charcode and codepoint <= @upper_z_charcode ->
        @upper_z_charcode - codepoint + 2

      codepoint >= @lower_a_charcode and codepoint <= @lower_z_charcode ->
        codepoint - @lower_a_charcode + 2

      true ->
        nil
    end
  end

  defp validate_integer_ok(i) do
    expected_length =
      i
      |> String.at(0)
      |> get_integer_length()

    if expected_length == String.length(i) do
      i
    else
      nil
    end
  end

  # -----------------------------------------------------------------------------------
  # FRACTIONAL ENCODING
  # -----------------------------------------------------------------------------------

  @doc false
  def midpoint(a, b, encoding) do
    a = a || "0"
    b = b || ""

    case remove_common_prefix(a, b) do
      {nil, ^a, ^b} ->
        get_midpoint_between(a, b, encoding)

      {prefix, a_rem, b_rem} ->
        a_opt = if a_rem == "", do: nil, else: a_rem
        b_opt = if b_rem == "", do: nil, else: b_rem
        prefix <> midpoint(a_opt, b_opt, encoding)
    end
  end

  defp remove_common_prefix(a, b) do
    padded_a = String.pad_trailing(a, String.length(b), "0")
    a_chars = String.graphemes(padded_a)
    b_chars = String.graphemes(b)

    prefix =
      Enum.zip(a_chars, b_chars)
      |> Enum.reduce_while("", fn {a_char, b_char}, acc ->
        if a_char == b_char do
          {:cont, acc <> a_char}
        else
          {:halt, acc}
        end
      end)

    case prefix do
      "" ->
        {nil, a, b}

      prefix ->
        len = String.length(prefix)
        a_rem = String.slice(a, len, String.length(a))
        b_rem = String.slice(b, len, String.length(b))
        {prefix, a_rem, b_rem}
    end
  end

  defp get_midpoint_between(a, b, encoding) do
    lut = build_encoding_lookup(encoding)

    a_first = String.at(a, 0)
    index_a = Map.fetch!(lut, a_first)

    b_first = String.at(b, 0)
    index_b = Map.get(lut, b_first, String.length(encoding))

    index_midpt = div(index_a + index_b, 2)

    cond do
      index_midpt > index_a ->
        String.at(encoding, index_midpt)

      true ->
        case String.length(b) do
          len when len in [0, 1] ->
            a_rem = String.slice(a, 1, String.length(a))
            a_rem_opt = if a_rem == "", do: nil, else: a_rem
            a_first <> midpoint(a_rem_opt, nil, encoding)

          _ ->
            b_first
        end
    end
  end

  # -------------------------------------------------------------------------------
  # Error Checks
  # -------------------------------------------------------------------------------

  defp order_ok(a, b) do
    if a < b do
      :ok
    else
      {:error, :wrong_order}
    end
  end

  defp encoding_ok(s, encoding) do
    s
    |> String.graphemes()
    |> Enum.reduce_while(:ok, fn char, _acc ->
      if String.contains?(encoding, char) do
        {:cont, :ok}
      else
        {:halt, {:error, :invalid}}
      end
    end)
  end

  defp order_key_ok(key) do
    int_part = get_integer_part(key)

    fractional_part =
      case int_part do
        nil -> "0"
        int_key -> String.slice(key, String.length(int_key), String.length(key))
      end

    is_smallest_integer = key == @smallest_integer

    fractional_ends_in_zero =
      case fractional_part do
        "" -> false
        part -> String.at(part, -1) == "0"
      end

    all_ok = not is_smallest_integer and not fractional_ends_in_zero

    if all_ok do
      :ok
    else
      {:error, :invalid}
    end
  end
end
