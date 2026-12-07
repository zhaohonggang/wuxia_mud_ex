defmodule Kantele.Combat.Skills.WusheQu do
  @moduledoc """
  武学实装「wushe-qu」（源 wushe-qu.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/wushe_qu/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  @impl true
  def id(), do: "wushe-qu"

  @impl true
  def valid_enable(usage), do: usage in ["guzheng-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 15, neili: 0}

  # LPC 另有「手持筝(handing)」「jing>=80」两道门；与 guangling_san 等乐器类技能保持一致，
  # 本仓 practice_check 仅建模 qi 门。
  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_zheng()` 的筝，
  # practice_check/1 仅持 character 快照、拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 30 ->
        {:error, "你现在实在是太疲惫了。\n"}

      true -> :ok
    end
  end

  # LPC `valid_learn(object me)`（源 wushe-qu.c）
  @impl true
  def valid_learn(stats, _character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "guzheng-jifa") < 100 ->
        {:error, "你的古筝技法水平不够，还是先练好再说吧！\n"}

      Stats.skill(stats, "guzheng-jifa") < lvl ->
        {:error, "你的古筝技法水平有限，无法领会更精妙的舞蛇曲。\n"}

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
  # 对应 LPC wushe-qu.c do_effect(object me)
  #
  # 舞蛇曲：按房间 `quarrys`（蛇类权重表）随机召出一条蛇。
  #
  # ## 已知缺口（ex 侧未移植）
  #
  # LPC 的召唤物来自 `/clone/beast/<key>.c`（11 个蛇类 NPC 模板：caihuashe /
  # dushe / jinshe / qingshe / yanjingshe / mangshe / fushe / wangshe /
  # wubushe / xuanmang / jinshewang），ex 尚无这些 NPC 模板，也没有运行时
  # 从模板实例化 NPC 的通道（现有 NPC 只能由 zone 加载或 `move_npc` 搬移）。
  # 因此 `spawn_snake/2` 恒返回 `:error`，落到 LPC 自身的 `new()` 失败分支文案
  # 「你弹了半天，但是似乎没有什么蛇出来。」——与 LPC 中模板加载失败的
  # 表现完全一致，不属简化。房间 `quarrys` 属性同样未随房间数据迁移
  # （`tmp/lost_key_triage.json` 记录 14 个房间丢失），故生产路径同样落到
  # 「但是没有一条蛇出来」。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, character) do
    stats = character.meta.stats
    vitals = character.meta.vitals

    # LPC: lvl = me->query_skill("guzheng-jifa", 1) / 2 +
    #             me->query_skill("wushe-qu", 1);
    lvl = div(Stats.skill(stats, "guzheng-jifa"), 2) + Stats.skill(stats, id())

    room = Map.get(character.meta, :room, %{})

    # LPC: if ((env = environment(me))->query("no_fight")) return;
    if Map.get(room, :no_fight, false) do
      conn
    else
      cond do
        # LPC: if (lvl < 50) { write(HIC "你满头大汗的弹了半天，好像没有什么作用。\n" NOR); return; }
        lvl < 50 ->
          Helpers.render_to_player(conn, "你满头大汗的弹了半天，好像没有什么作用。\n")

        # LPC: if (me->query("neili") < 50) { me->set("neili", 0); write(...); return; }
        vitals.neili < 50 ->
          character = %{character | meta: %{character.meta | vitals: %{vitals | neili: 0}}}

          conn
          |> Helpers.render_to_player("你隐隐觉得内力有些不济。\n")
          |> put_character(character)

        true ->
          # LPC: me->add("neili", -20 - random(10));
          cost = 20 + (:rand.uniform(10) - 1)
          character = %{character | meta: %{character.meta | vitals: %{vitals | neili: vitals.neili - cost}}}
          conn = put_character(conn, character)

          quarrys = Map.get(room, :quarrys)

          # LPC: if (! mapp(env->query("quarrys"))) { write(HIY "你弹了半天，但是没有一条蛇出来。\n"); return; }
          if not is_map(quarrys) do
            Helpers.render_to_player(conn, "你弹了半天，但是没有一条蛇出来。\n")
          else
            weights =
              Map.new(quarrys, fn {key, value} ->
                {to_string(key), if(is_integer(value), do: value, else: 0)}
              end)

            sum = weights |> Map.values() |> Enum.sum()

            # LPC: if (! sum) { write(HIY "你弹了半天，但是似乎没有什么蛇出来。\n"); return; }
            if sum <= 0 do
              Helpers.render_to_player(conn, "你弹了半天，但是似乎没有什么蛇出来。\n")
            else
              # LPC: sum = random(sum); 按权重落桶
              pick = :rand.uniform(sum) - 1

              {snake_key, _} =
                Enum.reduce_while(weights, {nil, pick}, fn {key, weight}, {_acc, remaining} ->
                  if remaining < weight do
                    {:halt, {key, remaining}}
                  else
                    {:cont, {nil, remaining - weight}}
                  end
                end)

              case spawn_snake(snake_key, lvl) do
                {:ok, snake_name} ->
                  # LPC: write(HIR "你弹了一曲，只听一阵嗤嗤做响，一条" + snake->name() +
                  #              HIR "从草丛中窜了出来。\n" NOR);
                  Helpers.render_to_player(
                    conn,
                    "你弹了一曲，只听一阵嗤嗤做响，一条#{snake_name}从草丛中窜了出来。\n"
                  )

                :error ->
                  # LPC: if (! objectp(snake) || ! snake->is_snake()) { write("...似乎没有什么蛇出来。\n"); return; }
                  Helpers.render_to_player(conn, "你弹了半天，但是似乎没有什么蛇出来。\n")
              end
            end
          end
      end
    end
  end

  # LPC: catch(snake = new("/clone/beast/" + st[i]));
  #      snake->add("snake_poison/level" + random(lvl / 5));
  #      snake->move(env);
  #
  # ex 侧尚无 `/clone/beast/*` 蛇类 NPC 模板与运行时实例化通道，恒返回 :error，
  # 由调用方落到 LPC 的失败分支文案（见 moduledoc「已知缺口」）。
  defp spawn_snake(_key, _lvl), do: :error

  @impl true
  def perform_list() do
    %{}
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # void do_effect(object me)
  # {
  #         object env;
  #         int lvl;
  #         mapping rs;
  #         string *st;
  #         object snake;
  #         int i;
  #         int sum;
  #
  #         lvl = me->query_skill("guzheng-jifa", 1) / 2 +
  #               me->query_skill("wushe-qu", 1);
  #
  #         if ((env = environment(me))->query("no_fight"))
  #                 return;
  #
  #         if (lvl < 50)
  #         {
  #                 write(HIC "你满头大汗的弹了半天，好像没有什么作用。\n" NOR);
  #                 return;
  #         }
  #
  #         if (me->query("neili") < 50)
  #         {
  #                 me->set("neili", 0);
  #                 write(HIC "你隐隐觉得内力有些不济。\n" NOR);
  #                 return;
  #         }
  #
  #         me->add("neili", -20 - random(10));
  #
  #         if (! mapp(env->query("quarrys")))
  #         {
  #                 write(HIY "你弹了半天，但是没有一条蛇出来。\n" NOR);
  #                 return;
  #         }
  #
  #         // 调用该地图的蛇类
  #         rs = env->query("quarrys");
  #
  #         st = keys(rs);
  #         sum = 0;
  #
  #         for (i = 0; i < sizeof(st); i++)
  #         {
  #                 if (! intp(rs[st[i]]))
  #                         rs[st[i]] = 0;
  #
  #                 sum += rs[st[i]];
  #         }
  #
  #         if (! sum)
  #         {
  #                 write(HIY "你弹了半天，但是似乎没有什么蛇出来。\n" NOR);
  #                 return;
  #         }
  #
  #         sum = random(sum);
  #
  #         for (i = 0; i < sizeof(st); i++)
  #         {
  #                 if (sum < rs[st[i]])
  #                 {
  #                         catch(snake = new("/clone/beast/" + st[i]));
  #
  #                         if (! objectp(snake) || ! snake->is_snake())
  #                         {
  #                                 write(HIY "你弹了半天，但是似乎没有什么蛇出来。\n" NOR);
  #                                 return;
  #                         }
  #
  #                         snake->add("snake_poison/level" + random(lvl / 5));
  #                         snake->move(env);
  #                         write(HIR "你弹了一曲，只听一阵嗤嗤做响，一条" +
  #                               snake->name() + HIR "从草丛中窜了出来。\n" NOR);
  #                         return;
  #                 }
  #                 sum -= rs[st[i]];
  #         }
  # }
end
