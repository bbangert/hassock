defmodule Hassock.EntityEntry do
  @moduledoc """
  An entry from Home Assistant's entity registry (`config/entity_registry/list`).

  This is registry metadata, not state: use `Hassock.EntityState` for the
  current value. HA's list doesn't include `device_class`; read it from the
  entity state's `"device_class"` attribute.

  An entity's effective area is its own `area_id`, or its device's when that
  is `nil`, or the parent device's when the device is a child without an area
  (`Hassock.Registries.effective_area_id/2` resolves this).

  `hidden_by`, `disabled_by` and `entity_category` (`"config"`,
  `"diagnostic"`) are what HA's auto-generated dashboards filter on; they are
  kept as HA's strings.

  ## Names

  `name` (set by the user) and `original_name` (set by the integration) are
  the entity's own name, which may not say what device it belongs to: HA
  2026.11 removed the device name from the start of user-set names, so
  `"Kitchen Lamp Power"` may now be `"Power"`. `next_name_part` says whose
  name puts it in context: `"device"`, `"area"` (the entity has its own area,
  so HA leaves the device's name out) or `nil` (HA 2026.10 and later). For a
  ready-made label, use the entity state's `"friendly_name"` attribute.

  `has_entity_name` is deprecated: HA 2026.11 stopped sending it, so it is
  `nil` there. Use `next_name_part` instead.
  """

  @type t :: %__MODULE__{
          entity_id: String.t(),
          id: String.t() | nil,
          name: String.t() | nil,
          original_name: String.t() | nil,
          has_entity_name: boolean | nil,
          next_name_part: String.t() | nil,
          device_id: String.t() | nil,
          area_id: String.t() | nil,
          platform: String.t() | nil,
          config_entry_id: String.t() | nil,
          entity_category: String.t() | nil,
          hidden_by: String.t() | nil,
          disabled_by: String.t() | nil,
          icon: String.t() | nil,
          labels: [String.t()],
          categories: %{String.t() => String.t()},
          translation_key: String.t() | nil
        }

  defstruct [
    :entity_id,
    :id,
    :name,
    :original_name,
    :has_entity_name,
    :next_name_part,
    :device_id,
    :area_id,
    :platform,
    :config_entry_id,
    :entity_category,
    :hidden_by,
    :disabled_by,
    :icon,
    :translation_key,
    labels: [],
    categories: %{}
  ]

  @doc "Build from an HA registry map. Unknown keys are ignored, missing keys are `nil`."
  @spec from_map(map) :: t
  def from_map(%{} = map) do
    %__MODULE__{
      entity_id: map["entity_id"],
      id: map["id"],
      name: map["name"],
      original_name: map["original_name"],
      has_entity_name: map["has_entity_name"],
      next_name_part: map["next_name_part"],
      device_id: map["device_id"],
      area_id: map["area_id"],
      platform: map["platform"],
      config_entry_id: map["config_entry_id"],
      entity_category: map["entity_category"],
      hidden_by: map["hidden_by"],
      disabled_by: map["disabled_by"],
      icon: map["icon"],
      labels: map["labels"] || [],
      categories: map["categories"] || %{},
      translation_key: map["translation_key"]
    }
  end
end
