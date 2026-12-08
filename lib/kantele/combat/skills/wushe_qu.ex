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

  alias Kantele.Character.NPCConfig
  alias Kantele.Character.Stats
  alias Kantele.World.Room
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

      true ->
        :ok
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
  # ## 数据来源
  #
  # - `quarrys`：UCL 房间的 `state.quarrys`（14 个 LPC 房间的回填，见
  #   `data/world/{baituo,city,hengyang,huanghe,shenfeng}.ucl`）。装载期
  #   `Loader.parse_state_value/1` 把 UCL 的对象数组还原成 `%{"键" => 权重}`
  #   ——LPC `mapp(env->query("quarrys"))` 的形态。
  # - 蛇模板：`/clone/beast/<key>.c` 的 11 份移植落在 `clone_lib` 区的
  #   `characters`（无 `room_characters`，故不会被世界启动流程实例化，只作模板库），
  #   运行时用 `Kantele.World.find_npc_definition("clone_lib:<key>")` 取原型。
  #
  # ## 仍未移植（LPC 侧存在、ex 侧缺口）
  #
  # 1. `poison-supply` 条件守护进程的「过一段时间恢复 supply 毒液」定时器：
  #    LPC 侧源码不在可读 LPC 中（仅 snake.c / worm.c 两处 apply_condition 调用点），
  #    ex 按同仓 `shedu_qiqiao/liandu.ex` 先例只落 `meta.temp` 标记，不发明定时器。
  #    `hit_ob()` 蛇毒注入已由 `Kantele.Combat.SnakeVenom` 接通，`init()` 的自动
  #    `kill_ob`（`shedu-qiqiao < 100` 且身上无雄黄）由 `Kantele.World.SnakeInit` 接通。
  # 2. `snake.c die()` 的 `GIFT_D->delay_bonus` 经验/潜能奖励已由
  #    `Kantele.Combat.SnakeReward` 计算，并经 `combat/enemy-died` 与常规击杀
  #    奖励同通道落地；仍严格保留 LPC 的 owner / combat_exp <= 500000 门槛。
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
    if no_fight?(character, room) do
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

          character = %{
            character
            | meta: %{character.meta | vitals: %{vitals | neili: vitals.neili - cost}}
          }

          conn = put_character(conn, character)

          quarrys = quarrys_for(character, room)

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

              case spawn_snake(snake_key, lvl, character.room_id) do
                {:ok, snake_name} ->
                  Helpers.render_to_player(conn, spawn_message(snake_name))

                :error ->
                  # LPC: if (! objectp(snake) || ! snake->is_snake()) { write("...似乎没有什么蛇出来。\n"); return; }
                  Helpers.render_to_player(conn, "你弹了半天，但是似乎没有什么蛇出来。\n")
              end
            end
          end
      end
    end
  end

  # LPC `env->query("no_fight")`：房间 flags 里的 no_fight（`Room.flag?/2`）。
  # 单测可注入 `meta.room = %{no_fight: true}` 免造真房间进程。
  defp no_fight?(character, room) do
    Map.get(room, :no_fight) == true or Room.flag?(character.room_id, "no_fight")
  end

  # LPC `env->query("quarrys")`：房间 `state.quarrys`（装载期已归一为 map）。
  defp quarrys_for(character, room) do
    case Map.get(room, :quarrys) do
      nil -> Room.get_state_by_id(character.room_id, "quarrys")
      value -> value
    end
  end

  # LPC: catch(snake = new("/clone/beast/" + st[i]));
  #      if (! objectp(snake) || ! snake->is_snake()) { ...失败文案... }
  #      snake->add("snake_poison/level" + random(lvl / 5));
  #      snake->move(env);
  #      write(HIR "你弹了一曲，只听一阵嗤嗤做响，一条" + snake->name() +
  #            HIR "从草丛中窜了出来。\n" NOR);
  #
  # `opts[:spawn_hook]`（`(key, lvl) -> {:ok, name} | :error`）供单测替身，
  # 与 `Kantele.World.XiakedaoHiredHelper.spawn/3` 同一约定。
  @doc false
  def spawn_snake(key, lvl, room_id, opts \\ []) do
    case Keyword.get(opts, :spawn_hook) do
      fun when is_function(fun, 2) -> normalize_spawn(fun.(key, lvl))
      _ -> do_spawn_snake(key, lvl, room_id)
    end
  end

  defp normalize_spawn({:ok, name}) when is_binary(name), do: {:ok, name}
  defp normalize_spawn(_), do: :error

  defp do_spawn_snake(key, lvl, room_id) do
    with true <- is_binary(key) and key != "",
         true <- is_binary(room_id) and room_id != "",
         %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition("clone_lib:" <> key),
         true <- snake?(proto),
         {:ok, snake} <- start_snake(proto, room_id, lvl) do
      {:ok, snake.name}
    else
      _ -> :error
    end
  end

  # LPC `snake->is_snake()`（inherit/char/snake.c）。模板侧落成 env 标记
  # `"is_snake" => 1`：非蛇类猎物（tu/ji/pao/hu/...）因此被拒，与 LPC 一致。
  @doc false
  def snake?(proto) do
    Map.get(Map.get(proto.meta, :env) || %{}, "is_snake") == 1
  end

  defp start_snake(proto, room_id, lvl) do
    zone_id = room_id |> String.split(":") |> hd()

    with sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)) do
      snake = clone_snake(proto, room_id, zone_id, lvl)

      case start_character(snake, sup) do
        {:ok, _pid} -> {:ok, snake}
        _ -> :error
      end
    else
      _ -> :error
    end
  end

  # `new()` 出一个新实例：换唯一 id、落房间、写毒液等级。
  # 保留原型的 `meta.combat`（`set_temp("apply/...")` 在装载期已折进
  # `combat.temp`，重置成 `Combat.new/0` 会把蛇的 apply 全丢掉）。
  defp clone_snake(proto, room_id, zone_id, lvl) do
    combat_config =
      case Map.get(proto.meta, :combat_config) do
        %NPCConfig{} = cfg -> %{cfg | spawn_room_id: room_id}
        _ -> %NPCConfig{attitude: "aggressive", spawn_room_id: room_id}
      end

    %{
      proto
      | id: Kalevala.Character.generate_id(),
        room_id: room_id,
        meta: %{
          proto.meta
          | zone_id: zone_id,
            combat_config: combat_config,
            env: boost_poison(Map.get(proto.meta, :env) || %{}, lvl)
        }
    }
  end

  # LPC `snake->add("snake_poison/level" + random(lvl / 5))`。
  # LPC 的 `random(0)` 取 0，故 `div(lvl, 5) == 0` 时不加。
  @doc false
  def boost_poison(env, lvl) do
    add = if div(lvl, 5) > 0, do: :rand.uniform(div(lvl, 5)) - 1, else: 0
    Map.update(env, "snake_poison/level", add, &(&1 + add))
  end

  defp start_character(snake, supervisor) do
    Kalevala.World.start_character(snake,
      supervisor_name: supervisor,
      communication_module: Kantele.Communication,
      initial_controller: Kantele.Character.SpawnController,
      quit_view: {Kantele.Character.QuitView, "disconnected"}
    )
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  @doc false
  def spawn_message(snake_name) do
    "你弹了一曲，只听一阵嗤嗤做响，一条#{snake_name}从草丛中窜了出来。\n"
  end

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
