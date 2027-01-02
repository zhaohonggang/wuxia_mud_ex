defmodule Kantele.World.TiezhangNpcPropertiesTest do
  @moduledoc """
  UG-05 GAP #929 定向测试：铁掌帮 NPC 银两 / coagents / accept_fight 动态敬称。
  
  LPC 权威：
    - `kungfu/class/tiezhang/fen.c:58-60,78`：`coagents(startroom=/d/tiezhang/wztang,
      id="qiu qianren")` + `add_money("silver", 200)`；
    - `kungfu/class/tiezhang/qiuqianren.c:92`：`add_money("silver", 50)`；
    - `kungfu/class/tiezhang/qiuqianzhang.c:79,118-122`：`add_money("silver", 100)`
      + `accept_fight` 两句 `RANK_D->query_respect(me)` 动态敬称。
  """

  use ExUnit.Case, async: true

  alias Kantele.Npc.EngageRule
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, key) do
    zone = Enum.find(world.zones, &(&1.id == "clone_lib"))
    Map.get(zone.characters || %{}, key) || raise("#{key} 未加载")
  end

  describe "#929 银两（add_money('silver', N) → meta.money + meta.coins）" do
    test "司徒焚 silver 200 = 20000 铜钱", %{world: world} do
      fen = npc(world, :tiezhang_fen)

      assert fen.meta.money == %{"gold" => 0, "silver" => 200, "coin" => 0}
      assert fen.meta.coins == 20_000
    end

    test "裘千仞 silver 50 = 5000 铜钱", %{world: world} do
      ren = npc(world, :tiezhang_qiuqianren)

      assert ren.meta.money == %{"gold" => 0, "silver" => 50, "coin" => 0}
      assert ren.meta.coins == 5_000
    end

    test "裘千丈 silver 100 = 10000 铜钱", %{world: world} do
      zhang = npc(world, :tiezhang_qiuqianzhang)

      assert zhang.meta.money == %{"gold" => 0, "silver" => 100, "coin" => 0}
      assert zhang.meta.coins == 10_000
    end

    test "#919 既有 money = { coin = 50 } 零回归", %{world: world} do
      jiumozhi = npc(world, :tianlongsi_jiumozhi)

      assert jiumozhi.meta.money == %{"gold" => 0, "silver" => 0, "coin" => 50}
      assert jiumozhi.meta.coins == 50
    end
  end

  describe "#929 coagents（fen.c 原生 startroom/id）" do
    test "司徒焚呼叫裘千仞，startroom = tiezhang:wztang", %{world: world} do
      # `loader.normalize_coagent/1` 落 id / startroom 两键，help_msg 仅在非 nil 时
      # 才附加（GAP #912）：help_msg 为空 = LPC coagent.c#start_help 路径
      # （运功 + 冷笑 + 异地追击）；非空 = kill_ob 覆写路径（同房间、不追击）。
      assert npc(world, :tiezhang_fen).meta.coagents == [
               %{"id" => "qiu qianren", "startroom" => "tiezhang:wztang"}
             ]
    end
  end

  describe "#929 accept_fight 动态 RANK_D 敬称" do
    test "裘千丈拒战两句按攻击者年龄/性别实时替换 {respect} 与 {nl}", %{world: world} do
      zhang = npc(world, :tiezhang_qiuqianzhang)
      attacker = %{meta: %{env: %{gender: "男性", age: 60}, family: %{}}}

      assert {:deny, msg} = EngageRule.decide(zhang.meta, "fight", zhang.name, zhang, attacker)

      assert msg ==
               "老爷子怕是活腻了，来来来，让爷爷教训教训你！\n" <>
                 "啊哟，糟糕，糟糕，这会儿当真不凑巧！你等一会，我肚子痛，要出恭！\n"

      refute String.contains?(msg, "{respect}")
      refute String.contains?(msg, "{nl}")
    end

    test "无攻击者时兜底「大侠」（RANK_D 缺省）", %{world: world} do
      zhang = npc(world, :tiezhang_qiuqianzhang)

      assert {:deny, msg} = EngageRule.decide(zhang.meta, "fight", zhang.name, zhang, nil)
      assert msg =~ "大侠怕是活腻了"
    end
  end
end
