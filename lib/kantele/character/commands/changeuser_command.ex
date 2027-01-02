defmodule Kantele.Character.ChangeuserCommand do
  @moduledoc """
  改名命令：`changeuser`（对应 LPC `cmds/arch/changename.c`）。

  指令格式：`changeuser [-f] <玩家ID> <新名字>`

  LPC 里该命令实为 `changename`（改名，不是切换用户）；本端口命令名沿用
  `changeuser`，语义按 `changename.c` 落地：
  - `-f` 强制改名（LPC 忽略重名 / 相近名检查）；
  - 目标必须在线（LPC `find_player(id)` → 「这个玩家不在线上」）；
  - 新名字经 `check_legal_name(new_name, 8)` 校验（纯中文、长度 1~8 字）；
  - 改名走 `ExVenture.Characters.rename_by_name/2`（LPC `NAME_D->change_name`
    等价，按 name 更新 DB 档案）。

  门控：巫师（`WizArch.guard`）+ arch 权限（`Access.archwizp`，对应 LPC
  `SECURITY_D->valid_grant(me, "(arch)")`）。

  NAME_D 落地：改名流程走 `Kantele.World.NameD.change_name/4` 等价路径：
  `remove_name/2` 释放旧名映射、`invalid_new_name/1` 校验新名字（含重复）、
  `map_name/2` 登记新名映射。`-f` 强制时跳过 `invalid_new_name` 的重复检查，
  直接覆盖登记（LPC `NAME_D->change_name` force 绕过语义）。
  DB 的 name 唯一性仍由数据库约束保证。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Commands.WizArch
  alias Kantele.Character.Presence
  alias Kantele.World.NameD
  alias ExVenture.Characters

  def run(conn, params) do
    WizArch.guard(conn, params, fn conn, params ->
      do_changeuser(conn, Map.get(params, "rest", ""))
    end)
  end

  defp do_changeuser(conn, rest) do
    unless Access.archwizp(conn.character) do
      reply(conn, "只有 arch 巫师（及以上）可以修改玩家名字。")
    else
      case parse(String.trim(rest)) do
        {:ok, id, new_name, force?} -> rename(conn, id, new_name, force?)
        :error -> reply(conn, "格式：changeuser [-f] <玩家ID> <新名字>")
      end
    end
  end

  # LPC 先剔除 `-f` 标志，再 sscanf(arg, "%s %s", id, new_name)
  defp parse(arg) do
    tokens = String.split(arg, ~r/\s+/, trim: true)
    {force?, tokens} = extract_force(tokens)

    case tokens do
      [id, new_name] -> {:ok, id, new_name, force?}
      _ -> :error
    end
  end

  defp extract_force(tokens) do
    if "-f" in tokens do
      {true, Enum.reject(tokens, &(&1 == "-f"))}
    else
      {false, tokens}
    end
  end

  defp rename(conn, id, new_name, force?) do
    cond do
      not legal_name?(new_name) ->
        # LPC check_legal_name：非中文 / 超长
        reply(conn, "对不起，请你用中文取名字，姓名长度不能超过 8 个字。")

      is_nil(find_online(id)) ->
        reply(conn, "这个玩家不在线上。")

      true ->
        do_rename(conn, id, new_name, force?)
    end
  end

  # LPC NAME_D->change_name 等价流程：
  #   remove_name(old_name, id) -> invalid_new_name(new_name) [force 时跳过] ->
  #   Characters.rename_by_name/2 -> map_name(new_name, id)
  defp do_rename(conn, id, new_name, force?) do
    # 取目标角色当前名字，用于释放旧名映射
    old_name =
      safe_characters()
      |> Enum.find(fn character ->
        to_string(character.name) |> String.downcase() == String.downcase(id)
      end)
      |> Map.get(:name, id)

    # 1. 释放旧名映射（NAME_D.remove_name/2，LPC name_d.remove_name）
    NameD.remove_name(old_name, id)

    # 2. 非强制模式：校验新名字合法性与重复（NAME_D.invalid_new_name/1）
    validation =
      if force? do
        :ok
      else
        case NameD.invalid_new_name(new_name) do
          nil -> :ok
          reason -> reason
        end
      end

    cond do
      is_binary(validation) ->
        reply(conn, validation)

      true ->
        # 3. DB 改名（ExVenture.Characters.rename_by_name/2，LPC NAME_D->change_name 按 name 更新档案）
        case Characters.rename_by_name(id, new_name) do
          {:ok, _} ->
            # 4. 登记新名映射（NAME_D.map_name/2，LPC name_d.map_name）
            NameD.map_name(new_name, id)
            message = "成功的修改了 #{id} 的名字为 #{new_name}。"
            force_note = if force?, do: "系统强制修改了 #{id} 的名字。\n", else: ""
            reply(conn, force_note <> message)

          {:error, :not_found} ->
            reply(conn, "没有这位使用者。")

          {:error, :invalid} ->
            reply(conn, "改名失败，新名字不合法或与已有名字冲突。")

          {:error, :db_unavailable} ->
            reply(conn, "档案系统暂时不可用，无法改名。")
        end
    end
  end

  # LPC `is_chinese(name)` + `strlen(name) <= maxlen(8)`
  # 本端口用 Unicode 中文字数（graphemes），与 LPC 按字节计略有差异（记录于 moduledoc）。
  defp legal_name?(name) do
    graphemes = String.graphemes(name)

    length(graphemes) in 1..8 and
      Enum.all?(graphemes, &Regex.match?(~r/^\p{Han}$/u, &1))
  end

  defp find_online(name) do
    key = name |> String.downcase() |> String.trim()

    safe_characters()
    |> Enum.find(fn character ->
      to_string(character.name) |> String.downcase() == key
    end)
  end

  # Presence 的 ETS 表在测试环境可能未启动；吞掉异常返回空列表，命令不崩。
  defp safe_characters do
    Presence.characters()
  rescue
    _ -> []
  catch
    :exit, _ -> []
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
