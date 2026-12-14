defmodule Kantele.Character.FamilyPunishClearEvent do
  @moduledoc """
  `punishd.c::family_punish` 的「无惩罚者门派」分支（Task #4 T6）。

  LPC 在 daemon 里直接 `ob->add("detach/<key>", 1)` /
  `ob->add("detach/times", 1)` / `betrayer["times"] -= betrayer[key]` /
  `map_delete(betrayer, key)`，并在 times 归零时 `delete("betrayer")`。
  EX 的角色 meta 只能由角色进程改，故 daemon 发 `family/punish_clear`，
  由目标进程落地同样的 env 变更。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  @doc "topic: family/punish_clear -> run/2"
  def run(conn, %{data: data}) when is_map(data) do
    family = Map.get(data, :family)
    count = positive_int(Map.get(data, :count, 1))

    if is_binary(family) and family != "" do
      character = current_character(conn)
      meta = character.meta || %{}
      env = Map.get(meta, :env) || %{}

      detach = Map.get(env, :detach) || Map.get(env, "detach") || %{}
      betrayer = Map.get(env, :betrayer) || Map.get(env, "betrayer") || %{}

      current_times = integer(Map.get(betrayer, :times) || Map.get(betrayer, "times"))

      times_after = current_times - count

      detach =
        detach
        |> Map.put(family, Map.get(detach, family, 0) |> integer() |> Kernel.+(1))
        |> put_times(integer(times_value(detach, :times)) + 1, detach)

      betrayer =
        betrayer
        |> Map.delete(family)
        |> put_times(times_after, betrayer)

      env =
        if times_after < 1 do
          env
          |> Map.delete(:betrayer)
          |> Map.delete("betrayer")
          |> put_detach(env, detach)
        else
          env
          |> put_betrayer(env, betrayer)
          |> put_detach(env, detach)
        end

      character = %{character | meta: %{meta | env: env}}
      put_character(conn, character)
    else
      conn
    end
  end

  def run(conn, _event), do: conn

  defp current_character(%{private: %{update_character: char}}) when not is_nil(char), do: char
  defp current_character(%{character: char}), do: char

  defp put_detach(env, original, detach) do
    if Map.has_key?(original, :detach) do
      Map.put(env, :detach, detach)
    else
      Map.put(env, "detach", detach)
    end
  end

  defp put_betrayer(env, original, betrayer) do
    if Map.has_key?(original, :betrayer) do
      Map.put(env, :betrayer, betrayer)
    else
      Map.put(env, "betrayer", betrayer)
    end
  end

  # EX 既有叛师记录用 atom :times；若数据来自字符串键也保留原键，避免重复双写。
  defp times_value(map, key) do
    Map.get(map, key) || Map.get(map, to_string(key))
  end

  defp put_times(map, value, original) do
    cond do
      Map.has_key?(original, :times) -> Map.put(map, :times, value)
      Map.has_key?(original, "times") -> Map.put(map, "times", value)
      true -> Map.put(map, :times, value)
    end
  end

  defp integer(n) when is_integer(n), do: n
  defp integer(_), do: 0

  defp positive_int(n) when is_integer(n) and n > 0, do: n
  defp positive_int(_), do: 1
end
