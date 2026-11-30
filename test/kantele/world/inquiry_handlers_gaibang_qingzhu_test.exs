defmodule Kantele.World.InquiryHandlers.GaibangQingzhuTest do
  @moduledoc """
  丐帮 #994：简长老「青竹令」ask_me 定向测试。
  LPC 依据：`kungfu/class/gaibang/jian.c:100-140`。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item, as: ItemDef
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.World.{Items, Loader}
  alias Kantele.World.InquiryHandlers.GaibangQingzhu

  setup_all do
    %{world: Loader.load()}
  end

  setup do
    Items.put("gaibang:qingzhu_ling", %ItemDef{
      id: "gaibang:qingzhu_ling",
      name: "青竹令",
      verbs: ["get", "drop"]
    })

    :ok
  end

  defp conn(overrides \\ []) do
    family = Keyword.get(overrides, :family, %{name: "丐帮", beggarlvl: 3})
    stats = Keyword.get(overrides, :stats, %Stats{combat_exp: 50_000, gongxian: 1000})
    temp = Keyword.get(overrides, :temp, %{})

    meta = %PlayerMeta{
      stats: stats,
      vitals: %Vitals{qi: 100, max_qi: 100},
      env: %{},
      family: family,
      temp: temp
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "gaibang:jian",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp cfg(overrides \\ %{}) do
    %{
      "kind" => "gaibang_qingzhu",
      "item" => "gaibang:qingzhu_ling",
      "match" => "qingzhu ling",
      "family" => "丐帮",
      "min_exp" => 10_000,
      "cooldown_seconds" => 100
    }
    |> Map.merge(overrides)
  end

  defp data(overrides \\ %{}) do
    %{kind: "gaibang_qingzhu", asker_id: "player:test", npc_name: "简长老"}
    |> Map.merge(overrides)
  end

  defp out_text(conn) do
    (conn.output || [])
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> data
      _ -> ""
    end)
    |> Enum.join("")
  end

  defp run(c, overrides \\ %{}), do: GaibangQingzhu.run(c, cfg(), data(overrides))

  test "非丐帮 → 素无来往" do
    c = conn(family: %{name: "武当派"})
    assert out_text(run(c)) =~ "素无来往"
  end

  test "经验不足 10000 → 这点本事" do
    c = conn(stats: %Stats{combat_exp: 9_999, gongxian: 1000})
    assert out_text(run(c)) =~ "这点本事"
  end

  test "beggarlvl >= 9 → 已是长老" do
    c = conn(family: %{name: "丐帮", beggarlvl: 9})
    assert out_text(run(c)) =~ "已经是本帮长老"
  end

  test "动态贡献门：lvl 3 → 需要 500" do
    c = conn(family: %{name: "丐帮", beggarlvl: 3}, stats: %Stats{combat_exp: 50_000, gongxian: 499})
    assert out_text(run(c)) =~ "效力不够"

    ok = conn(family: %{name: "丐帮", beggarlvl: 3}, stats: %Stats{combat_exp: 50_000, gongxian: 500})
    assert out_text(run(ok)) =~ "凭这面青竹令"
  end

  test "动态贡献门：lvl 0 → 需要 100" do
    c = conn(family: %{name: "丐帮", beggarlvl: 0}, stats: %Stats{combat_exp: 50_000, gongxian: 99})
    assert out_text(run(c)) =~ "效力不够"

    ok = conn(family: %{name: "丐帮", beggarlvl: 0}, stats: %Stats{combat_exp: 50_000, gongxian: 100})
    assert out_text(run(ok)) =~ "凭这面青竹令"
  end

  test "100 秒冷却 → 刚给过" do
    now = System.system_time(:second)
    c = conn(temp: %{"have_ling" => now - 50})
    assert out_text(run(c)) =~ "稍微等会"

    stale = conn(temp: %{"have_ling" => now - 150})
    assert out_text(run(stale)) =~ "凭这面青竹令"
  end

  test "成功：写 have_ling 时间戳" do
    c = conn()
    result = run(c)
    updated = result.private.update_character || result.character

    assert is_integer(PlayerMeta.get_temp(updated.meta, "have_ling"))
    assert out_text(result) =~ "凭这面青竹令"
  end
end
