defmodule LexSortKey.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/YOUR_USERNAME/lex_sort_key"

  def project do
    [
      app: :lex_sort_key,
      version: @version,
      elixir: "~> 1.12",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      docs: docs(),
      name: "LexSortKey",
      source_url: @source_url
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:styler, "~> 1.10", only: [:dev], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.39", only: :dev, runtime: false},
      {:stream_data, "~> 1.0", only: [:dev, :test]}
    ]
  end

  defp description do
    """
    Lexicographically sortable keys for ordered sequences.
    Implements fractional indexing for real-time collaborative editing,
    based on Figma's approach.
    """
  end

  defp package do
    [
      name: "lex_sort_key",
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url
      },
      files: ~w(lib .formatter.exs mix.exs README.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "LexSortKey",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: ["README.md"]
    ]
  end
end
