defmodule Kantele.World.RoomActions.Beijing.HgW.BodyTest do
  @moduledoc """
  R7 `d/beijing/hg_w.c::do_body`（verb `body`，皇宫偏殿回满状态）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.HgW.Body

  @room_id "beijing:hg_w"

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok
  end

  describe "注册表" do
    test "do_body 指向 Body" do
      assert RoomActionHandlers.lookup(@room_id, "do_body") == {:ok, {Body, :run}}
    end
  end

  describe "run/2" do
    test "其他房间 → :not_handled" do
      assert :not_handled = Body.run(conn(), params("city:kedian"))
    end

    test "回满 qi/jing/neili/jingli/food/water 并清条件，无输出" do
      character = character()
      conn = conn(character: character)

      result = Body.run(conn, params(@room_id))
      updated = applied(result)

      v = updated.meta.vitals
      assert v.max_qi == 200
      assert v.qi == 400
      assert v.max_jing == 180
      assert v.jing == 360
      assert v.neili == 500
      assert v.jingli == 90
      assert v.food >= Damage.max_food_capacity(character)
      assert v.food <= Damage.max_food_capacity(character) + 39
      assert v.water >= Damage.max_water_capacity(character)
      assert v.water <= Damage.max_water_capacity(character) + 39

      assert Map.get(result.session || %{}, "conditions") == nil
      assert output_text(result) == ""
    end
  end

  # ---- helpers ----

  defp character do
    %Kalevala.Character{
      id: "player:hg_w_body_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{str: 15},
        vitals: %Vitals{
          qi: 10,
          max_qi: 60,
          base_qi: 200,
          jing: 5,
          max_jing: 40,
          base_jing: 180,
          neili: 1,
          max_neili: 250,
          base_neili: 250,
          jingli: 1,
          max_jingli: 90,
          food: 0,
          water: 0
        }
      },
      inventory: []
    }
  end

  defp conn(opts \\ []) do
    %Conn{
      character: Keyword.get(opts, :character, character()),
      private: %Private{channel_changes: []},
      session: %{"conditions" => %{"poison" => 1}},
      output: []
    }
  end

  defp params(room_id), do: %{verb: "body", trailing: "", room_id: room_id}

  defp applied(conn), do: conn.private.update_character || conn.character

  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)
end
