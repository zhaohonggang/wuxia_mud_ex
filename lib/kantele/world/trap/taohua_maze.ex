defmodule Kantele.World.Trap.TaohuaMaze do
  @moduledoc """
  桃花迷阵（`d/taohua/tao0.c` 的 `valid_leave`）。

  LPC 原文（逐行对应）：

      int valid_leave(object me, string dir)
      {
              int total_steps;

              if (me->query("family/family_name") == "桃花岛"
                 || me->query_skill("qimen-wuxing") >= 150)
          {
              total_steps = 1;
              } else
          {
                  me->receive_damage("qi", 15);
                  me->receive_wound("qi", 15);
                  message_vision(HIM "\\n突然间一阵桃花瓣象雨点般疾"
                         "射$N" HIM "。\\n\\n" NOR, me);

              total_steps = 30;
          }

          if (dir == "north")
                      me->add_temp("taohua/steps",1);

          if (dir == "south")
                      me->add_temp("taohua/steps",-1);

          if (me->query_temp("taohua/steps") == total_steps)
              {
                       me->move(__DIR__"tao_in");
                      me->delete_temp("taohua/steps");
                      write(HIC "\\n你走了半天，终于走出了桃花迷阵。\\n\\n" NOR);
                 return -1;
              }

              if (me->query_temp("taohua/steps") == - total_steps)
              {
              me->move(__DIR__"tao_out");
                      me->delete_temp("taohua/steps");
                      write(HIC "\\n你走了半天，终于走出了桃花迷阵。\\n\\n" NOR);
              return -1;
               }

              return ::valid_leave(me,dir);
      }

  要点：

    * **桃花岛弟子** 或 **奇门五行 >= 150** 的玩家 `total_steps = 1`，走一步即出阵；
    * 其余玩家每走一步（四个方向都算）都吃 15 点气伤 + 15 点气创，并广播花瓣袭人；
    * `north` 让 `taohua/steps` +1，`south` -1；`east`/`west` 不改计数；
    * 计数到达 `+total_steps` → 传送到 `taohua:tao_in`；到达 `-total_steps` → 传送到
      `taohua:tao_out`；两者都清空计数并 `write` 出阵提示（`return -1` 取消本次普通移动）。

  与五行迷宫一样，「判定」与「副作用」拆开：`evaluate/4` 只读 `temp`/门派/技能，
  返回 effects 数据，由角色进程（`Kantele.Character.TrapEvent`）落地。
  """

  @dirs ~w(east south west north)

  @escape_msg "\n你走了半天，终于走出了桃花迷阵。\n\n"

  # LPC `message_vision(HIM "\n突然间一阵桃花瓣象雨点般疾射$N" HIM "。\n\n" NOR, me)`
  # `$N` 由 `Helpers.broadcast_vision/4` 换成 `{npc}`，再经 VisionView 按接收者渲染。
  @petal_msg "\n突然间一阵桃花瓣象雨点般疾射$N。"

  @taohua_family "桃花岛"
  @qimen_skill "qimen-wuxing"
  @qimen_threshold 150
  @hard_total_steps 30
  @easy_total_steps 1
  @steps_key "taohua/steps"

  @doc """
  `temp` + 方向 + 门派名 + 奇门五行等级 -> `{:allow, effects}` | `{:block, msg, effects}`

  effects 交给 `Kantele.Character.TrapEvent`：

    * `{:damage, :qi, 15}` / `{:wound, :qi, 15}` —— 非桃花岛玩家每步气伤
    * `{:vision, template}` —— 花瓣袭人的房间广播（`$N` → `{npc}`）
    * `{:set_temp, "taohua/steps", n}` —— 计数
    * `{:delete_temp, "taohua/steps"}` —— 出阵清计数
    * `{:force_move, room_id}` —— 强制传送到阵口
  """
  def evaluate(temp, dir, family_name, qimen_level) do
    if dir in @dirs do
      # north/south 改计数，east/west 只吃伤害；四者都算「走一步」。
      walk(temp, dir, family_name, qimen_level)
    else
      # up/down 等非迷阵方向：LPC 里不触发任何逻辑，交给 ::valid_leave。
      {:allow, []}
    end
  end

  defp walk(temp, dir, family_name, qimen_level) do
    easy? =
      family_name == @taohua_family or
        (is_integer(qimen_level) and qimen_level >= @qimen_threshold)

    total_steps = if easy?, do: @easy_total_steps, else: @hard_total_steps

    # 非桃花岛：每一步都吃气伤 + 气创 + 花瓣广播（LPC 在计数之前执行）。
    hurt_effects =
      if easy? do
        []
      else
        [{:damage, :qi, 15}, {:wound, :qi, 15}, {:vision, @petal_msg}]
      end

    current = temp_count(temp, @steps_key)

    next =
      cond do
        dir == "north" -> current + 1
        dir == "south" -> current - 1
        true -> current
      end

    cond do
      next == total_steps ->
        {:block, @escape_msg,
         hurt_effects ++ [{:delete_temp, @steps_key}, {:force_move, "taohua:tao_in"}]}

      next == -total_steps ->
        {:block, @escape_msg,
         hurt_effects ++ [{:delete_temp, @steps_key}, {:force_move, "taohua:tao_out"}]}

      next == current ->
        # east/west：只吃伤害，不改计数（LPC 也只有 north/south 改计数）。
        {:allow, hurt_effects}

      true ->
        {:allow, hurt_effects ++ [{:set_temp, @steps_key, next}]}
    end
  end

  @doc "迷阵识别的四个方向（LPC `dirs` 之外的方向直接放行）"
  def directions, do: @dirs

  # LPC `query_temp` 对缺失键返回 0
  defp temp_count(temp, key) do
    case Map.get(temp, key, 0) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
