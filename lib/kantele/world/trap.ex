defmodule Kantele.World.Trap do
  @moduledoc """
  带副作用的出口陷阱（LPC 里那几个不是纯谓词的自定义函数）

  `Kantele.World.LpcCondition` 是**纯判定**：`check/2` 只返回
  `{:block, msg}` / `:allow`，房间进程也改不了玩家 meta。但 LPC 的
  valid_leave 里有三类函数会改玩家状态并强制传送：

    - `check_out(me)`    d/shaolin/wuxing*.c 五行迷宫（5 个房间）
    - `check_dirs(me,dir)`  d/shaolin/bagua.h 八卦阵（8 个房间，共享头文件、规则一致）
    - `ob->refuse(me)`   d/city/underlt.c 擂台（5 个房间，4 个可达）

  它们被 `LpcCondition.enforceable?/1` 判为不可执行，条件原文保留、**不拦** ——
  于是一律 fail-open，陷阱完全不生效（见 docs/ucl-comment-todo.zh-CN.md 四、C）。

  这里把「判定」和「副作用」拆开：

    * `evaluate/3` **纯函数**：只读玩家的 temp，算出该走哪些副作用，返回
      `{:allow, effects}` 或 `{:block, msg, effects}`。房间进程调用它。
    * effects 是**数据**，由 `Kantele.World.Room.TrapEffectEvent` 下发给角色进程
      去真正改 meta / 扣血 / 传送（`Kantele.Character.TrapEvent`）。

  为什么不直接在房间进程里改：meta 只有角色进程能安全地改并落盘
  （`Kantele.Character.Records.save/1`）。而房间进程**已经能读到玩家的
  meta** —— `movement_request` 的 `event.data.character` 就是完整角色，
  `check_guarders` 一直这么用。所以「读」放房间、「写」放角色，
  不需要同步 GenServer 调用（那会有死锁风险）。

  ## 与 LPC 的一个重要差异

  转换器把 `valid_leave` 里除自定义函数以外的逻辑**整段丢了**。例如
  `wuxing.c` 真实代码是：

      if (dir == "north") { count = query_temp("wuxing/水") + 1;
                            set_temp("wuxing/水", count);
                            if (check_out(me)) return notify_fail("你顺利地走出了五行迷宫。\\n"); }
      else if (dir == "west") { delete_temp("wuxing"); move(jianyu1);
                                 return notify_fail("你掉进机关，落入僧监。\\n"); }

  UCL 里只剩 `condition = "check_out(me)"` 一条 —— north 的计数和 west 的陷阱
  都不见了。所以本模块移植的是**整个 valid_leave**，不是那个谓词本身。
  """

  alias Kantele.World.Trap.Wuxing
  alias Kantele.World.Trap.ShaolinGate
  alias Kantele.World.Trap.TaohuaMaze
  alias Kantele.World.Trap.XuedaoAvalanche
  alias Kantele.World.Trap.GaochangLongRoad
  alias Kantele.World.Trap.LingjiuDamenGuard
  alias Kantele.World.Trap.LingjiuMen2Guard
  alias Kantele.World.Trap.LingzhouJiangjungateGuard
  alias Kantele.World.Trap.HuangheShamo
  alias Kantele.World.Trap.QuanzhouXijieGuard
  alias Kantele.World.Trap.GumuShandongDive
  alias Kantele.World.Trap.XueshanShenghu
  alias Kantele.World.Trap.XueshanFamilyGuard
  alias Kantele.World.Trap.XueshanBieyuan
  alias Kantele.World.Trap.SuzhouKedian
  alias Kantele.World.Trap.ZhongzhouMiaojiaHouting
  alias Kantele.World.Trap.GuiyunGuards
  alias Kantele.World.Trap.KunmingKedian
  alias Kantele.World.Trap.KunmingQinbingGuard
  alias Kantele.World.Trap.TiezhangThorns
  alias Kantele.World.Trap.TiezhangGuards
  alias Kantele.World.Trap.XiyuNanjiang
  alias Kantele.World.Trap.XiyuShamo
  alias Kantele.World.Trap.XiyuShanjiao

  @doc """
  房间 + 移动者 + 方向 -> `{:allow, effects}` | `{:block, msg, effects}`

  只挑出该房间 valid_leave 里的「陷阱型」条件来跑。

  `mover` 传的是**完整角色**（不只 meta）：`ob->refuse(me)` 要读
  `attributes["wiz_level"]` 判断巫师，而那个字段不在 meta 上。
  """
  def dispatch(room, mover, dir) do
    dispatch(Map.get(room, :exit_vetoes) || [], room, mover, dir)
  end

  defp dispatch(vetoes, room, mover, dir) when is_list(vetoes) do
    Enum.reduce_while(vetoes, {:allow, []}, fn veto, acc ->
      if direction_matches?(veto, dir) do
        case acc do
          {:block, _, _} ->
            {:halt, acc}

          {:allow, effects_so_far} ->
            case trap_condition(veto) do
              nil ->
                {:cont, acc}

              kind ->
                case run(kind, room, mover, dir) do
                  {:allow, effects} -> {:cont, {:allow, effects_so_far ++ effects}}
                  {:block, msg, effects} -> {:halt, {:block, msg, effects_so_far ++ effects}}
                end
            end
        end
      else
        {:cont, acc}
      end
    end)
  end

  # valid_leave 的 direction 字段只在对应方向生效（同 Room.apply_vetoes 口径）。
  # 同一房间可有多条同条件陷阱（如荒草路 northup + southeast 各一条荆棘），
  # 不按方向过滤会导致一次移动把每条都触发一遍（重复扣血/重复文案）。
  defp direction_matches?(veto, dir) do
    case Map.get(veto, :direction) do
      nil -> true
      "*" -> true
      "~" -> true
      ^dir -> true
      _ -> false
    end
  end

  # 识别「陷阱型」条件。**按条件原文识别**，所以不需要给房间加新字段，
  # 也不用改 data/world —— 那些条件原文一直保留着，只是以前被 enforceable? 挡掉了。
  defp trap_condition(veto) do
    case Map.get(veto, :condition) do
      c when is_binary(c) ->
        cond do
          String.contains?(c, "check_out(") -> :wuxing
          String.contains?(c, "check_dirs(") -> :bagua
          String.contains?(c, "->refuse(") -> :arena
          String.contains?(c, "shaolin_gate(") -> :shaolin_gate
          String.contains?(c, "taohua_maze(") -> :taohua_maze
          String.contains?(c, "xuedao_avalanche(") -> :xuedao_avalanche
          String.contains?(c, "gaochang_long_road(") -> :gaochang_long_road
          String.contains?(c, "lingjiu_damen_guard(") -> :lingjiu_damen_guard
          String.contains?(c, "lingjiu_men2_guard(") -> :lingjiu_men2_guard
          String.contains?(c, "lingzhou_jiangjungate_guard(") -> :lingzhou_jiangjungate_guard
          String.contains?(c, "huanghe_shamo(") -> :huanghe_shamo
          String.contains?(c, "quanzhou_xijie_guard(") -> :quanzhou_xijie_guard
          String.contains?(c, "gumu_shandong_dive(") -> :gumu_shandong_dive
          String.contains?(c, "xueshan_shenghu(") -> :xueshan_shenghu
          String.contains?(c, "xueshan_family_guard(") -> :xueshan_family_guard
          String.contains?(c, "xueshan_bieyuan(") -> :xueshan_bieyuan
          String.contains?(c, "suzhou_kedian(") -> :suzhou_kedian
          String.contains?(c, "zhongzhou_miaojia_houting(") -> :zhongzhou_miaojia_houting
          String.contains?(c, "kunming_kedian(") -> :kunming_kedian
          String.contains?(c, "kunming_qinbing_guard(") -> :kunming_qinbing_guard
          String.contains?(c, "guiyun_damen_guard(") -> :guiyun_damen_guard
          String.contains?(c, "guiyun_huating_guard(") -> :guiyun_huating_guard
          String.contains?(c, "guiyun_huayuan_guard(") -> :guiyun_huayuan_guard
          String.contains?(c, "tiezhang_thorns(") -> :tiezhang_thorns
          String.contains?(c, "tiezhang_guangchang_guard(") -> :tiezhang_guangchang_guard
          String.contains?(c, "tiezhang_shanmen_guard(") -> :tiezhang_shanmen_guard
          String.contains?(c, "xiyu_nanjiang(") -> :xiyu_nanjiang
          String.contains?(c, "xiyu_shamo(") -> :xiyu_shamo
          String.contains?(c, "xiyu_shanjiao(") -> :xiyu_shanjiao
          true -> nil
        end

      _ ->
        nil
    end
  end

  defp run(:wuxing, room, mover, dir),
    do: Wuxing.evaluate(temp_of(mover), dir, room_key(Map.get(room, :id)))

  # 八卦阵的规则八个房间一致（bagua.h 是共享头文件），所以不需要 room_key。
  defp run(:bagua, _room, mover, dir),
    do: Kantele.World.Trap.Bagua.evaluate(temp_of(mover), dir)

  #  ob->refuse(me)：LPC 里 ob 是**目标房间**（find_object(dest)），
  #  只有它定义了 refuse() 才会拒绝。这里用「目标房间有没有关闭状态」来判定，
  #  等价且不硬编码房间 id。
  defp run(:arena, room, mover, dir) do
    Kantele.World.Arena.refuse(dest_room_id(room, dir), wizard?(mover))
  end

  # 少林山门 guangchang1.c valid_leave：完整 6 分支（含戒律院副作用），
  # 由 UCL condition = "shaolin_gate(me, dir)" 触发（数据侧标记，不靠房间 id 硬编码）。
  defp run(:shaolin_gate, room, mover, dir), do: ShaolinGate.evaluate(mover, dir, room)

  # 桃花迷阵（d/taohua/tao0.c valid_leave）：非桃花岛且奇门五行 < 150 的玩家
  # 每步吃气伤，north/south 累计计数，满 30 步出阵。
  # 门派名与奇门五行等级都从完整角色的 meta 读（房间进程已持有 mover）。
  defp run(:taohua_maze, _room, mover, dir) do
    TaohuaMaze.evaluate(
      temp_of(mover),
      dir,
      family_name_of(mover),
      skill_level_of(mover, "qimen-wuxing")
    )
  end

  # 血刀道 sroad7.c 雪崩陷阱：southdown 方向触发，掷骰判定气伤/气创并
  # 强制传送到 sroad8（逃命）或 sroad5（埋没）。
  defp run(:xuedao_avalanche, _room, mover, dir),
    do: XuedaoAvalanche.evaluate(mover, dir, nil)

  defp run(:gaochang_long_road, _room, mover, dir),
    do: GaochangLongRoad.evaluate(mover, dir)

  defp run(:lingjiu_damen_guard, room, mover, dir),
    do: LingjiuDamenGuard.evaluate(mover, dir, room)

  defp run(:lingjiu_men2_guard, room, mover, dir),
    do: LingjiuMen2Guard.evaluate(mover, dir, room)

  defp run(:lingzhou_jiangjungate_guard, room, mover, dir),
    do: LingzhouJiangjungateGuard.evaluate(mover, dir, room)

  defp run(:huanghe_shamo, _room, mover, dir),
    do: HuangheShamo.evaluate(mover, dir)

  defp run(:quanzhou_xijie_guard, _room, mover, dir),
    do: QuanzhouXijieGuard.evaluate(mover, dir)

  defp run(:gumu_shandong_dive, _room, mover, dir),
    do: GumuShandongDive.evaluate(mover, dir)

  defp run(:xueshan_shenghu, _room, mover, dir),
    do: XueshanShenghu.evaluate(mover, dir)

  defp run(:xueshan_family_guard, room, mover, dir),
    do: XueshanFamilyGuard.evaluate(mover, dir, room)

  defp run(:xueshan_bieyuan, room, mover, dir),
    do: XueshanBieyuan.evaluate(mover, dir, room)

  defp run(:suzhou_kedian, _room, mover, dir),
    do: SuzhouKedian.evaluate(mover, dir)

  defp run(:zhongzhou_miaojia_houting, room, mover, dir),
    do: ZhongzhouMiaojiaHouting.evaluate(mover, dir, room)

  defp run(:kunming_kedian, _room, mover, dir),
    do: KunmingKedian.evaluate(mover, dir)

  defp run(:kunming_qinbing_guard, room, mover, dir),
    do: KunmingQinbingGuard.evaluate(mover, dir, room)

  defp run(:guiyun_damen_guard, room, mover, dir),
    do: GuiyunGuards.damen(mover, dir, room)

  defp run(:guiyun_huating_guard, _room, mover, dir),
    do: GuiyunGuards.huating(mover, dir)

  defp run(:guiyun_huayuan_guard, _room, mover, dir),
    do: GuiyunGuards.huayuan(mover, dir)

  defp run(:tiezhang_thorns, room, mover, dir),
    do: TiezhangThorns.evaluate(mover, dir, room)

  defp run(:tiezhang_guangchang_guard, room, mover, dir),
    do: TiezhangGuards.guangchang(mover, dir, room)

  defp run(:tiezhang_shanmen_guard, room, mover, dir),
    do: TiezhangGuards.shanmen(mover, dir, room)

  defp run(:xiyu_nanjiang, _room, mover, dir),
    do: XiyuNanjiang.evaluate(mover, dir)

  defp run(:xiyu_shamo, room, mover, dir),
    do: XiyuShamo.evaluate(mover, dir, room)

  defp run(:xiyu_shanjiao, _room, mover, dir),
    do: XiyuShanjiao.evaluate(mover, dir)

  defp temp_of(mover), do: Map.get(Map.get(mover, :meta) || %{}, :temp) || %{}

  # LPC `me->query("family/family_name")`：ex 落 meta.family.name。
  defp family_name_of(mover) do
    case Map.get(Map.get(mover, :meta) || %{}, :family) do
      family when is_map(family) -> Map.get(family, :name)
      family when is_binary(family) -> family
      _ -> nil
    end
  end

  # LPC `me->query_skill(skill, 1)`：ex 落 meta.stats.skills（键为横线形）。
  defp skill_level_of(mover, skill) do
    skills = Map.get(Map.get(Map.get(mover, :meta) || %{}, :stats) || %{}, :skills) || %{}

    case Map.get(skills, skill) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  # wiz_level 存在 character.attributes 上，不在 meta 里 —— 所以这里必须收
  # 完整的角色。模块是 `Kantele.Admin.Access`，函数名 `wizardp/1`（LPC 的
  # wizardp()），不是 `Kantele.Access.wizard?`（那个模块/函数不存在，
  # 但 Elixir 对未知的远程调用只在编译期给警告，很容易漏掉）。
  defp wizard?(mover) do
    Kantele.Admin.Access.wizardp(mover)
  end

  # 这次移动的目标房间 id；没有这个方向就是 nil（放行）
  defp dest_room_id(room, dir) do
    room
    |> Map.get(:exits, [])
    |> Enum.find_value(fn e -> if Map.get(e, :exit_name) == dir, do: Map.get(e, :end_room_id) end)
  end

  # 五行迷宫每个房间的规则不同（递增哪个元素、在哪个方向、机关在哪），
  # 所以必须知道**具体是哪个房间**，不能只拿 dir。
  # "shaolin:wuxing0" -> "wuxing0"。只取最后一段：五行迷宫的规则表是按
  # 房间 key 建的。之前写成两个子句（`":" <> _ = room_id` 那条并没有真正匹配上，
  # 落到了 is_binary 那条把整个 id 原样返回），于是查表全部落空、陷阱静默失效。
  defp room_key(room_id) when is_binary(room_id),
    do: room_id |> String.split(":") |> List.last()

  defp room_key(_), do: nil
end
