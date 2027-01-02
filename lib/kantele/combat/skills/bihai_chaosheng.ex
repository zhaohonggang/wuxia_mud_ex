defmodule Kantele.Combat.Skills.BihaiChaosheng do
  @moduledoc """
  武学实装「bihai-chaosheng」（源 bihai-chaosheng.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/bihai_chaosheng/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.Combat.Broadcast
  alias Kantele.World.Room

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  @impl true
  def id(), do: "bihai-chaosheng"

  @impl true
  def valid_enable(usage), do: usage in ["chuixiao-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 20, neili: 0}

  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_xiao()` 的箫，
  # practice_check/1 仅持 character 快照、拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 30 ->
        {:error, "你现在口干舌燥，实在是太累了。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 bihai-chaosheng.c）
  @impl true
  def valid_learn(stats, _character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "chuixiao-jifa") < 100 ->
        {:error, "你的吹萧技法水平不够，还是先练好再说吧！\n"}

      Stats.skill(stats, "chuixiao-jifa") < lvl ->
        {:error, "你的吹萧技法水平有限，无法领会更精妙的碧海潮生曲。\n"}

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
  # 对应 LPC bihai-chaosheng.c do_effect(object me)
  # 由 ItemActions.Play.maybe_do_effect/3 调用，对房间内所有目标施加
  # 精气（jing）范围伤害与创伤。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, character) do
    stats = character.meta.stats
    vitals = character.meta.vitals

    # LPC: lvl = me->query_skill("chuixiao-jifa", 1) / 2 +
    #             me->query_skill("bihai-chaosheng", 1);
    lvl = div(Stats.skill(stats, "chuixiao-jifa"), 2) + Stats.skill(stats, id())

    # LPC: if (environment(me)->query("no_fight")
    #          || environment(me)->query("skybook")
    #          || lvl < 150) return;
    room = Map.get(character.meta, :room, %{})

    if Map.get(room, :no_fight, false) or
         Map.get(room, :skybook, false) or
         lvl < 150 do
      conn
    else
      # LPC: lvl = lvl / 5 + me->query_skill("force");
      #      lvl /= 2;
      lvl = div(div(lvl, 5) + Stats.skill(stats, "force"), 2)

      my_max_neili = vitals.max_neili
      my_bihai = Stats.skill(stats, id())

      # LPC: obs = all_inventory(environment(me));
      targets = Room.characters_for_conn(conn)

      conn =
        Enum.reduce(targets, conn, fn target, acc ->
          # LPC: if (! obs[i]->is_character() || obs[i] == me || ! living(obs[i]))
          #               continue;
          if target.id == character.id or target.meta.combat.dead do
            acc
          else
            # LPC: if ((int)obs[i]->query_condition("die_guard")) continue;
            # Elixir: 死亡保护以 PlayerMeta.get_temp(meta, "guard_death") 记录
            if PlayerMeta.get_temp(target.meta, "guard_death") == 1 do
              acc
            else
              # LPC: if (me->query_skill("bihai-chaosheng") * 2 / 3 <
              #             obs[i]->query_skill("bihai-chaosheng")) continue;
              if div(my_bihai * 2, 3) <
                   Stats.skill(target.meta.stats, "bihai-chaosheng") do
                acc
              else
                # LPC: if (lvl + random(lvl) < obs[i]->query_skill("force"))
                #        { tell_object(...); continue; }
                if lvl + :rand.uniform(lvl) <
                     Stats.skill(target.meta.stats, "force") do
                  Broadcast.publish(
                    acc,
                    "你听了心中不禁微微一动，发现这曲子颇有奥妙之处。\n",
                    n2: target.name
                  )
                else
                  # LPC: damage = me->query("max_neili") -
                  #            obs[i]->query("max_neili");
                  damage = my_max_neili - target.meta.vitals.max_neili

                  # LPC: if (damage < 500) { tell_object(...); continue; }
                  if damage < 500 do
                    Broadcast.publish(
                      acc,
                      "你忽然觉得一阵迷乱，连忙运了一口气，才清醒过来。\n",
                      n2: target.name
                    )
                  else
                    # LPC: damage /= 10;
                    damage = div(damage, 10)

                    # LPC: obs[i]->receive_damage("jing", damage, me);
                    #      obs[i]->receive_wound("jing", damage / 3, me);
                    # LPC `receive_damage`/`receive_wound` 空覆写 NPC（damage_immune）免疫
                    target =
                      case target.meta do
                        %{damage_immune: true} ->
                          target

                        meta ->
                          target_vitals =
                            meta.vitals
                            |> Vitals.damage(:jing, damage)
                            |> Vitals.wound(:jing, div(damage, 3))

                          %{target | meta: %{meta | vitals: target_vitals}}
                      end

                    acc = put_character(acc, target)

                    # LPC: me->want_kill(obs[i]); me->fight_ob(obs[i]); obs[i]->kill_ob(me);
                    combat = Combat.want_kill(character.meta.combat, target.id)
                    combat = Combat.add_enemy(combat, ref(target))
                    combat = Combat.kill_ob(target.meta.combat, ref(character))
                    character = %{character | meta: %{character.meta | combat: combat}}
                    acc = put_character(acc, character)

                    # LPC: tell_object(obs[i],
                    #              "你只觉得心迷神乱，忍不住要翩翩起舞……\n");
                    Broadcast.publish(
                      acc,
                      "你只觉得心迷神乱，忍不住要翩翩起舞……\n",
                      n2: target.name
                    )
                  end
                end
              end
            end
          end
        end)

      # 恢复行动方作为 conn 的更新角色（do_play 期望 conn.private.update_character
      # 为行动方本人）
      conn = put_character(conn, character)

      conn
    end
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # void do_effect(object me)
  # {
  #         object *obs;
  #         int lvl;
  #         int i;
  #         int damage;
  # 
  #         lvl = me->query_skill("chuixiao-jifa", 1) / 2 +
  #               me->query_skill("bihai-chaosheng", 1);
  # 
  #         if (environment(me)->query("no_fight")
  #            || environment(me)->query("skybook")
  #            || lvl < 150)
  #                 return;
  # 
  #         lvl = lvl / 5 + me->query_skill("force");
  #         lvl /= 2;
  # 
  #         // special effort
  #         obs = all_inventory(environment(me));
  #         for (i = 0; i < sizeof(obs); i++)
  #         {
  #                 if (! obs[i]->is_character() || obs[i] == me || ! living(obs[i]))
  #                         continue;
  # 
  #                 // 被死亡保护的玩家不受伤害
  #                 if ((int)obs[i]->query_condition("die_guard"))
  #                         continue;
  # 
  #                 if (me->query_skill("bihai-chaosheng") * 2 / 3 <
  #                     obs[i]->query_skill("bihai-chaosheng"))
  #                         continue;
  # 
  #                 if (lvl + random(lvl) < obs[i]->query_skill("force"))
  #                 {
  #                         tell_object(obs[i], HIM "你听了心中不禁微微一动，发现这曲子颇有奥妙之处。\n" NOR);
  #                         continue;
  #                 }
  # 
  #                 damage = me->query("max_neili") - obs[i]->query("max_neili");
  #                 if (damage < 500)
  #                 {
  #                         tell_object(obs[i], HIM "你忽然觉得一阵迷乱，连忙运了一口气，才清醒过来。\n" NOR);
  #                         continue;
  #                 }
  # 
  #                 damage /= 10;
  #                 me->want_kill(obs[i]);
  #                 me->fight_ob(obs[i]);
  #                 obs[i]->kill_ob(me);
  #                 obs[i]->receive_damage("jing", damage, me);
  #                 obs[i]->receive_wound("jing", damage / 3, me);
  #                 
  #                 tell_object(obs[i], HIM "你只觉得心迷神乱，忍不住要翩翩起舞……\n" NOR);
  #         }
  # }

  # 构建攻击者 ref，供 Combat.kill_ob / add_enemy 使用（与 LPC previous_object/this_object 语义对齐）
  defp ref(character) do
    %{
      id: character.id,
      pid: character.pid,
      name: character.name,
      room_id: character.room_id
    }
  end
end
