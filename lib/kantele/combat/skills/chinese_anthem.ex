defmodule Kantele.Combat.Skills.ChineseAnthem do
  @moduledoc """
  武学实装「chinese-anthem」（源 chinese-anthem.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/chinese_anthem/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Messages
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  @impl true
  def id(), do: "chinese-anthem"

  @impl true
  def valid_enable(usage), do: usage in ["chuixiao-jifa", "guzheng-jifa", "tanqin-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 50, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 70 ->
        {:error, "你现在实在是太累了。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # ---------------------------------------------------------------------------
  # 歌谱技能效果钩子：do_effect/2
  # 对应 LPC chinese-anthem.c do_effect(object me)
  #
  # 演奏国歌：lvl>=200 才生效；扫描房间找「正在战斗且对手是日本国籍」的角色，
  # 找到则让该角色（attacker）对其对手（target）连击 (lvl-200)/10 次（上限 10）。
  # 无 found 时只有两段国歌文案（旁观者一段、演奏者本人一段）。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, character) do
    stats = character.meta.stats

    # LPC: lvl = me->query_skill("chinese-anthem", 1);
    #      if (lvl < 200) return;
    lvl = Stats.skill(stats, id())

    if lvl < 200 do
      conn
    else
      targets = Room.characters_for_conn(conn)

      # LPC: 扫描房间，找 is_fighting() 且 query_competitor() 的 nation == "日本"
      {attacker, victim} = find_japanese_foe(targets, character)

      # LPC: message("vision", HIY "你听了这首慷慨激昂的国歌，不禁激动万分，
      #      说不出的兴奋。\n" NOR, obs, ({ me }));
      conn =
        Helpers.broadcast_vision(
          conn,
          character.room_id,
          "你听了这首慷慨激昂的国歌，不禁激动万分，说不出的兴奋。\n",
          exclude_actor: true
        )

      # LPC: tell_object(me, HIY "你演奏完了这首慷慨激昂的国歌，不禁激动万分，
      #      说不出的兴奋。\n" NOR);
      conn =
        Helpers.render_to_player(
          conn,
          "你演奏完了这首慷慨激昂的国歌，不禁激动万分，说不出的兴奋。\n"
        )

      if is_nil(attacker) do
        put_character(conn, character)
      else
        # LPC: 女性/男性两套喊话文案，$N = attacker、$n = target
        text =
          if gender_of(attacker) == "女性" do
            "\n一时间#{attacker.name}不觉是心潮澎湃，不能自已，杏目圆睁，口中一声娇喝：“倭贼！受死吧！”\n"
          else
            "\n一时间#{attacker.name}不觉是热血沸腾，对#{victim.name}大喝道：“东洋倭贼，还不受死？”\n"
          end

        # LPC: message_vision(msg, attacker, target);
        conn = Broadcast.publish(conn, text, n1: attacker.name, n2: victim.name)

        # LPC: i = (lvl - 200) / 10; if (i > 10) i = 10; while (i--) do_attack(...)
        rounds = min(div(lvl - 200, 10), 10)

        conn = run_attacks(conn, attacker, victim, rounds)

        put_character(conn, character)
      end
    end
  end

  # LPC: for (...) if (obs[i]->is_fighting() && (target = obs[i]->query_competitor())
  #                    && target->query("nation") == "日本") { attacker = obs[i]; break; }
  defp find_japanese_foe(targets, character) do
    Enum.find_value(targets, {nil, nil}, fn target ->
      if target.id == character.id or target.meta.combat.dead do
        nil
      else
        if Combat.fighting?(target.meta.combat) do
          case find_character(targets, competitor_id(target)) do
            nil ->
              nil

            competitor ->
              if nation_of(competitor) == "日本" do
                {target, competitor}
              else
                nil
              end
          end
        else
          nil
        end
      end
    end)
  end

  # LPC query_competitor()：玩家侧 meta.attack_competitor，NPC 侧 combat.competitor
  defp competitor_id(%{meta: meta}) do
    Map.get(meta, :attack_competitor) ||
      case Map.get(meta, :combat) do
        %{competitor: value} -> value
        _ -> nil
      end
  end

  defp find_character(_targets, nil), do: nil

  defp find_character(targets, id) when is_binary(id) do
    Enum.find(targets, fn target -> target.id == id end)
  end

  defp find_character(_targets, _), do: nil

  # LPC query("nation")：LPC set() 属性 → meta.env
  defp nation_of(%{meta: meta}) do
    env = Map.get(meta, :env) || %{}
    Map.get(env, "nation") || Map.get(env, :nation)
  end

  defp gender_of(%{meta: meta}) do
    env = Map.get(meta, :env) || %{}
    Map.get(env, "gender") || Map.get(env, :gender) || Map.get(meta, :gender)
  end

  defp run_attacks(conn, _attacker, _victim, rounds) when rounds <= 0, do: conn

  defp run_attacks(conn, attacker, victim, rounds) do
    rng = &:rand.uniform/1
    attacker_fighter = Fighter.from_character(attacker)
    victim_fighter = Fighter.from_character(victim)

    {total_damage, total_wounded, segments} =
      Enum.reduce(1..rounds, {0, 0, []}, fn _, {dmg_acc, wound_acc, seg_acc} ->
        round = Engine.attack_round(attacker_fighter, victim_fighter, rng: rng)
        {dmg_acc + round.damage, wound_acc + round.wounded, seg_acc ++ round.segments}
      end)

    # 伤害结算到受击方（同 sanjue 等多段 do_attack 的既有做法：qi 伤/创）
    # LPC `receive_damage`/`receive_wound` 空覆写 NPC（damage_immune）免疫
    victim =
      case victim.meta do
        %{damage_immune: true} ->
          victim

        meta ->
          vitals =
            meta.vitals
            |> Vitals.damage(:qi, total_damage)
            |> Vitals.wound(:qi, total_wounded)

          %{victim | meta: %{meta | vitals: vitals}}
      end

    text =
      segments
      |> IO.iodata_to_binary()
      |> Messages.interpolate(n1: attacker.name, n2: victim.name)

    conn = Broadcast.publish(conn, text)

    put_character(conn, victim)
  end

  @impl true
  def perform_list() do
    %{}
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # int valid_learn(object me)
  # {
  #         return 1;
  # }
  #
  # void do_effect(object me)
  # {
  #         object *obs;
  #         object attacker;
  #         object target;
  #         string msg;
  #         int lvl;
  #         int i;
  #
  #         lvl = me->query_skill("chinese-anthem", 1);
  #
  #         if (lvl < 200) return;
  #
  #         // special effort
  #         target = 0;
  #         attacker = 0;
  #         obs = all_inventory(environment(me));
  #         for (i = 0; i < sizeof(obs); i++)
  #         {
  #         if (obs[i] == me || ! living(obs[i]))
  #             continue;
  #
  #                 if (obs[i]->is_fighting() && (target = obs[i]->query_competitor()) &&
  #                     target->query("nation") == "日本")
  #                 {
  #                         attacker = obs[i];
  #                         break;
  #                 }
  #     }
  #
  #         message("vision", HIY "你听了这首慷慨激昂的国歌，不禁激"
  #                 "动万分，说不出的兴奋。\n" NOR, obs, ({ me }));
  #         tell_object(me, HIY "你演奏完了这首慷慨激昂的国歌，不禁激"
  #                 "动万分，说不出的兴奋。\n" NOR);
  #         if (attacker)
  #         {
  #                 if (attacker->query("gender") == "女性")
  #                         msg = HIR "\n一时间$N" HIR "不觉是心潮澎湃，不能"
  #                               "自已，杏目圆睁，口中一声娇喝：“倭贼！受死吧！”\n" NOR;
  #                 else
  #                         msg = HIR "\n一时间$N" HIR "不觉是热血沸腾，对$n"
  #                               HIR "大喝道：“东洋倭贼，还不受死？”\n" NOR;
  #                 message_vision(msg, attacker, target);
  #
  #                 i = (lvl - 200) / 10;
  #                 if (i > 10) i = 10;
  #                 while (i--)
  #                         COMBAT_D->do_attack(attacker, target, attacker->query_temp("weapon"), 0);
  #         }
  # }
end
