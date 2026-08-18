defmodule RuneMcp.MixProject do
  use Mix.Project

  def project do
    [
      app: :rune_mcp,
      version: "0.1.0",
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:stream_data, "~> 1.0", only: :test}
    ]
  end
end
