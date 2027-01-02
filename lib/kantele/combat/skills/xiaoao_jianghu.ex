defmodule Kantele.Combat.Skills.XiaoaoJianghu do
  @moduledoc """
  武学实装「xiaoao-jianghu」（源 xiaoao-jianghu.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/xiaoao_jianghu/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Combat
  alias Kantele.Character.Combat.Buff
  alias Kantele.Combat.Broadcast
  alias Kantele.World.Room

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  # LPC call_out 单位是秒；ex 的 buff-expire 事件延迟用毫秒
  @ms_per_second 1000

  # 双人合奏的加成持续时长（LPC `call_out("remove_effect", lvl / 2, ...)`）
  @powerup_key "xajh/powerup"

  @impl true
  def id(), do: "xiaoao-jianghu"

  @impl true
  def valid_enable(usage), do: usage in ["chuixiao-jifa", "tanqin-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  # LPC 另有「手持箫/琴(handing)」「jing>=80」两道门；与 guangling_san 等乐器类技能保持一致，
  # 本仓 practice_check 仅建模 qi 门。
  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_qin()` 或
  # `valid_as_xiao()` 的乐器，practice_check/1 仅持 character 快照、
  # 拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 100 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 50 ->
        {:error, "你现在实在是太累了，练不动了。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 xiaoao-jianghu.c）
  @impl true
  def valid_learn(stats, _character) do
    cond do
      Stats.skill(stats, "tanqin-jifa") < 50 and Stats.skill(stats, "chuixiao-jifa") < 50 ->
        {:error, "你的吹萧和弹琴的技法水平都太差，还是先练好再说吧！\n"}

      Stats.skill(stats, "tanqin-jifa") < Stats.skill(stats, "qingxin-pushan") and
          Stats.skill(stats, "cuhixiao-jifa") < Stats.skill(stats, "qingxin-pushan") ->
        {:error, "在掌握更娴熟的吹萧技法或弹琴技法之前，你无法领会更精妙的笑傲江湖曲。\n"}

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
  # 歌谱技能效果钩子
  # 对应 LPC xiaoao-jianghu.c do_effect(object me) / remove_effect(ob, amount)
  #
  # LPC 用 `previous_object()` 区分「箫」与「琴」两种演奏路径（决定合奏标记
  # 键 `xajh/xiao` / `xajh/qin`），ex 由 `ItemActions.Play` 把基础技法
  # （`jifa`）作为第三参传入；未导出 do_effect/3 的技能仍走 do_effect/2。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, _character) do
    # 无基础技法上下文（LPC previous_object 不匹配时同样直接 return）
    conn
  end

  def do_effect(conn, character, jifa) do
    stats = character.meta.stats

    # LPC: lvl = me->query_skill("xiaoao-jianghu", 1); if (lvl < 100) return;
    lvl = Stats.skill(stats, id())

    cond do
      lvl < 100 ->
        conn

      # LPC: previous_object() == SKILL_D("chuixiao-jifa") → type = "xajh/xiao"; other = "xajh/qin"
      jifa == "chuixiao-jifa" ->
        run(conn, character, lvl, "xajh/xiao", "xajh/qin")

      # LPC: previous_object() == SKILL_D("tanqin-jifa") → type = "xajh/qin"; other = "xajh/qin"
      jifa == "tanqin-jifa" ->
        run(conn, character, lvl, "xajh/qin", "xajh/qin")

      # LPC: else return;
      true ->
        conn
    end
  end

  defp run(conn, character, lvl, type, other) do
    targets = Room.characters_for_conn(conn)
    now = System.system_time(:second)

    conn =
      Enum.reduce(targets, conn, fn target, acc ->
        # LPC: if (ob == me || ! ob->is_character() || ! living(ob)) continue;
        if target.id == character.id or target.meta.combat.dead do
          acc
        else
          meta = target.meta
          powerup = PlayerMeta.get_temp(meta, @powerup_key)
          last_other = PlayerMeta.get_temp(meta, other)
          player = PlayerMeta.get_temp(meta, "xajh/player")

          # LPC 中 query_temp 缺省返回 0，故 time() - 0 > 30 恒真（首次必然成立）
          last_other_ts = if is_integer(last_other), do: last_other, else: 0

          if powerup || now - last_other_ts > 30 || not is_binary(player) ||
               player == character.id do
            # 单人演奏：记录本次曲目时间与演奏者，提示「慷慨豪迈」
            meta =
              meta
              |> PlayerMeta.put_temp(type, now)
              |> PlayerMeta.put_temp("xajh/player", character.id)
              |> PlayerMeta.put_temp("xajh/player_name", character.name)

            target = %{target | meta: meta}
            acc = put_character(acc, target)

            # LPC: message("visoin", HIG "你听了" + me->name() + "的曲子，觉得非常的慷慨豪迈。\n" NOR, ob);
            Broadcast.publish(
              acc,
              "你听了#{character.name}的曲子，觉得非常的慷慨豪迈。\n",
              n2: target.name
            )
          else
            # 双人合奏：amount = min(lvl, ob force) / 6
            amount = powerup_amount(lvl, Stats.skill(meta.stats, "force"))
            partner_name = PlayerMeta.get_temp(meta, "xajh/player_name") || ""

            meta =
              meta
              |> PlayerMeta.delete_temp(other)
              |> PlayerMeta.delete_temp(type)
              |> PlayerMeta.put_temp(@powerup_key, 1)

            combat =
              meta.combat
              |> Combat.apply_temp(%{attack: amount, dodge: amount})
              |> Combat.add_buff(%Buff{
                key: @powerup_key,
                applies: %{attack: -amount, dodge: -amount},
                duration: div(lvl, 2)
              })

            meta = %{meta | combat: combat}
            target = %{target | meta: meta}
            acc = put_character(acc, target)

            schedule_remove_effect(target, lvl, amount)

            # LPC: message("vision", HIG "你听了" + me->name() + "和" + ob->query_temp("xajh/player_name") +
            #      "合奏的笑傲江湖，只觉得心潮澎湃，充满了力量。\n" NOR, ob);
            acc =
              Broadcast.publish(
                acc,
                "你听了#{character.name}和#{partner_name}合奏的笑傲江湖，只觉得心潮澎湃，充满了力量。\n",
                n2: target.name
              )

            # LPC: ob->delete_temp("xajh/player"); ob->delete_temp("xajh/player_name");
            meta =
              target.meta
              |> PlayerMeta.delete_temp("xajh/player")
              |> PlayerMeta.delete_temp("xajh/player_name")

            put_character(acc, %{target | meta: meta})
          end
        end
      end)

    # 恢复行动方作为 conn 的更新角色
    put_character(conn, character)
  end

  # LPC: amount = lvl; if (amount > ob->query_skill("force")) amount = ob->query_skill("force"); amount /= 6;
  @doc "双人合奏加成 = min(曲目等级, 对方 force) / 6（LPC amount 计算）"
  def powerup_amount(lvl, force), do: div(min(lvl, force), 6)

  # LPC: call_out("remove_effect", lvl / 2, ob, amount)
  # remove_effect 撤掉 apply/attack+apply/dodge 加成、清 powerup 标记，
  # 并 tell_object(ob, "你的心情渐渐的平息下来。\n")。
  @doc "到期事件与延迟毫秒（供测试断言，避免等待 lvl/2 秒定时器）"
  def remove_effect_event(lvl, amount) do
    event = %Kalevala.Event{
      from_pid: self(),
      topic: "combat/buff-expire",
      data: %{
        key: @powerup_key,
        applies: %{attack: -amount, dodge: -amount},
        message: "你的心情渐渐的平息下来。\n"
      }
    }

    {event, max(div(lvl, 2), 1) * @ms_per_second}
  end

  defp schedule_remove_effect(target, lvl, amount) do
    {event, delay} = remove_effect_event(lvl, amount)
    Process.send_after(target.pid, event, delay)
  end

  @impl true
  def perform_list() do
    %{}
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # void do_effect(object me)
  # {
  #         object *obs;
  #         object ob;
  #         string type;
  #         string other;
  #         int amount;
  #         int lvl;
  #         int i;
  #
  #         lvl = me->query_skill("xiaoao-jianghu", 1);
  #
  #         if (lvl < 100)
  #                 return;
  #
  #         if (previous_object() == find_object(SKILL_D("chuixiao-jifa")))
  #         {
  #                 type = "xajh/xiao";
  #                 other = "xajh/qin";
  #         } else
  #         if (previous_object() == find_object(SKILL_D("tanqin-jifa")))
  #         {
  #                 type = "xajh/qin";
  #                 other = "xajh/qin";
  #         } else
  #                 return;
  #
  #         // special effort
  #         obs = all_inventory(environment(me));
  #         for (i = 0; i < sizeof(obs); i++)
  #         {
  #                 ob = obs[i];
  #                 if (ob == me || ! ob->is_character() || ! living(ob))
  #                         continue;
  #
  #                 if (ob->query_temp("xajh/powerup") ||
  #                     time() - ob->query_temp(other) > 30 ||
  #                     ! stringp(ob->query_temp("xajh/player")) ||
  #                     ob->query_temp("xajh/player") == me->query("id"))
  #                 {
  #                         ob->set_temp(type, time());
  #                         ob->set_temp("xajh/player", me->query("id"));
  #                         ob->set_temp("xajh/player_name", me->name());
  #                         message("visoin", HIG "你听了" + me->name() +
  #                                 HIG "的曲子，觉得非常的慷慨豪迈。\n" NOR, ob);
  #                 } else
  #                 {
  #                         // 双人合奏
  #                         amount = lvl;
  #                         if (amount > ob->query_skill("force"))
  #                                 amount = ob->query_skill("force");
  #                         amount /= 6;
  #                         ob->delete_temp(other);
  #                         ob->delete_temp(type);
  #                         ob->add_temp("apply/attack", amount);
  #                         ob->add_temp("apply/dodge", amount);
  #                         ob->set_temp("xajh/powerup", 1);
  #
  #                         call_out("remove_effect", lvl / 2, ob, amount);
  #                         message("vision", HIG "你听了" + me->name() +
  #                                 HIG "和" + ob->query_temp("xajh/player_name") +
  #                                 "合奏的笑傲江湖，只觉得心潮澎湃，充满了力量。\n" NOR, ob);
  #                         ob->delete_temp("xajh/player");
  #                         ob->delete_temp("xajh/player_name");
  #                 }
  #         }
  # }
  #
  # void remove_effect(object me, int amount)
  # {
  #         if (! objectp(me))
  #                 return;
  #         if ((int)me->query_temp("xajh/powerup"))
  #         {
  #                 me->add_temp("apply/attack", -amount);
  #                 me->add_temp("apply/dodge", -amount);
  #                 me->delete_temp("xajh/powerup");
  #                 tell_object(me, "你的心情渐渐的平息下来。\n");
  #         }
  # }
end
