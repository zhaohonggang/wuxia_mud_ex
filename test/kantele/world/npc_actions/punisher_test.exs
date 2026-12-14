defmodule Kantele.World.NpcActions.PunisherTest do
  @moduledoc """
  惩罚者 NPC 行为模块单元测试（Task #4 T3）。

  覆盖：start_punish/2、punish_ob/2、scan/2、hit_ob/2、
  receive_damage/3、receive_wound/3、accept_fight/1、
  accept_kill/1、accept_hit/2、do_halt/2、run/2。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActions.Punisher

  @npc_room "city:guangchang"
  @target_room "city:kedian"

  # ---- 构建 helper ----

  defp punisher_conn(opts \\ []) do
    meta = %NonPlayerMeta{
      zone_id: "liuxi",
      env: Keyword.get(opts, :env, %{}),
      stats:
        Keyword.get(opts, :stats, %Stats{
          combat_exp: 200_000,
          skills: %{"unarmed" => 120, "dodge" => 110}
        }),
      vitals:
        Keyword.get(opts, :vitals, %Vitals{
          qi: 5000,
          max_qi: 5000,
          base_qi: 5000,
          jing: 3000,
          max_jing: 3000,
          base_jing: 3000,
          neili: 1000,
          max_neili: 1000,
          base_neili: 1000
        }),
      combat: Kantele.Character.Combat.new()
    }

    %Conn{
      character: %Kalevala.Character{
        id: "npc:punisher",
        name: "惩罚者",
        room_id: @npc_room,
        pid: self(),
        meta: meta
      },
      private: %Conn.Private{
        room: %Kantele.World.Room{id: @npc_room},
        channel_changes: []
      },
      output: []
    }
  end

  defp target_character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:tester"),
      name: Keyword.get(opts, :name, "测试玩家"),
      room_id: Keyword.get(opts, :room_id, @target_room),
      pid: self(),
      meta: %{
        env: Keyword.get(opts, :env, %{}),
        stats: %Stats{
          combat_exp: 150_000,
          skills: %{"unarmed" => 100, "dodge" => 90, "force" => 80},
          gongxian: 100
        },
        vitals: %Vitals{
          qi: 3000,
          max_qi: 3000,
          base_qi: 3000,
          jing: 2000,
          max_jing: 2000,
          base_jing: 2000,
          neili: 1000,
          max_neili: 1000,
          base_neili: 1000
        },
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, _, event, _, _} when is_map(event) -> event.data.type == "vision"
      _ -> false
    end)
    |> Enum.map(fn {:publish, _, event, _, _} -> event.data.text end)
  end

  # ---- start_punish/2 ----

  describe "start_punish/2" do
    test "记录 punish_ob 和 punishing_fam 到 meta.env" do
      conn = punisher_conn()
      target = target_character()

      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")

      npc = conn.private.update_character || conn.character
      env = npc.meta.env

      assert env[:punish_ob] == %{
               id: "player:tester",
               pid: self(),
               name: "测试玩家",
               room_id: @target_room
             }

      assert env[:punishing_fam] == "少林派"
    end

    test "广播开场白 vision" do
      conn = punisher_conn()
      # 同房间，不触发 move
      target = target_character(room_id: @npc_room)

      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")

      visions = vision_texts(conn)
      assert Enum.any?(visions, &String.contains?(&1, "走了过来，看到"))
      assert Enum.any?(visions, &String.contains?(&1, "冷笑一声"))
    end

    test "chat 宣告罪名" do
      conn = punisher_conn()
      target = target_character(room_id: @npc_room)

      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")

      visions = vision_texts(conn)
      assert Enum.any?(visions, &String.contains?(&1, "少林派清除门户"))
    end

    test "设置 combat 追杀目标（enemies + wants_to_kill）" do
      conn = punisher_conn()
      target = target_character(room_id: @npc_room)

      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")

      npc = conn.private.update_character || conn.character
      combat = npc.meta.combat

      assert Enum.any?(combat.enemies, fn e -> e.id == "player:tester" end)
      assert "player:tester" in combat.wants_to_kill
    end

    test "同一目标重复 start_punish 不重复加入 enemies" do
      conn = punisher_conn()
      target = target_character(room_id: @npc_room)

      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")
      {:ok, conn} = Punisher.start_punish(conn, target, "少林派")

      npc = conn.private.update_character || conn.character
      enemies = Enum.filter(npc.meta.combat.enemies, fn e -> e.id == "player:tester" end)
      assert length(enemies) == 1
    end
  end

  # ---- punish_ob/2 ----

  describe "punish_ob/2" do
    test "目标已死返回 {:error, :target_dead}" do
      conn = punisher_conn()

      dead_target = %{
        target_character()
        | pid: nil
      }

      {:error, :target_dead, _conn} = Punisher.punish_ob(conn, dead_target)
    end

    test "废功流程：unconcious + detach/betrayer + skill_expell_penalty" do
      conn = punisher_conn(env: %{punishing_fam: "少林派", punish_ob: %{id: "player:tester"}})
      env = Map.new([{:detach, %{"少林派" => 0}}, {:betrayer, %{"times" => 0, "少林派" => 0}}])
      target = target_character(env: env)

      {:ok, conn, target_after} = Punisher.punish_ob(conn, target)

      # 目标已被 unconcious（qi/jing 为 0）
      assert Map.get(target_after.meta.vitals, :qi) == 0
      assert Map.get(target_after.meta.vitals, :jing) == 0

      # detach / betrayer 已更新
      env_after = target_after.meta.env
      assert env_after[:detach]["少林派"] == 1
      assert env_after[:betrayer]["少林派"] == 1
      assert env_after[:betrayer][:times] == 1

      # 武功被 bed（skill_expell_penalty：>=100 压回 100，其它保留）
      skills = target_after.meta.stats.skills
      assert skills["unarmed"] == 100
      assert skills["dodge"] == 90
      assert skills["force"] == 80

      # 广播废功文案
      visions = vision_texts(conn)
      assert Enum.any?(visions, &String.contains?(&1, "檀中大穴"))
      assert Enum.any?(visions, &String.contains?(&1, "毕生武功"))
    end
  end

  # ---- scan/2 ----

  describe "scan/2" do
    test "目标在不同房间 → :escaped，销毁 NPC" do
      conn = punisher_conn()
      # 不同房间
      target = target_character(room_id: @target_room)

      {:ok, :escaped, conn} = Punisher.scan(conn, target)

      npc = conn.private.update_character || conn.character
      assert npc.meta.combat.dead == true

      visions = vision_texts(conn)
      assert Enum.any?(visions, &String.contains?(&1, "转身离去"))
    end

    test "目标已死亡 → :dead，触发 punish_ob" do
      conn = punisher_conn(env: %{punishing_fam: "武当派"})

      dead_target = %{
        target_character()
        | pid: nil,
          room_id: @npc_room
      }

      {:ok, :dead, _conn, target_after} = Punisher.scan(conn, dead_target)

      assert Map.get(target_after.meta.vitals, :qi) == 0
    end

    test "目标在同一房间且存活 → :continue" do
      conn = punisher_conn()
      target = target_character(room_id: @npc_room)

      {:ok, :continue, conn} = Punisher.scan(conn, target)

      npc = conn.private.update_character || conn.character
      assert npc.meta.combat.dead != true
    end
  end

  # ---- hit_ob/2 ----

  describe "hit_ob/2" do
    test "额外创伤 + 补满内力 + 返回文案" do
      conn =
        punisher_conn(
          vitals: %Vitals{
            qi: 5000,
            max_qi: 5000,
            base_qi: 5000,
            jing: 3000,
            max_jing: 3000,
            base_jing: 3000,
            neili: 100,
            max_neili: 1000,
            base_neili: 1000
          }
        )

      attacker = %Kalevala.Character{id: "player:attacker", pid: self()}

      {:ok, text, conn} = Punisher.hit_ob(conn, attacker)

      assert String.contains?(text, "嘿！且慢")

      npc = conn.private.update_character || conn.character
      # neili 被补满
      assert Map.get(npc.meta.vitals, :neili) == 1000
      # qi 受到额外创伤（>= 1）
      assert Map.get(npc.meta.vitals, :qi) < 5000
    end
  end

  # ---- receive_damage/3 ----

  describe "receive_damage/3" do
    test "伤害除以 100，最少 1 点" do
      conn = punisher_conn()

      {:ok, conn} = Punisher.receive_damage(conn, :qi, 5000)

      npc = conn.private.update_character || conn.character
      # 5000 / 100 = 50，qi 应该减少 50
      assert Map.get(npc.meta.vitals, :qi) == 4950
    end

    test "小于 100 的伤害按 1 点处理" do
      conn =
        punisher_conn(
          vitals: %Vitals{
            qi: 1000,
            max_qi: 1000,
            base_qi: 1000,
            jing: 1000,
            max_jing: 1000,
            base_jing: 1000,
            neili: 1000,
            max_neili: 1000,
            base_neili: 1000
          }
        )

      {:ok, conn} = Punisher.receive_damage(conn, :qi, 50)

      npc = conn.private.update_character || conn.character
      assert Map.get(npc.meta.vitals, :qi) == 999
    end
  end

  # ---- receive_wound/3 ----

  describe "receive_wound/3" do
    test "创伤除以 100，最少 1 点" do
      conn = punisher_conn()

      {:ok, conn} = Punisher.receive_wound(conn, :qi, 5000)

      npc = conn.private.update_character || conn.character
      assert Map.get(npc.meta.vitals, :max_qi) < 5000
    end
  end

  # ---- accept_fight / accept_kill / accept_hit / do_halt ----

  describe "accept_* / do_halt" do
    test "accept_fight 恒 0（拒绝切磋）" do
      conn = punisher_conn()
      assert 0 == Punisher.accept_fight(conn)
    end

    test "accept_kill 恒 1（允许杀戮）" do
      conn = punisher_conn()
      assert 1 == Punisher.accept_kill(conn)
    end

    test "accept_hit 说「嘿！且慢！」并允许" do
      conn = punisher_conn()
      attacker = %Kalevala.Character{id: "player:attacker", pid: self()}

      {:ok, text, conn} = Punisher.accept_hit(conn, attacker)

      assert text == "嘿！且慢！"
      visions = vision_texts(conn)
      assert Enum.any?(visions, &String.contains?(&1, "嘿！且慢！"))
    end

    test "do_halt 返回「逆徒！休走！」" do
      conn = punisher_conn()
      assert "逆徒！休走！" == Punisher.do_halt(conn, conn.character)
    end
  end

  # ---- run/2（NpcAction 回调）----

  describe "run/2" do
    test "halt verb → do_halt 结果" do
      conn = punisher_conn()
      params = %{verb: "halt", room_id: @npc_room, npc: conn.character}

      {:ok, text, _conn} = Punisher.run(conn, params)

      assert text == "逆徒！休走！"
    end

    test "非 halt verb → :not_handled" do
      conn = punisher_conn()
      params = %{verb: "look", room_id: @npc_room, npc: conn.character}

      assert :not_handled == Punisher.run(conn, params)
    end
  end
end
