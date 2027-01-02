defmodule Kantele.World.WuduQianzhuLearnMarkTest do
  @moduledoc """
  GAP #982：何铁手 ask_skill6 千蛛万毒手 score/exp/shen 门与 can_learn 标记。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.LearnMark
  alias Kantele.World.Loader

  @config %{
    "kind" => "learn_mark",
    "mark" => "can_learn/qianzhu-wandushou",
    "min_exp" => 1_000_000,
    "min_exp_deny" => "你现在经验太浅，何必来这凑热闹？",
    "min_score" => 100_000,
    "score_deny" => "你的江湖阅历还不够，以后再来找我吧。",
    "max_shen" => -200_000,
    "max_shen_deny" => "哼！你这样心慈手软能干成什么事？你不学也罢！",
    "already" => "我不是已经告诉过你了吗？",
    "learned" => "你得到了学习「千蛛万毒手」的机会。",
    "improve_skills" => ["martial-cognize"]
  }

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "wudu:neijin",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{
          combat_exp: Keyword.get(opts, :exp, 1_000_000),
          score: Keyword.get(opts, :score, 100_000),
          shen: Keyword.get(opts, :shen, -300_000),
          skills: %{}
        },
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  defp output(conn) do
    conn.output
    |> Enum.map(fn
      %Kalevala.Character.Conn.Text{data: data} -> IO.iodata_to_binary(data)
      _ -> ""
    end)
    |> Enum.join()
  end

  test "经验/score/杀气三道门" do
    assert output(
             LearnMark.run(build_conn(player(exp: 999_999)), @config, %{asker_id: "player:test"})
           ) =~
             "经验太浅"

    assert output(
             LearnMark.run(build_conn(player(score: 99_999)), @config, %{asker_id: "player:test"})
           ) =~
             "江湖阅历还不够"

    assert output(
             LearnMark.run(build_conn(player(shen: -100_000)), @config, %{asker_id: "player:test"})
           ) =~
             "心慈手软"
  end

  test "成功写 can_learn 标记并提升 martial-cognize；已有标记直接拒绝" do
    conn = LearnMark.run(build_conn(player()), @config, %{asker_id: "player:test"})
    updated = conn.private.update_character

    assert output(conn) =~ "千蛛万毒手"
    assert updated.meta.marks["can_learn/qianzhu-wandushou"] == 1
    assert updated.meta.stats.skills["martial-cognize"] == 1

    conn2 =
      LearnMark.run(
        build_conn(player(marks: %{"can_learn/qianzhu-wandushou" => 1})),
        @config,
        %{asker_id: "player:test"}
      )

    assert output(conn2) =~ "已经告诉过你"
  end

  test "UCL 千蛛万毒手已从 unimplemented_gap 改为 learn_mark" do
    world = Kantele.World.TestWorld.load()
    he = Enum.find(world.characters, &(&1.name == "何铁手")) || raise("missing 何铁手")
    cfg = he.meta.inquiries["千蛛万毒手"]
    assert cfg["kind"] == "learn_mark"
    assert cfg["mark"] == "can_learn/qianzhu-wandushou"
    assert cfg["min_score"] == 100_000
  end
end
