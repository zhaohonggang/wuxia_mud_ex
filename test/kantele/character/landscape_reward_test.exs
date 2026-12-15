defmodule Kantele.Character.LandscapeRewardTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.LandscapeRewardEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.LandscapeEvent

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok
  end

  defp player(opts) do
    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      combat_exp: Keyword.get(opts, :combat_exp, 1_000_000),
      potential: Keyword.get(opts, :potential, 100),
      learned_points: 0,
      score: Keyword.get(opts, :score, 0),
      skills: Keyword.get(opts, :skills, %{}),
      mapped: %{},
      performs: MapSet.new()
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
      stats: stats,
      combat: Kantele.Character.Combat.new(),
      env: Keyword.get(opts, :env, %{})
    }

    %Kalevala.Character{
      id: "player:1",
      name: "甲",
      pid: self(),
      room_id: "emei:jinding",
      inventory: [],
      meta: meta
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp strip_ansi(text), do: Regex.replace(~r/\e\[[0-9;]*m/, text, "")

  defp updated_character(conn), do: conn.private.update_character || conn.character

  describe "LandscapeRewardEvent" do
    test "potential / set_skill / rumor 按 LPC 语义落盘并输出" do
      character =
        player(
          env: %{out_family: 1},
          skills: %{"buddhism" => 50, "mantian-xing" => 80}
        )

      detail = LandscapeEvent.query_detail("峨嵋佛光")

      conn =
        LandscapeRewardEvent.run(build_conn(character), %{
          data: %{
            text: "只见太阳一点一点的升了起来。\n",
            effects: [
              {:add_potential, 5000},
              {:set_skill_if_at_least, "buddhism", 50},
              {:record_rumor, "峨嵋佛光", detail}
            ]
          }
        })

      updated = updated_character(conn)

      assert updated.meta.stats.potential == 5100
      assert updated.meta.stats.skills["buddhism"] == 51
      assert updated.meta.env[:rumor]["峨嵋佛光"] == detail

      text = strip_ansi(output_text(conn))
      assert text =~ "只见太阳一点一点的升了起来。"
      assert text =~ "你掏出地图册，翻到最后面，写下了有关『峨嵋佛光』的记录。"
    end

    test "improve_experience 遵循 LPC query_experience_limit 上限" do
      # score=1000 → limit=1000/4+250=500；已有 450，只发 50。
      character = player(score: 1000, env: %{experience: 450, learned_experience: 0})

      conn =
        LandscapeRewardEvent.run(build_conn(character), %{
          data: %{text: "", effects: [{:improve_experience, 200}]}
        })

      assert updated_character(conn).meta.env[:experience] == 500
    end

    test "未出门历练（无 out_family）不写地图册" do
      character = player(env: %{})

      conn =
        LandscapeRewardEvent.run(build_conn(character), %{
          data: %{
            text: "",
            effects: [{:record_rumor, "夜空流星", LandscapeEvent.query_detail("夜空流星")}]
          }
        })

      assert updated_character(conn).meta.env[:rumor] == nil
      refute strip_ansi(output_text(conn)) =~ "你掏出地图册"
    end

    test "can_perform 绝技领悟同时写 stats.performs 与 env 标记，且只触发一次" do
      character =
        player(
          env: %{out_family: 1},
          skills: %{"mantian-xing" => 80}
        )

      payload = %{
        text: "",
        effects: [
          {:learn_perform_if, "mantian-xing", 80, "can_perform/mantian-xing/xing",
           "mantian-xing/xing", "你心中一动，登时有所感悟，领悟了满天星中穹外飞星这一绝技！\n"}
        ]
      }

      conn = LandscapeRewardEvent.run(build_conn(character), %{data: payload})
      updated = updated_character(conn)

      assert Stats.perform_known?(updated.meta.stats, "mantian-xing/xing")
      assert updated.meta.env["can_perform/mantian-xing/xing"] == 1
      assert strip_ansi(output_text(conn)) =~ "领悟了满天星中穹外飞星这一绝技"

      conn2 = LandscapeRewardEvent.run(build_conn(updated), %{data: payload})
      updated2 = updated_character(conn2)
      assert updated2 == updated
      refute strip_ansi(output_text(conn2)) =~ "领悟了满天星中穹外飞星这一绝技"
    end

    test "lpc_improve_skill 单次仅 +1 级" do
      character = player(skills: %{"throwing" => 5})

      conn =
        LandscapeRewardEvent.run(build_conn(character), %{
          data: %{text: "", effects: [{:lpc_improve_skill, "throwing"}]}
        })

      assert updated_character(conn).meta.stats.skills["throwing"] == 6
    end

    test "character/landscape_reward 经玩家 Events 路由派发" do
      character = player(env: %{out_family: 1})

      result =
        Kantele.Character.Events.call(build_conn(character), %Event{
          topic: "character/landscape_reward",
          data: %{text: "路由测试文案\n", effects: []}
        })

      assert strip_ansi(output_text(result)) =~ "路由测试文案"
    end
  end
end
