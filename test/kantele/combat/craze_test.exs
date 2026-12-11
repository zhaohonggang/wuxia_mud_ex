defmodule Kantele.Combat.CrazeTest do
  use ExUnit.Case, async: true

  alias Kantele.Combat.Craze

  # 只带 meta 的最小角色形状（Craze 只读 meta / attributes，用裸 map 即可）
  defp char(opts \\ []) do
    %{
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %Kantele.Character.PlayerMeta{
        character: Keyword.get(opts, :personality),
        damage: Keyword.get(opts, :damage, %{}),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  describe "max_craze/1（LPC query_max_craze）" do
    test "三种人格分别 5000/4000/6000" do
      assert Craze.max_craze("光明磊落") == 5000
      assert Craze.max_craze("心狠手辣") == 4000
      assert Craze.max_craze("国士无双") == 6000
    end

    test "其余人格（含 nil）为 0" do
      assert Craze.max_craze(nil) == 0
      assert Craze.max_craze("亦正亦邪") == 0
    end
  end

  describe "current/1 + put_current/2" do
    test "缺省 0" do
      assert Craze.current(char()) == 0
      assert Craze.current(%{}) == 0
    end

    test "读写 meta.damage.craze" do
      c = char() |> Craze.put_current(1234)
      assert Craze.current(c) == 1234
      assert c.meta.damage[:craze] == 1234
    end

    test "负值夹到 0" do
      assert char() |> Craze.put_current(-5) |> Craze.current() == 0
    end
  end

  describe "improve/2（LPC improve_craze，返回有效增量）" do
    test "未达上限时全额生效" do
      c = char(personality: "光明磊落", damage: %{craze: 100})
      assert {50, c2} = Craze.improve(c, 50)
      assert Craze.current(c2) == 150
    end

    test "超上限时截断并返回截断后的增量" do
      c = char(personality: "心狠手辣", damage: %{craze: 3950})
      assert {50, c2} = Craze.improve(c, 200)
      assert Craze.current(c2) == 4000
    end

    test "已满时返回 0" do
      c = char(personality: "国士无双", damage: %{craze: 6000})
      assert {0, c2} = Craze.improve(c, 100)
      assert Craze.current(c2) == 6000
    end

    test "人格上限为 0 时恒返回 0（LPC query_max_craze()==0）" do
      c = char(personality: nil)
      assert {0, _} = Craze.improve(c, 100)
    end

    test "非正数入参不改变状态" do
      c = char(personality: "光明磊落", damage: %{craze: 10})
      assert {0, ^c} = Craze.improve(c, 0)
    end
  end

  describe "cost/2（LPC cost_craze，返回有效消耗）" do
    test "足够时全额扣减" do
      c = char(damage: %{craze: 500})
      assert {200, c2} = Craze.cost(c, 200)
      assert Craze.current(c2) == 300
    end

    test "不足时扣光并返回剩余量" do
      c = char(damage: %{craze: 120})
      assert {120, c2} = Craze.cost(c, 200)
      assert Craze.current(c2) == 0
    end

    test "已为 0 时返回 0" do
      c = char()
      assert {0, c2} = Craze.cost(c, 200)
      assert Craze.current(c2) == 0
    end
  end

  describe "most?/1（LPC is_most_craze）" do
    test "满怒为真" do
      assert Craze.most?(char(personality: "光明磊落", damage: %{craze: 5000}))
    end

    test "未满为假" do
      refute Craze.most?(char(personality: "光明磊落", damage: %{craze: 4999}))
    end

    test "零怒为假（即使上限也是 0）" do
      refute Craze.most?(char(personality: nil))
    end
  end

  describe "jianu 读写（LPC set(\"jianu\")，落盘到 meta.env）" do
    test "缺省 0" do
      assert Craze.jianu(char()) == 0
    end

    test "put_jianu 写 meta.env[:jianu]" do
      c = char() |> Craze.put_jianu(30)
      assert Craze.jianu(c) == 30
      assert c.meta.env[:jianu] == 30
    end

    test "兼容旧存档的字符串键 \"jianu\"（atomize 前形状）" do
      assert Craze.jianu(char(env: %{"jianu" => 40})) == 40
    end

    test "delete_jianu 同时清 atom / string 两种键" do
      c = char(env: %{:jianu => 10, "jianu" => 10}) |> Craze.delete_jianu()
      assert Craze.jianu(c) == 0
      refute Map.has_key?(c.meta.env, :jianu)
      refute Map.has_key?(c.meta.env, "jianu")
    end
  end

  describe "pique_max/1（pique.c:8-12）" do
    test "光明磊落无 wrath：5000/100 = 50" do
      assert Craze.pique_max(char(personality: "光明磊落")) == 50
    end

    test "光明磊落有 wrath：5000/70 = 71（整除）" do
      c = char(personality: "光明磊落", attributes: %{"special_skills" => %{"wrath" => true}})
      assert Craze.pique_max(c) == 71
    end

    test "心狠手辣：4000/100 = 40" do
      assert Craze.pique_max(char(personality: "心狠手辣")) == 40
    end

    test "国士无双：6000/100 = 60" do
      assert Craze.pique_max(char(personality: "国士无双")) == 60
    end

    test "其余人格为 0（pique 须报「性格不合」）" do
      assert Craze.pique_max(char(personality: nil)) == 0
      assert Craze.pique_max(%{}) == 0
    end

    test "wrath 也可落在 meta.env 旧旗标" do
      c = char(personality: "光明磊落", env: %{:"special_skill/wrath" => 1})
      assert Craze.pique_max(c) == 71
    end
  end
end
