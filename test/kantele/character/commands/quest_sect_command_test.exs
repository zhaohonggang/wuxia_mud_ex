defmodule Kantele.Character.QuestSectCommandTest do
  @moduledoc """
  `quest <NPC>` / `quest cancel` / 裸 `quest` 端到端测试（LPC cmds/usr/quest.c +
  adm/daemons/questd.c:474-799 生产侧接线）。

  需真实房间 GenServer + 各 zone 的 CharacterSupervisor，故 async: false。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.World.CharacterSupervisor
  alias Kantele.Character.Combat
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.QuestCommand
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Util.TreeMap
  alias Kantele.World.QuestTarget
  alias Kantele.World.QuestTargetNPC

  @room_id "test:quest_sect_room"
  @npc_id "test_master_xuanci"

  defmodule TestQuestRoom do
    use GenServer

    def start_link({room_id, characters}),
      do:
        GenServer.start_link(__MODULE__, %{id: room_id, characters: characters},
          name: {:global, {Kalevala.World.Room, room_id}}
        )

    def init(state), do: {:ok, %{data: %{id: state.id}, private: %{characters: state.characters}}}
  end

  setup do
    # 启动 §places 中所有 zone 的 CharacterSupervisor，使动态目标 NPC 可真实落位
    zones =
      QuestTargetNPC.places()
      |> Map.values()
      |> List.flatten()
      |> Enum.map(&(String.split(&1, ":", parts: 2) |> hd()))
      |> Enum.uniq()

    for zone <- zones do
      name = CharacterSupervisor.global_name(zone)

      if is_nil(GenServer.whereis(name)) do
        start_supervised!(
          Supervisor.child_spec({CharacterSupervisor, [name: name]}, id: {:cs, zone})
        )
      end
    end

    {:ok, _room} = start_supervised({TestQuestRoom, {@room_id, [npc_snapshot()]}})

    :ok
  end

  defp npc_snapshot do
    %Kalevala.Character{
      id: @npc_id,
      name: "玄慈",
      pid: self(),
      room_id: @room_id,
      meta: %NonPlayerMeta{
        family: "少林派",
        shen_type: 1,
        vitals: %Vitals{qi: 500, max_qi: 500},
        stats: %Stats{combat_exp: 500_000},
        combat: Combat.new(),
        env: %{family: %{family_name: "少林派"}}
      }
    }
  end

  defp player(overrides \\ []) do
    env =
      Keyword.get(overrides, :env, %{
        family: %{family_name: "少林派"},
        out_family: 1
      })

    %Kalevala.Character{
      id: "player-quest-sect",
      name: "张三",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{
          combat_exp: Keyword.get(overrides, :combat_exp, 200_000),
          score: Keyword.get(overrides, :score, 200)
        },
        combat: Combat.new(),
        env: env
      }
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

  test "quest 路由解析支持可选参数" do
    {:ok, parsed} = Kantele.Character.Commands.parse("quest")
    assert parsed.module == QuestCommand
    assert parsed.params == %{"command" => "quest"}

    {:ok, parsed} = Kantele.Character.Commands.parse("quest 玄慈")
    assert parsed.module == QuestCommand
    assert String.trim(parsed.params["arg"]) == "玄慈"

    {:ok, parsed} = Kantele.Character.Commands.parse("quest cancel")
    assert parsed.module == QuestCommand
    assert String.trim(parsed.params["arg"]) == "cancel"
  end

  test "quest 玄慈：生成动态目标 + 写 quest/* 全字段 + rideto npc 可定位" do
    conn = QuestCommand.run(build_conn(player()), %{"arg" => "玄慈"})
    text = output_text(conn)

    assert text =~ "虽然我们出家人以慈悲为怀"
    assert text =~ "之前完成"

    updated = conn.private.update_character || conn.character
    env = updated.meta.env
    assert TreeMap.query(env, [:quest, :type]) == "kill"
    assert TreeMap.query(env, [:quest, :master_id]) == @npc_id
    assert TreeMap.query(env, [:quest, :master_name]) == "玄慈"
    assert TreeMap.query(env, [:quest, :family]) == "少林派"
    assert TreeMap.query(env, [:quest, :place]) != nil

    quest_id = TreeMap.query(env, [:quest, :id])
    assert is_binary(quest_id) and String.starts_with?(quest_id, "quest_target_")
    assert {:ok, room_id} = QuestTarget.find_room(quest_id)
    assert is_binary(room_id)
    on_exit(fn -> QuestTargetNPC.despawn(quest_id) end)

    # 裸 quest 显示师门任务状态
    status_conn = QuestCommand.run(build_conn(updated), %{})
    assert output_text(status_conn) =~ "= 师门任务 ="
    assert output_text(status_conn) =~ "割下"
  end

  test "quest 玄慈：低经验走书信分支" do
    conn = QuestCommand.run(build_conn(player(combat_exp: 50_000, score: 30)), %{"arg" => "玄慈"})
    text = output_text(conn)
    assert text =~ "这封信你帮我交到"

    updated = conn.private.update_character || conn.character
    assert TreeMap.query(updated.meta.env, [:quest, :type]) == "letter"
    quest_id = TreeMap.query(updated.meta.env, [:quest, :id])
    assert {:ok, _} = QuestTarget.find_room(quest_id)
    on_exit(fn -> QuestTargetNPC.despawn(quest_id) end)
  end

  test "quest cancel：清 quest 并注销 QuestTarget" do
    accept_conn = QuestCommand.run(build_conn(player()), %{"arg" => "玄慈"})
    updated = accept_conn.private.update_character || accept_conn.character
    quest_id = TreeMap.query(updated.meta.env, [:quest, :id])
    assert {:ok, _} = QuestTarget.find_room(quest_id)

    cancel_conn = QuestCommand.run(build_conn(updated), %{"arg" => "cancel"})
    after_cancel = cancel_conn.private.update_character || cancel_conn.character
    assert TreeMap.query(after_cancel.meta.env, [:quest]) == nil
    assert :error = QuestTarget.find_room(quest_id)
  end

  test "击杀目标 → quest/notice=die → quest 玄慈 交付奖励并清 quest" do
    accept_conn = QuestCommand.run(build_conn(player()), %{"arg" => "玄慈"})
    accepted = accept_conn.private.update_character || accept_conn.character
    quest_id = TreeMap.query(accepted.meta.env, [:quest, :id])
    assert {:ok, _} = QuestTarget.find_room(quest_id)

    # 模拟 CombatEvent.die → quest/target-killed 事件
    killed_conn =
      Kantele.Character.QuestEvent.target_killed(build_conn(accepted), %{
        data: %{target_id: quest_id, target_name: "恶徒甲"}
      })

    killed = killed_conn.private.update_character || killed_conn.character
    assert TreeMap.query(killed.meta.env, [:quest, :notice]) == "die"

    deliver_conn = QuestCommand.run(build_conn(killed), %{"arg" => "玄慈"})
    delivered = deliver_conn.private.update_character || deliver_conn.character

    assert output_text(deliver_conn) =~ "满意的点头道：很好"
    assert TreeMap.query(delivered.meta.env, [:quest]) == nil
    assert TreeMap.query(delivered.meta.env, [:quest_count]) == 1
    assert delivered.meta.temp["quest/next_level"] == 1
    assert delivered.meta.stats.combat_exp > killed.meta.stats.combat_exp
    assert :error = QuestTarget.find_room(quest_id)
  end

  test "quest/expired 事件清 quest 并注销 QuestTarget" do
    accept_conn = QuestCommand.run(build_conn(player()), %{"arg" => "玄慈"})
    accepted = accept_conn.private.update_character || accept_conn.character
    quest_id = TreeMap.query(accepted.meta.env, [:quest, :id])
    assert {:ok, _} = QuestTarget.find_room(quest_id)

    expired_conn =
      Kantele.Character.QuestEvent.expired(build_conn(accepted), %{
        data: %{target_id: quest_id}
      })

    expired = expired_conn.private.update_character || expired_conn.character
    assert TreeMap.query(expired.meta.env, [:quest]) == nil
    assert output_text(expired_conn) =~ "师门任务期限已过"
    assert :error = QuestTarget.find_room(quest_id)
  end

  test "quest 不存在的人 / 自己 / 无任务取消" do
    p = player()

    assert output_text(QuestCommand.run(build_conn(p), %{"arg" => "张三"})) =~
             "自己没办法给自己下任务"

    assert output_text(QuestCommand.run(build_conn(p), %{"arg" => "路人甲"})) =~
             "这里没有这个人"

    assert output_text(QuestCommand.run(build_conn(p), %{"arg" => "cancel"})) =~
             "有人向你下任务了吗"
  end
end
