defmodule Kantele.World.Trap.TiezhangGuards do
  @moduledoc """
  铁掌帮两间房的 `valid_leave`（`d/tiezhang/guangchang.c`、`d/tiezhang/shanmen.c`）。

  ## 广场 `guangchang.c`

      me = this_player();
      if (dir == "northup")
      {
              if ( (string)me->query("family/family_name") != "铁掌帮"
                 & objectp(present("feng yong", environment(me)))
                 & ! me->query("move_party/绝情谷--铁掌帮", 1) )
                      return notify_fail(CYN "冯勇身形一晃，忽然挡住你，厉声说道：这位" +
                                         RANK_D->query_respect(me) + CYN "不是本帮弟子，"
                                         "休得在本帮乱闯。\\n" NOR);
      }

  注意原版用单 `&` 连接三个条件（非短路与，但三个都是纯读无副作用，等价于 `&&`）。
  `feng yong`（冯勇）在 LPC 全库没有对应 NPC 定义，因此该门禁实际恒不触发；
  这里仍按原条件完整实现（`present` 按房间运行期角色匹配 name/aliases）。

  ## 山门 `shanmen.c`

      mapping myfam;
      myfam = (mapping)me->query("family");
      if ((!myfam || myfam["family_name"] != "铁掌帮") && dir == "northup"
          && (int)me->query("combat_exp", 1) >= 10000
          && objectp(present("heiyi bangzhong", environment(me))))
          return notify_fail(CYN "黑衣帮众抽刀拦住你的去路，说道：“你不是铁掌帮弟子，不能上山！\\n" NOR);

  原版文案末尾没有右引号（照原文保留）。
  """

  alias Kantele.Util.TreeMap
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  @family "铁掌帮"
  @guangchang_guard "feng yong"
  @shanmen_guard "heiyi bangzhong"
  @shanmen_msg "黑衣帮众抽刀拦住你的去路，说道：“你不是铁掌帮弟子，不能上山！\n"

  @doc "广场 northup：非铁掌帮 + 冯勇在场 + 无 move_party 豁免。"
  def guangchang(mover, dir, room) do
    cond do
      dir != "northup" ->
        {:allow, []}

      family_name(mover) == @family ->
        {:allow, []}

      not guard_present?(room, @guangchang_guard) ->
        {:allow, []}

      move_party?(mover) ->
        {:allow, []}

      true ->
        msg =
          "冯勇身形一晃，忽然挡住你，厉声说道：这位" <>
            NpcHelpers.respect(mover) <> "不是本帮弟子，休得在本帮乱闯。\n"

        {:block, msg, []}
    end
  end

  def guangchang(_mover, _dir, _room), do: {:allow, []}

  @doc "山门 northup：非铁掌帮 + combat_exp >= 10000 + 黑衣帮众在场。"
  def shanmen(mover, dir, room) do
    if dir == "northup" and family_name(mover) != @family and
         combat_exp(mover) >= 10_000 and guard_present?(room, @shanmen_guard) do
      {:block, @shanmen_msg, []}
    else
      {:allow, []}
    end
  end

  def shanmen(_mover, _dir, _room), do: {:allow, []}

  defp family_name(%{meta: meta}) when is_map(meta) do
    case Map.get(meta, :family) || Map.get(meta, "family") do
      family when is_map(family) ->
        Map.get(family, :name) || Map.get(family, "name") ||
          Map.get(family, :family_name) || Map.get(family, "family_name")

      family when is_binary(family) ->
        family

      _ ->
        nil
    end
  end

  defp family_name(_), do: nil

  defp combat_exp(%{meta: meta}) when is_map(meta) do
    stats = Map.get(meta, :stats) || Map.get(meta, "stats") || %{}

    case Map.get(stats, :combat_exp) || Map.get(stats, "combat_exp") do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp combat_exp(_), do: 0

  defp move_party?(%{meta: meta}) when is_map(meta) do
    env = Map.get(meta, :env) || Map.get(meta, "env") || %{}
    truthy?(TreeMap.query(env, ["move_party", "绝情谷--铁掌帮"]))
  end

  defp move_party?(_), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp guard_present?(room, guard_id) do
    characters = Map.get(room, :characters) || []
    characters = if is_map(characters), do: Map.values(characters), else: characters

    Enum.any?(characters, fn c -> name_matches?(c, guard_id) end)
  end

  defp name_matches?(character, guard_id) when is_map(character) do
    keyword = normalize(guard_id)
    name = normalize(Map.get(character, :name))
    aliases = aliases_of(character) |> Enum.map(&normalize/1)

    name == keyword or String.starts_with?(name, keyword <> " ") or keyword in aliases
  end

  defp name_matches?(_character, _guard_id), do: false

  defp aliases_of(character) do
    case Map.get(character, :aliases) do
      list when is_list(list) ->
        list

      _ ->
        case Map.get(character, :meta) do
          %{aliases: list} when is_list(list) -> list
          meta when is_map(meta) -> Map.get(meta, "aliases") || []
          _ -> []
        end
    end
  end

  defp normalize(value) when is_binary(value), do: value |> String.downcase() |> String.trim()
  defp normalize(value) when is_atom(value) and not is_nil(value), do: normalize(to_string(value))
  defp normalize(_), do: ""
end
