defmodule Kantele.Character.ChblkCommand do
  @moduledoc """
  巫师直令 `chblk <玩家>`（LPC `cmds/wiz/chblk.c`）。

  与 `vote chblk` 的区别：直接生效、写 `chblk_by`（被投票路径**不写**），
  可通过 `Records.load/1` 作用于离线玩家（对应 `UPDATE_D->global_find_player`）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.ChblkTarget
  alias Kantele.Character.CommandView
  alias Kantele.Character.VoteRules

  def run(conn, %{"name" => name}) when is_binary(name) and name != "" do
    if not Access.wizardp(conn.character) do
      fail(conn, "你没有巫师的权限。\n")
    else
      case ChblkTarget.resolve(name) do
        :error ->
          fail(conn, "这个服务器并没有这个人！\n")

        {:ok, target} ->
          if ChblkTarget.wizard?(target) do
            fail(conn, "你不能关闭巫师的频道。\n")
          else
            character = ChblkTarget.fetch(target)

            if VoteRules.channel_blocked?(character) do
              fail(conn, "这个人的频道已经被关闭了。\n")
            else
              wizard_name = conn.character.name
              updated = VoteRules.block_channel(character, wizard_name)

              ChblkTarget.write(target, updated, "#{wizard_name}关闭了你的频道。\n")

              success(conn, "你关闭了#{character.name}的频道。\n")
            end
          end
      end
    end
  end

  def run(conn, _params), do: fail(conn, "指令格式: chblk <player id>\n")

  defp fail(conn, text) do
    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp success(conn, text), do: fail(conn, text)
end

defmodule Kantele.Character.UnchblkCommand do
  @moduledoc """
  巫师直令 `unchblk <玩家>`（LPC `cmds/wiz/unchblk.c`）。

  与 `vote unchblk` 的区别：同时删除 `chblk_on` 与 `chblk_by`
  （投票路径只删 `chblk_on`）；同样支持离线玩家。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.ChblkTarget
  alias Kantele.Character.VoteRules

  def run(conn, %{"name" => name}) when is_binary(name) and name != "" do
    if not Access.wizardp(conn.character) do
      fail(conn, "你没有巫师的权限。\n")
    else
      case ChblkTarget.resolve(name) do
        :error ->
          fail(conn, "这个服务器并没有这个人！\n")

        {:ok, target} ->
          character = ChblkTarget.fetch(target)

          if not VoteRules.channel_blocked?(character) do
            fail(conn, "这个人的频道目前好好的。\n")
          else
            wizard_name = conn.character.name
            updated = VoteRules.unblock_channel(character, true)

            ChblkTarget.write(target, updated, "#{wizard_name}打开了你的频道。\n")

            success(conn, "你打开了#{character.name}的频道。\n")
          end
      end
    end
  end

  def run(conn, _params), do: fail(conn, "指令格式: unchblk <player id>\n")

  defp fail(conn, text) do
    render(conn, CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp success(conn, text), do: fail(conn, text)
end

defmodule Kantele.Character.ChblkTarget do
  @moduledoc false

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World
  alias Kantele.Character.VoteRules

  # {:online, presence_snapshot} | {:offline, character, wiz_level}
  def resolve(name) do
    key = name |> String.downcase() |> String.trim()

    online =
      Presence.characters()
      |> Enum.find(fn character -> String.downcase(to_string(character.name)) == key end)

    if online do
      {:ok, {:online, online}}
    else
      case Records.load(name) do
        {:ok, metadata, wiz_level} ->
          character =
            build_character(name)
            |> Records.apply_to_character({:ok, metadata}, wiz_level)

          {:ok, {:offline, character, wiz_level}}

        :error ->
          :error
      end
    end
  end

  def wizard?({:online, character}), do: Access.wizardp(character)
  def wizard?({:offline, _character, wiz_level}), do: is_integer(wiz_level) and wiz_level >= 1

  def fetch({:online, snapshot}) do
    try do
      case :sys.get_state(snapshot.pid) do
        %Character.Foreman{character: %Character{} = live} -> live
        _ -> snapshot
      end
    catch
      _, _ -> snapshot
    end
  end

  def fetch({:offline, character, _wiz_level}), do: character

  def write({:online, snapshot}, updated, notice) do
    send(snapshot.pid, %Event{
      from_pid: self(),
      topic: if(VoteRules.channel_blocked?(updated), do: "vote/block", else: "vote/unblock"),
      data: %{
        by: VoteRules.channel_blocked_by(updated),
        clear_by: true,
        notice: notice
      }
    })

    :ok
  end

  def write({:offline, _character, _wiz_level}, updated, _notice) do
    Records.save(updated)
    :ok
  end

  defp build_character(name) do
    %Character{
      id: Character.generate_id(),
      pid: self(),
      room_id: World.start_room_id(),
      name: name,
      status: "#{name} is here.",
      description: "#{name} is a person.",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Combat.new(),
        coins: 0
      }
    }
  end
end
