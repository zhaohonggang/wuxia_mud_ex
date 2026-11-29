defmodule Kantele.World.OuyangGreetingTest do
  @moduledoc """
  GAP #963：欧阳克 `greeting()` 分支与 `accept_fight` 女性拒绝。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Npc.EngageRule
  alias Kantele.World.NpcGreeting

  defp npc do
    %Kalevala.Character{
      id: "npc:ouyangke",
      name: "欧阳克",
      meta: %NonPlayerMeta{aliases: ["ouyang_ouyangke", "ouyang ke", "ke"]}
    }
  end

  defp player(opts) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      meta: %PlayerMeta{
        stats: %Stats{per: Keyword.get(opts, :per, 25)},
        family: Keyword.get(opts, :family, %{name: "武当派"}),
        env: Keyword.get(opts, :env, %{"gender" => Keyword.get(opts, :gender, "男性")})
      }
    }
  end

  describe "greeting()" do
    test "同门 → 点头" do
      player = player(family: %{name: "欧阳世家"})

      assert {:say, ["{npc}对着{name}点了点头。"]} = NpcGreeting.greet(npc(), player)
    end

    test "女性 per < 22 → 不问候" do
      assert :skip = NpcGreeting.greet(npc(), player(gender: "女性", per: 21))
    end

    test "女性 per >= 22 且未有过关系 → kiss/kiss6/smile 之一" do
      assert {:say, [line]} = NpcGreeting.greet(npc(), player(gender: "女性", per: 25))
      assert line =~ "{npc}"
      assert line =~ "{name}"
    end

    test "女性已与欧阳克有过关系 → kiss + 再来一次" do
      player = player(gender: "女性", per: 25, env: %{"gender" => "女性", "sex/欧阳克" => 1})

      assert {:say, [kiss, say]} = NpcGreeting.greet(npc(), player)
      assert kiss =~ "无限温柔的吻"
      assert say == "欧阳克说道：怎么样，要不要再来几次？"
    end

    test "男性 → 要一个女人" do
      assert {:say, [line]} = NpcGreeting.greet(npc(), player(gender: "男性"))
      assert line =~ "欧阳克叹了一口气说：这位"
      assert line =~ "你要是能给我弄一个女人来就好了"
    end
  end

  defp engage_meta do
    %{engage: %{fight: %{accept: true, handler: "Kantele.NPC.OuyangKe", msg: nil}}}
  end

  describe "accept_fight()" do
    test "女性挑战 → 拒绝" do
      attacker = player(gender: "女性")

      assert {:deny, msg} = EngageRule.decide(engage_meta(), "fight", "欧阳克", npc(), attacker)
      assert msg =~ "我怎能欺负女孩子呢"
    end

    test "男性挑战 → 放行给普通 attitude 分支" do
      attacker = player(gender: "男性")

      assert :allow = EngageRule.decide(engage_meta(), "fight", "欧阳克", npc(), attacker)
    end
  end
end
