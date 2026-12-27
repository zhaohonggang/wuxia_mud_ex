defmodule Kantele.World.Trap.GuiyunGuards do
  @moduledoc """
  归云庄三间房的 `valid_leave`（`d/guiyun/damen.c`、`huating.c`、`huayuan.c`）：

  ```c
  // damen.c：非桃花岛、无 marks/guiyun、向 in 且家丁在场 → 拒
  if ((!myfam || myfam["family_name"] != "桃花岛") &&
      !me->query_temp("marks/guiyun") && dir == "in" &&
      objectp(present("jia ding", environment(me))))
      return notify_fail("家丁做了个揖，说道：尊驾与敝庄素无往来，庄主不见外客，还是请回吧。\n");

  // huating.c：非桃花岛不得向 east/west；男性住东厢、女性住西厢
  if ((!myfam || myfam["family_name"] != "桃花岛") && (dir == "east" || dir == "west"))
      return notify_fail("归云庄不留外客，你不能住在这里！\n");
  if (me->query("gender") != "男性" && dir == "east")
      return notify_fail("男女有别，请到对面住！\n");
  if (me->query("gender") != "女性" && dir == "west")
      return notify_fail("男女有别，请到对面住！\n");

  // huayuan.c：非桃花岛不得向 east（练功房）
  if ((!myfam || myfam["family_name"] != "桃花岛") && (dir == "east"))
      return notify_fail("归云庄不留外客，你不能往那里走！\n");
  ```

  原 UCL 三条写好 `condition` 但均为 LPC 表达式（`LpcCondition` 无法求值），
  改为 trap 函数引用，由本模块判定。家丁在场判定走「房间内运行期 NPC」，
  由 `room.ex::check_traps/4` 注入只读视图提供（同 #36 的亲兵守卫）。
  """

  @family "桃花岛"
  @guard "jia ding"

  @damen_deny "家丁做了个揖，说道：尊驾与敝庄素无往来，庄主不见外客，还是请回吧。\n"
  @huating_outsider "归云庄不留外客，你不能住在这里！\n"
  @huating_gender "男女有别，请到对面住！\n"
  @huayuan_outsider "归云庄不留外客，你不能往那里走！\n"

  def damen(%{meta: meta} = mover, dir, room) do
    temp = Map.get(meta, :temp) || %{}
    admitted? = truthy?(Map.get(temp, "marks/guiyun"))

    cond do
      dir != "in" -> {:allow, []}
      family_name(mover) == @family -> {:allow, []}
      admitted? -> {:allow, []}
      not guard_present?(room, @guard) -> {:allow, []}
      true -> {:block, @damen_deny, []}
    end
  end

  def damen(_mover, _dir, _room), do: {:allow, []}

  def huating(mover, dir) do
    cond do
      dir in ["east", "west"] and family_name(mover) != @family ->
        {:block, @huating_outsider, []}

      dir == "east" and gender_of(mover) != "男性" ->
        {:block, @huating_gender, []}

      dir == "west" and gender_of(mover) != "女性" ->
        {:block, @huating_gender, []}

      true ->
        {:allow, []}
    end
  end

  def huayuan(mover, dir) do
    if dir == "east" and family_name(mover) != @family,
      do: {:block, @huayuan_outsider, []},
      else: {:allow, []}
  end

  defp family_name(%{meta: meta}) do
    case Map.get(meta, :family) do
      family when is_map(family) -> Map.get(family, :name)
      family when is_binary(family) -> family
      _ -> nil
    end
  end

  defp family_name(_), do: nil

  defp gender_of(%{meta: meta}) do
    env = Map.get(meta, :env) || %{}
    Map.get(env, "gender") || Map.get(env, :gender) || Map.get(meta, :gender)
  end

  defp gender_of(_), do: nil

  defp truthy?(false), do: false
  defp truthy?(nil), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp guard_present?(room, guard_name) do
    characters = Map.get(room, :characters) || []
    characters = if is_map(characters), do: Map.values(characters), else: characters

    Enum.any?(characters, fn c ->
      Map.get(c, :name) == guard_name or
        guard_name in (Map.get(c, :aliases) || []) or
        guard_name in (Map.get(Map.get(c, :meta) || %{}, :aliases) || [])
    end)
  end
end
