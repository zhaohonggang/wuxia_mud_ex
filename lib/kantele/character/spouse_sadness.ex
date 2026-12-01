defmodule Kantele.Character.SpouseSadness do
  @moduledoc """
  #1005a 配偶死亡后的 `static/sadly` 写入触发（LPC `adm/daemons/combatd.c:2064-2075`）。

  LPC 原文门序：

      if (objectp(killer) && playerp(killer) && playerp(victim))
      {
          cname = victim->query("couple/id");
          if (cname &&
              victim->query("gender") == "女性" &&
              victim->query("combat_exp") >= 970000 &&
              objectp(couple = find_player(cname)) &&
              couple != killer)
          {
              couple->add("static/sadly", 1);
              tell_object(couple, "你的妻子死在了" + killer->name(1) +
                                  "的手下，你感到了一阵深深的哀伤。\\n");
          }
      }

  本模块只负责**判定 + 跨进程投递**。真正的 `add` 与私发由配偶自己的进程执行
  （`Kantele.Character.EngageEvent.spouse_death/2`），因为 meta 只能由所属进程修改。

  Ex 的 `couple/id` 有两个历史形状：LPC 直拍的 `meta.env["couple/id"]`
  （含 atom key `:"couple/id"`），以及 S3 婚约写入的 `meta.spouse.id`。
  两者都作为 `query("couple/id")` 读取，顺序与 LPC 存档兼容。
  """

  alias Kalevala.Event
  alias Kantele.Character.{PlayerMeta, Presence}

  @sadly_key :"static/sadly"
  @min_combat_exp 970_000
  @female "女性"

  @doc """
  按 LPC 门序判定是否通知配偶；命中时给配偶进程投递 `engage/spouse-death`。

  `find_player/1` 可注入以便定向测试；生产路径走 `Presence.characters()`，
  等价于 LPC `find_player(cname)`（只认在线玩家）。
  """
  def notify_death(victim, killer, find_player \\ &default_find_player/1) do
    with true <- player?(victim),
         true <- player?(killer),
         cname when is_binary(cname) and cname != "" <- couple_id(victim),
         @female <- gender(victim),
         true <- combat_exp(victim) >= @min_combat_exp,
         spouse when not is_nil(spouse) <- find_player.(cname),
         true <- spouse.id != killer.id do
      send(spouse.pid, %Event{
        from_pid: self(),
        topic: "engage/spouse-death",
        data: %{killer_name: killer.name}
      })

      :notified
    else
      _ -> :skipped
    end
  end

  @doc "LPC `victim->query(\"couple/id\")` 的 Ex 读取口（env 优先，S3 spouse 兜底）"
  def couple_id(%{meta: meta}) when is_map(meta) do
    env = Map.get(meta, :env) || %{}

    case env_value(env, "couple/id") do
      value when is_binary(value) and value != "" ->
        value

      _ ->
        spouse =
          case meta do
            %PlayerMeta{} -> PlayerMeta.spouse(meta)
            _ when is_map(meta) -> Map.get(meta, :spouse)
            _ -> nil
          end

        case spouse do
          %{id: id} when is_binary(id) and id != "" -> id
          _ -> nil
        end
    end
  end

  def couple_id(_), do: nil

  @doc "LPC `victim->query(\"gender\")` 的 Ex 读取口"
  def gender(%{meta: meta}) when is_map(meta) do
    env = Map.get(meta, :env) || %{}
    env_value(env, "gender")
  end

  def gender(_), do: nil

  @doc "LPC `victim->query(\"combat_exp\")` 的 Ex 读取口"
  def combat_exp(%{meta: %{stats: stats}}) when is_map(stats) do
    to_integer(Map.get(stats, :combat_exp))
  end

  def combat_exp(_), do: 0

  @doc "写配偶侧 `static/sadly`（保留原有 key 形状，缺省用 atom key）"
  def add_sadly(%PlayerMeta{env: env} = meta) do
    {key, current} =
      cond do
        Map.has_key?(env, @sadly_key) ->
          {@sadly_key, to_integer(Map.get(env, @sadly_key))}

        Map.has_key?(env, "static/sadly") ->
          {"static/sadly", to_integer(Map.get(env, "static/sadly"))}

        true ->
          {@sadly_key, 0}
      end

    %{meta | env: Map.put(env, key, current + 1)}
  end

  def add_sadly(meta) when is_map(meta) do
    env = Map.get(meta, :env) || %{}
    current = Map.get(env, @sadly_key) || Map.get(env, "static/sadly") || 0
    Map.put(meta, :env, Map.put(env, @sadly_key, to_integer(current) + 1))
  end

  defp player?(%{id: "player:" <> _}), do: true
  defp player?(%{meta: %PlayerMeta{}}), do: true
  defp player?(_), do: false

  defp default_find_player(id) do
    Enum.find(safe_online_characters(), fn character -> character.id == id end)
  end

  # Presence ETS 未启动的纯测试进程里不要因 #1005a 附加逻辑炸掉死亡流程。
  defp safe_online_characters do
    Presence.characters()
  rescue
    ArgumentError -> []
  end

  defp env_value(env, key) do
    case Map.get(env, key) || Map.get(env, String.to_atom(key)) do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end

  defp to_integer(n) when is_integer(n), do: n

  defp to_integer(n) when is_binary(n) do
    case Integer.parse(n) do
      {integer, _} -> integer
      :error -> 0
    end
  end

  defp to_integer(_), do: 0
end
