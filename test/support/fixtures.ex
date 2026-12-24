defmodule Hassock.Fixtures do
  @moduledoc """
  Registry responses, in `test/fixtures/registries/`. The top level was
  recorded from Home Assistant 2026.10 (names and ids scrubbed). `2026.12/`
  has device and entity lists written by hand from HA 2026.12.3's
  serializers, not recorded.
  """

  @dir Path.expand("../fixtures/registries", __DIR__)

  @doc "The raw `config/<kind>_registry/list` result for a registry kind."
  def registry(kind), do: read(@dir, kind)

  @doc "The same in HA 2026.12's format (`:device` and `:entity` only)."
  def registry_2026_12(kind), do: @dir |> Path.join("2026.12") |> read(kind)

  defp read(dir, kind) do
    dir |> Path.join("#{kind}_registry_list.json") |> File.read!() |> Jason.decode!()
  end
end
