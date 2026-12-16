defmodule Kantele.Character.CommandController do
  use Kalevala.Character.Controller

  require Logger

  alias Kalevala.Output.Tags
  alias Kantele.Character.Commands
  alias Kantele.Character.CommandView
  alias Kantele.Character.Events
  alias Kantele.Character.IncomingEvents
  alias Kantele.World.ItemActionDispatcher
  alias Kantele.World.NpcActionDispatcher
  alias Kantele.World.RelayEmoteDispatcher
  alias Kantele.World.RoomActionDispatcher

  @impl true
  def init(conn) do
    # LPC `clone/user/user.c` 的 heart_beat → update_age()：玩家上线后开始
    # 累积 mud_age/age（文庙生日祝福等玩法依赖）
    conn = Kantele.Character.AgeEvent.schedule(conn)

    prompt(conn, CommandView, "prompt", %{})
  end

  @impl true
  def recv(conn, ""), do: conn

  def recv(conn, data) do
    Logger.info("Received - #{inspect(data)}")

    {data, _expanded?} = Kantele.Character.Aliases.expand(data, alias_map(conn))

    # Skip tag escaping for channel commands (general, waidi 及 LPC 多频道
    # 动词 chat/rumor/sing/bill/ic/party/family/ultra/inter/sys/wiz/debug/
    # rultra/shout 与其 verb* 表情形式）to allow color tags
    channel_prefixes = [
      "general ",
      "waidi ",
      "chat ",
      "rumor ",
      "sing ",
      "bill ",
      "ic ",
      "party ",
      "family ",
      "ultra ",
      "inter ",
      "sys ",
      "wiz ",
      "debug ",
      "rultra ",
      "shout ",
      "chat* ",
      "rumor* ",
      "sing* ",
      "ic* ",
      "party* ",
      "family* ",
      "ultra* ",
      "inter* ",
      "sys* ",
      "wiz* ",
      "debug* ",
      "rultra* "
    ]

    is_channel = Enum.any?(channel_prefixes, &String.starts_with?(data, &1))

    data =
      if is_channel do
        data
      else
        Tags.escape(data)
      end

    case RoomActionDispatcher.dispatch(conn, data) do
      {:handled, conn} ->
        case Map.get(conn.assigns, :prompt, true) do
          true ->
            prompt(conn, CommandView, "prompt", %{})

          false ->
            conn
        end

      :not_handled ->
        case NpcActionDispatcher.dispatch(conn, data) do
          {:handled, conn} ->
            case Map.get(conn.assigns, :prompt, true) do
              true ->
                prompt(conn, CommandView, "prompt", %{})

              false ->
                conn
            end

          :not_handled ->
            case ItemActionDispatcher.dispatch(conn, data) do
              {:handled, conn} ->
                case Map.get(conn.assigns, :prompt, true) do
                  true ->
                    prompt(conn, CommandView, "prompt", %{})

                  false ->
                    conn
                end

              :not_handled ->
                case RelayEmoteDispatcher.dispatch(conn, data) do
                  {:handled, conn} ->
                    case Map.get(conn.assigns, :prompt, true) do
                      true ->
                        prompt(conn, CommandView, "prompt", %{})

                      false ->
                        conn
                    end

                  :not_handled ->
                    case Commands.call(conn, data) do
                      {:error, :unknown} ->
                        conn
                        |> render(CommandView, "unknown", %{})
                        |> prompt(CommandView, "prompt", %{})

                      conn ->
                        case Map.get(conn.assigns, :prompt, true) do
                          true ->
                            prompt(conn, CommandView, "prompt", %{})

                          false ->
                            conn
                        end
                    end
                end
            end
        end
    end
  end

  @impl true
  def recv_event(conn, event) do
    Logger.debug("Received event from client - #{inspect(event)}")

    IncomingEvents.call(conn, event)
  end

  @impl true
  def event(conn, event), do: Events.call(conn, event)

  @impl true
  def display(conn, event) do
    any_text? =
      Enum.any?(event.output, fn output ->
        match?(%Kalevala.Character.Conn.Text{}, output) ||
          match?(%Kalevala.Character.Conn.EventText{}, output)
      end)

    case any_text? do
      true ->
        conn
        |> super(event)
        |> prompt(CommandView, "prompt", %{})

      false ->
        super(conn, event)
    end
  end

  defp alias_map(conn) do
    Map.get(conn.character.meta, :alias_commands, %{}) || %{}
  end
end
