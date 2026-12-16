defmodule Kantele.Character.ChannelEvent do
  @moduledoc """
  频道消息的回显与投递过滤。

  对应 LPC 两处：
  - 发言者处 `message("channel:" <> verb, msg, obs)`（obs 已按
    `filter_listener` 族群过滤）——EX 侧发布到频道由频道 GenServer 广播给
    全部 ETS 订阅者，族群过滤必须在回显侧补（`filter_listener?/2`）
  - 接收者处 `feature/message.c` 的配信过滤：`channel:` 子类消息只在
    `verb ∈ query("channels")` 时投递——EX 侧对应「tune 过滤」
    （`tuned_in?/2`，读收听者自己的 `meta.channels`）

  口径：
  - `shout` 例外：LPC 用 `shout()` 全服广播，绕 tune 过滤（但 `only` 族群门
    对 shout 不设——shout 的 spec.only 为 nil）→ 所有订阅者都收到
  - `general`/`waidi` 是 EX 兼容频道（非 LPC）：订阅即收听，不做 tune 过滤
  - 系统公告（type == "announcement"）走任意频道都渲染（既有行为）
  - 房间/私聊频道（`rooms:`/`characters:` 前缀）不归本事件管，`interested?/1`
    排除，避免与 Say/Tell/Emote/Vision 事件双渲染
  """

  use Kalevala.Character.Event

  alias Kantele.Admin.Access
  alias Kantele.Character.ChannelView
  alias Kantele.Character.Channels
  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.Party

  def interested?(event) do
    data = event.data

    cond do
      is_nil(data.channel_name) ->
        false

      String.starts_with?(data.channel_name, "rooms:") ->
        false

      String.starts_with?(data.channel_name, "characters:") ->
        false

      data.type == "announcement" ->
        true

      data.type == "shout" ->
        true

      true ->
        Channels.registered?(data.channel_name)
    end
  end

  @doc """
  LPC `filter_listener(ppl, only, me)` + `feature/message.c` tune 过滤的合并判定。

  - shout：恒真（全服广播绕 tune）
  - general/waidi：恒真（EX 兼容，订阅即收听）
  - 其它 LPC 频道：收听者必须 `listen_verb ∈ meta.channels`（tune 过滤），
    且（若频道带 `only`）与发言者同族群（wiz 层级 / party / family / league）
  """
  def delivered?(event, character) do
    data = event.data
    meta = data.meta || %{}

    case data.type do
      "announcement" -> true
      "shout" -> true
      _ -> lpc_delivered?(data, meta, character)
    end
  end

  defp lpc_delivered?(data, meta, character) do
    listen_verb = meta[:listen_verb] || data.channel_name
    spec = Channels.get(listen_verb)

    cond do
      is_nil(spec) ->
        # 未注册频道（理论不可达）：回退旧行为——登录订阅了就收
        true

      spec.extra ->
        true

      not tuned_in?(character, listen_verb) ->
        false

      is_nil(spec.only) ->
        true

      true ->
        filter_listener?(spec.only, character, data.character)
    end
  end

  # LPC feature/message.c：verb ∈ query("channels")
  defp tuned_in?(character, verb) do
    tuned =
      case character.meta && Map.get(character.meta, :channels) do
        list when is_list(list) -> Enum.map(list, &to_string/1)
        _ -> []
      end

    verb in tuned
  end

  # LPC filter_listener/3（channeld.c:578-603）
  defp filter_listener?("wiz", listener, _speaker) do
    Access.wiz_level(listener) >= 3
  end

  defp filter_listener?("arch", listener, _speaker) do
    Access.wiz_level(listener) >= 4
  end

  defp filter_listener?("family", listener, speaker) do
    # Family.name/1 不容 nil：先取裸值，两边都 nil 按 LPC `nil == nil` 为真
    lf = listener_family(listener)
    sf = listener_family(speaker)
    (lf && Family.name(lf)) == (sf && Family.name(sf))
  end

  defp filter_listener?("party", listener, speaker) do
    Party.name(listener) == Party.name(speaker)
  end

  defp filter_listener?("league", listener, speaker) do
    league_name(listener) == league_name(speaker)
  end

  defp filter_listener?(_only, _listener, _speaker), do: true

  defp listener_family(character) do
    (character.meta && Map.get(character.meta, :family)) || nil
  end

  defp league_name(character) do
    meta = character.meta

    case meta && Map.get(meta, :league) do
      %{league_name: name} when is_binary(name) -> name
      %{"league_name" => name} when is_binary(name) -> name
      _ -> nil
    end
  end

  def echo(conn, event) do
    if delivered?(event, conn.character) do
      do_echo(conn, event)
    else
      conn
    end
  end

  defp do_echo(conn, event) do
    # prompt 必须用接收者的 character 渲染（conn.character）：
    # 下面 assign(:character, ...) 会把 assigns 覆盖成消息发送者
    # （系统公告的虚拟角色没有 meta.vitals，会导致 prompt 崩溃）
    character = conn.character

    conn
    |> assign(:channel_name, event.data.channel_name)
    |> assign(:character, event.data.character)
    |> assign(:id, event.data.id)
    |> assign(:text, event.data.text)
    |> assign(:meta, event.data.meta)
    |> render(ChannelView, template(event, character))
    |> prompt(CommandView, "prompt", %{character: character})
  end

  # type 为 announcement 的是系统公告（如世界加载失败），无真实发言角色
  defp template(%{data: %{type: "announcement"}}, _receiver), do: "system"

  # shout：发言者本人看自 echo 行（LPC write），他人看广播行「shout」模板
  defp template(%{data: %{type: "shout"} = data}, receiver) do
    speaker_id = Map.get(data.meta || %{}, :character_id)

    if speaker_id && to_string(speaker_id) == to_string(receiver.id) do
      "echo"
    else
      "shout"
    end
  end

  defp template(_event, _receiver), do: "listen"

  def subscribe_error(conn, _error), do: conn
end
