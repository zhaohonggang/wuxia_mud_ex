defmodule Kantele.NPC.LiandanTongziTest do
  @moduledoc """
  炼丹房小童 `ask_caiyao()` 五个别名 + `accept_object()` 链定向测试
  （对应 LPC `d/beijing/npc/liandan_tongzi.c:32-39, 44-111`）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.GiveEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.NPC.LiandanTongzi
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kalevala.World.Item.Instance

  @room "beijing:liandan_neiting"

  setup_all do
    item =
      Kantele.World.TestWorld.load().items
      |> Enum.find(&(&1.id == "beijing:caoyao"))

    if item, do: Items.put(item.id, item)
    :ok
  end

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-tongzi",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
        stats: %Stats{combat_exp: 100_000, potential: 100},
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp npc, do: %{id: "beijing:liandan_tongzi", name: "小童", room_id: @room}

  test "五个别名全部注册" do
    specs = LiandanTongzi.ask_specs()

    for keyword <- ~w(yaocai 草药 药 药材 采药) do
      assert is_map(specs[keyword]), "缺少 #{keyword}"
    end
  end

  test "caiyao=1 / 2 沿用 LPC 拒绝文案" do
    assert {:error, "叫你去采药，还呆在这干嘛！"} =
             LiandanTongzi.execute(asker(temp: %{caiyao: 1}), npc(), "采药")

    assert {:error, "药采来了？还不快给我！"} = LiandanTongzi.execute(asker(temp: %{caiyao: 2}), npc(), "采药")
  end

  test "liandan=2/3/4 与未打听炼药按 LPC 文案拒绝" do
    for {value, text} <- [
          {2, "药材已经准备好，可以去了。"},
          {3, "你不是在里面炼药吗？怎么出来了。"},
          {4, "还是先去复命吧。"},
          {9, "你又不炼药，要药材干什么？"},
          {nil, "你又不炼药，要药材干什么？"}
        ] do
      temp = if is_nil(value), do: %{}, else: %{liandan: value}
      assert {:error, ^text} = LiandanTongzi.execute(asker(temp: temp), npc(), "药材")
    end
  end

  test "liandan=1 放行：广播派活 + 置 caiyao=1" do
    assert {:ok, :silent, character} =
             LiandanTongzi.execute(asker(temp: %{liandan: 1}), npc(), "yaocai")

    assert PlayerMeta.get_temp(character.meta, :caiyao) == 1
  end

  test "交药：caiyao 未置位时拒绝" do
    player = asker()
    conn = GiveEvent.liandan_caiyao(build_conn(player), %{data: event_data(player)})
    updated = conn.private.update_character || conn.character

    assert PlayerMeta.get_temp(updated.meta, :liandan) == nil
  end

  test "交药：caiyao=1（尚未采到）时拒绝" do
    player = asker(temp: %{caiyao: 1})
    conn = GiveEvent.liandan_caiyao(build_conn(player), %{data: event_data(player)})
    updated = conn.private.update_character || conn.character

    assert PlayerMeta.get_temp(updated.meta, :caiyao) == 1
    assert PlayerMeta.get_temp(updated.meta, :liandan) == nil
  end

  test "交药：不知名草药命中后奖励经验/潜能并置 liandan=2" do
    instance = %Instance{id: "caoyao-1", item_id: "beijing:caoyao"}
    player = %{asker(temp: %{caiyao: 2}) | inventory: [instance]}

    conn = GiveEvent.liandan_caiyao(build_conn(player), %{data: event_data(player)})
    updated = conn.private.update_character || conn.character

    assert PlayerMeta.get_temp(updated.meta, :caiyao) == nil
    assert PlayerMeta.get_temp(updated.meta, :liandan) == 2
    assert updated.inventory == []
    assert updated.meta.stats.combat_exp > player.meta.stats.combat_exp
    assert updated.meta.stats.potential > player.meta.stats.potential
  end

  test "交药：非草药被拒，背包不消耗" do
    instance = %Instance{id: "other-1", item_id: "clone_lib:gold"}
    player = %{asker(temp: %{caiyao: 2}) | inventory: [instance]}

    conn =
      GiveEvent.liandan_caiyao(build_conn(player), %{
        data: event_data(player, "clone_lib:gold")
      })

    updated = conn.private.update_character || conn.character

    assert [%{id: "other-1"}] = updated.inventory
    assert PlayerMeta.get_temp(updated.meta, :liandan) == nil
  end

  defp event_data(player, item_id \\ "beijing:caoyao") do
    %{
      item_id: item_id,
      instance_id: "caoyao-1",
      from_id: player.id,
      room_id: @room
    }
  end
end
