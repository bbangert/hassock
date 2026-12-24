defmodule Hassock.RegistriesTest do
  use ExUnit.Case, async: true

  alias Hassock.{
    Area,
    Connection,
    Device,
    EntityEntry,
    FakeHA,
    Fixtures,
    Floor,
    Label,
    Registries
  }

  describe "decoding recorded HA 2026.10 responses" do
    test "floors" do
      floors = Enum.map(Fixtures.registry(:floor), &Floor.from_map/1)
      assert [%Floor{floor_id: "floor_1", name: "Floor 1", level: nil, aliases: []} | _] = floors
      assert Enum.map(floors, & &1.level) == [nil, 1, 2]
    end

    test "areas" do
      areas = Enum.map(Fixtures.registry(:area), &Area.from_map/1)
      assert Enum.all?(areas, &match?(%Area{area_id: "area_" <> _, floor_id: "floor_" <> _}, &1))

      assert %Area{icon: "mdi:garage", temperature_entity_id: "sensor." <> _} =
               Enum.find(areas, & &1.icon)
    end

    test "devices" do
      devices = Enum.map(Fixtures.registry(:device), &Device.from_map/1)
      assert Enum.all?(devices, &is_binary(&1.id))
      assert Enum.any?(devices, &(&1.entry_type == "service"))
      assert Enum.any?(devices, &(&1.disabled_by == "user"))

      renamed = Enum.find(devices, & &1.name_by_user)
      assert Device.display_name(renamed) == renamed.name_by_user
      plain = Enum.find(devices, &is_nil(&1.name_by_user))
      assert Device.display_name(plain) == plain.name
    end

    test "entities" do
      entries = Enum.map(Fixtures.registry(:entity), &EntityEntry.from_map/1)
      assert Enum.all?(entries, &String.contains?(&1.entity_id, "."))

      assert Enum.map(entries, & &1.hidden_by) |> Enum.uniq() |> Enum.sort(:desc) ==
               ["user", "integration", nil]

      assert Enum.any?(entries, &(&1.disabled_by == "integration"))
      assert Enum.any?(entries, &(&1.entity_category == "diagnostic"))
      assert Enum.any?(entries, &(&1.entity_category == "config"))
      assert Enum.any?(entries, &(&1.icon == "mdi:light-recessed"))
      assert Enum.any?(entries, &(&1.categories != %{}))
    end

    test "labels" do
      assert [%Label{label_id: "label_1", color: "yellow", icon: "mdi:floor-lamp"}] =
               Enum.map(Fixtures.registry(:label), &Label.from_map/1)
    end

    test "missing keys decode to nil or empty, unknown keys are ignored" do
      assert %EntityEntry{entity_id: "light.x", labels: [], categories: %{}, hidden_by: nil} =
               EntityEntry.from_map(%{"entity_id" => "light.x", "brand_new_field" => 1})

      assert %Area{aliases: [], labels: []} = Area.from_map(%{"area_id" => "a"})
    end
  end

  describe "decoding HA 2026.12 responses" do
    setup do
      devices = Map.new(Fixtures.registry_2026_12(:device), &{&1["id"], Device.from_map(&1)})

      entries =
        Map.new(Fixtures.registry_2026_12(:entity), &{&1["entity_id"], EntityEntry.from_map(&1)})

      %{devices: devices, entries: entries}
    end

    test "child devices carry their parent and lack hardware fields", %{devices: devices} do
      assert %Device{
               parent_device_id: "device_parent",
               config_entry_id: "entry" <> _,
               next_name_part: "parent_device",
               manufacturer: nil,
               model: nil,
               via_device_id: nil,
               entry_type: nil
             } = devices["device_child"]

      assert %Device{parent_device_id: nil, next_name_part: "area", manufacturer: "Manu" <> _} =
               devices["device_parent"]
    end

    test "has_entity_name is nil when HA doesn't send it", %{entries: entries} do
      assert Enum.all?(Map.values(entries), &(&1.has_entity_name == nil))
      recorded = Enum.map(Fixtures.registry(:entity), &EntityEntry.from_map/1)

      assert recorded |> Enum.map(& &1.has_entity_name) |> Enum.uniq() |> Enum.sort() == [
               false,
               true
             ]
    end

    test "next_name_part says whose name puts an entity's name in context", %{entries: entries} do
      assert entries["sensor.own_area"].next_name_part == "area"
      assert entries["sensor.on_device"].next_name_part == "device"
      assert entries["sun.sun"].next_name_part == nil
    end

    test "effective_area_id/2 falls back to the device, then its parent", context do
      %{devices: devices, entries: entries} = context
      area = &Registries.effective_area_id(&1, fn id -> devices[id] end)

      assert area.(entries["sensor.own_area"]) == "area_3"
      assert area.(entries["sensor.on_device"]) == "area_1"
      assert area.(entries["switch.on_child"]) == "area_1"
      assert area.(entries["switch.on_child_with_area"]) == "area_2"
      assert area.(entries["sun.sun"]) == nil

      assert area.(devices["device_parent"]) == "area_1"
      assert area.(devices["device_child"]) == "area_1"
      assert area.(devices["device_child_area"]) == "area_2"
    end

    test "effective_area_id/2 is nil when a device or parent is unknown", context do
      %{devices: devices, entries: entries} = context
      none = fn _id -> nil end
      assert Registries.effective_area_id(entries["switch.on_child"], none) == nil
      assert Registries.effective_area_id(devices["device_child"], none) == nil
      without_parent = &Map.delete(devices, "device_parent")[&1]
      assert Registries.effective_area_id(entries["switch.on_child"], without_parent) == nil
    end
  end

  describe "list functions" do
    setup do
      ha = FakeHA.start()
      on_exit(fn -> FakeHA.stop(ha) end)
      {:ok, conn} = Connection.start_link(config: FakeHA.config(ha.port))
      assert_receive {:fake_ha, sock, :authenticated}, 2_000
      assert_receive {:hassock, ^conn, :connected}, 2_000
      %{conn: conn, sock: sock}
    end

    for {fun, kind, struct} <- [
          {:list_floors, :floor, Floor},
          {:list_areas, :area, Area},
          {:list_devices, :device, Device},
          {:list_entities, :entity, EntityEntry},
          {:list_labels, :label, Label}
        ] do
      test "#{fun}/2 sends config/#{kind}_registry/list and decodes", %{conn: conn, sock: sock} do
        kind = unquote(kind)
        task = Task.async(fn -> apply(Registries, unquote(fun), [conn]) end)
        type = "config/#{kind}_registry/list"
        assert_receive {:fake_ha, ^sock, %{"type" => ^type, "id" => id}}, 1_000
        FakeHA.result(sock, id, Fixtures.registry(kind))

        assert {:ok, [_ | _] = items} = Task.await(task)
        assert Enum.all?(items, &is_struct(&1, unquote(struct)))
        assert length(items) == length(Fixtures.registry(kind))
      end
    end

    test "a list with an item that isn't a map is reported", %{conn: conn, sock: sock} do
      task = Task.async(fn -> Registries.list_areas(conn) end)
      assert_receive {:fake_ha, ^sock, %{"id" => id}}, 1_000
      FakeHA.result(sock, id, [nil])
      assert Task.await(task) == {:error, {:unexpected_result, [nil]}}
    end

    test "an HA error is returned", %{conn: conn, sock: sock} do
      task = Task.async(fn -> Registries.list_floors(conn) end)
      assert_receive {:fake_ha, ^sock, %{"id" => id}}, 1_000
      FakeHA.error(sock, id, "unauthorized", "Unauthorized")
      assert {:error, %{"code" => "unauthorized"}} = Task.await(task)
    end
  end
end
