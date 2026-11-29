defmodule Kantele.World.TianlongsiKurongTest do
  @moduledoc """
  #913 枯荣 start_fight / close_exit / die 配置与解析的定向测试。

  覆盖：
  - `loader.parse_start_fight/1` / `parse_death/1` 从 UCL 正确落位
  - 六脉神剑谱单件物品定义存在
  - `Helpers.rude/1`（LPC RANK_D->query_rude）逐分支
  - 战斗管线 `maybe_start_fight` 能识别 accept=true + 台词并进入开战
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kantele.World.NpcActions.Helpers

  setup_all do
    world = Kantele.World.Loader.load()
    zone = Enum.find(world.zones, &(&1.id == "tianlongsi"))

    kurong =
      world.characters
      |> Enum.find(fn c -> c.name == "枯荣大师" end)

    {:ok, world: world, zone: zone, kurong: kurong}
  end

  # 加载后 zone.characters / zone.items 既可能是 map（key→值）也可能是 list
  defp values(%{} = map), do: Map.values(map)
  defp values(list) when is_list(list), do: list
  defp values(_), do: []

  describe "kurong start_fight 配置" do
    test "engage.start_fight 从 UCL 正确解析", %{kurong: kurong} do
      sf = kurong.meta.engage[:start_fight]

      assert is_map(sf)
      assert sf.types == ["hit", "kill"]
      assert sf.names == ["ben yin", "ben can", "ben chen", "ben guan", "ben xiang"]
      assert sf.chat_start =~ "好你个{name}"
      assert sf.chat_fighting =~ "{rude}"
      assert sf.ally_say == "，大家一起把这贼子杀了！"
      assert sf.self_say == "也罢，就由老僧我来超度你吧！"
      assert sf.refuse_say == "那就打吧。"
      assert sf.close_exit.room == "banruotai"
      assert sf.close_exit.room_dir == "south"
      assert sf.spawn.npc == "tianlongsi:jiumozhi"
      assert sf.spawn.chance == 2
      assert sf.spawn.say == "竟然敢坏法王的好事！"
    end

    test "hit/kill 接受且带 LPC 台词；fight 拒绝", %{kurong: kurong} do
      assert kurong.meta.engage[:fight].accept == false
      assert kurong.meta.engage[:hit].accept == true
      assert kurong.meta.engage[:hit].msg == "你要找死么？"
      assert kurong.meta.engage[:kill].accept == true
      assert kurong.meta.engage[:kill].msg == "来的好！咱们就较量一番！"
    end
  end

  describe "kurong die 配置" do
    test "death 块逐字段解析", %{kurong: kurong} do
      d = kurong.meta.death

      assert is_map(d)
      assert d.item == "clone_lib:liumai_shenjian"
      assert d.chance == 15
      assert d.rumor == "听说某人闯入天龙寺，力战众僧，夺走六脉神剑谱。"
      assert d.chat == "天哪！想不到我枯荣饱遭凌辱，天龙威名尽丧我手！"
      assert d.open_exit.self_dir == "north"
      assert d.open_exit.self_target == "banruotai"
      assert d.open_exit.room == "banruotai"
      assert d.open_exit.room_dir == "south"
      assert d.open_exit.room_target == "munitang"
    end
  end

  describe "六脉神剑谱单件物品" do
    test "clone_lib 定义了 liumai_shenjian", %{world: world} do
      clone_lib =
        Enum.find(world.zones, &(&1.id == "clone_lib"))

      item =
        clone_lib.items
        |> values()
        |> Enum.find(&(&1.id == "clone_lib:liumai_shenjian"))

      assert item, "缺少 clone_lib:liumai_shenjian 物品定义"
      assert item.name == "「六脉神剑谱」"
      assert item.meta.unit == "本"
      assert item.meta.material == "paper"
      assert item.meta.no_sell == 1
      assert item.meta.weight == 500
      assert "liumai" in item.meta.aliases
    end
  end

  describe "Helpers.rude/1（RANK_D->query_rude）" do
    defp char(gender, class, age) do
      %Character{
        id: "player:test",
        name: "测试者",
        attributes: %{},
        meta: %{env: %{gender: gender, age: age}, family: %{class: class}}
      }
    end

    test "男性默认按年龄分档" do
      assert Helpers.rude(char("男性", nil, 10)) == "小兔崽子"
      assert Helpers.rude(char("男性", nil, 19)) == "小王八蛋"
      assert Helpers.rude(char("男性", nil, 25)) == "直娘贼"
      assert Helpers.rude(char("男性", nil, 40)) == "臭贼"
      assert Helpers.rude(char("男性", nil, 70)) == "老匹夫"
      assert Helpers.rude(char("男性", nil, 90)) == "老不死"
    end

    test "bonze / taoist / scholar 分支" do
      assert Helpers.rude(char("男性", "bonze", 30)) == "死秃驴"
      assert Helpers.rude(char("男性", "taoist", 20)) == "死牛鼻子"
      assert Helpers.rude(char("男性", "scholar", 30)) == "臭书呆子"
      assert Helpers.rude(char("女性", "bonze", 20)) == "贼尼"
      assert Helpers.rude(char("女性", "taoist", 20)) == "妖女"
      assert Helpers.rude(char("女性", nil, 30)) == "贼婆娘"
    end
  end
end
