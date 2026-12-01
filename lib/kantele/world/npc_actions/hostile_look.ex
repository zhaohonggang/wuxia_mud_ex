defmodule Kantele.World.NpcActions.HostileLook do
  @moduledoc """
  #1002 LPC `do_look(string target)` 的 NPC 专属 `look` 反应。

  LPC 源（`kungfu/class/gumu/li.c:98-114`）：

      int do_look(string target)
      {
              object me;

              me = this_player();

              if (! id(target))
                      return notify_fail("你要看什么？");

              if ((string)me->query("gender") != "女性")
              {
                      message_vision(HIR "李莫愁大怒，喝道：我最恨你们这"
                                         "些薄情的臭男人，去死吧！\\n" NOR, me);
                      kill_ob(this_player());
              }
              return 1;
      }

  ## UCL 配置

      look_reaction = {
        kind = "hostile_look"
        ids = ["gumu_li", "li mochou", "li", "mochou"]
        gender = "女性"
        message = "{HIR}李莫愁大怒，喝道：我最恨你们这些薄情的臭男人，去死吧！{nl}{NOR}"
        missing_deny = "你要看什么？"
      }

      init = {
        greet_delay = 0
        add_actions = ["look"]
      }

  `missing_deny` 与 LPC `notify_fail` 一致：它只在**没有任何后续命令接手**时
  才由命令框架显示。ex 的全局 `look <item_desc>` 始终存在，所以本 handler
  在非 id 命中时返回 `:not_handled` 放行全局命令，不私发该文案；配置仍保留
  原文，避免信息丢失。

  ## 行为对应

  - `id(target)` 命中：本 handler 拦截全局 look（LPC `return 1`）。
  - 非命中：`:not_handled`（LPC `notify_fail` 返回 0，继续尝试后续命令）。
  - 女性玩家：无私发、无广播、无攻击，返回 `conn`（LPC `return 1`）。
  - 非女性玩家：房间广播 HIR 喝斥 → `NpcAttack.kill_ob/2`（LPC 顺序）。
    广播模板里的 `{npc}`/`{name}` 仍留给 `VisionView` 逐接收者渲染；本条
    LPC 原文无占位符，故只做 ANSI/`{nl}` 还原。
  """

  use Kantele.World.NpcAction

  alias Kantele.Communication.Message
  alias Kantele.World.NpcActions.{Helpers, NpcAttack}

  @impl true
  def run(conn, %{trailing: trailing, room_id: room_id, npc: npc}) when is_map(npc) do
    case Map.get(npc_meta(npc), :look_reaction) do
      %{"kind" => "hostile_look"} = config ->
        handle_hostile(conn, config, room_id, npc, trailing)

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp handle_hostile(conn, config, room_id, npc, trailing) do
    cond do
      not is_binary(room_id) -> :not_handled
      not matches?(trailing, config, npc) -> :not_handled
      true -> react(conn, config, room_id, npc)
    end
  end

  defp react(conn, config, room_id, npc) do
    player = current(conn)

    if gender_of(player) == Map.get(config, "gender", "女性") do
      conn
    else
      provoke(conn, config, room_id, npc, player)
    end
  end

  # LPC `id(target)`：UCL ids/aliases 逐项精确比较；大小写归一兼容英文 id。
  defp matches?(trailing, config, npc) when is_binary(trailing) do
    target = normalize(trailing)

    target != "" and
      Enum.any?(ids(config, npc), fn candidate -> normalize(candidate) == target end)
  end

  defp matches?(_trailing, _config, _npc), do: false

  defp ids(config, npc) do
    (Map.get(config, "ids") || []) ++ (Map.get(npc_meta(npc), :aliases) || [])
  end

  defp normalize(value) when is_binary(value), do: value |> String.trim() |> String.downcase()
  defp normalize(value) when is_atom(value), do: value |> Atom.to_string() |> normalize()
  defp normalize(_), do: ""

  defp provoke(conn, config, room_id, npc, player) do
    text = Map.get(config, "message") || default_message()
    conn = Helpers.broadcast(conn, room_id, render(text))

    npc_ref = %{
      id: Map.get(npc, :id),
      pid: Map.get(npc, :pid),
      name: Map.get(npc, :name),
      room_id: room_id
    }

    player_ref = %{
      id: Map.get(player, :id),
      pid: Map.get(player, :pid),
      name: Map.get(player, :name),
      room_id: room_id
    }

    NpcAttack.kill_ob(npc_ref, player_ref)
    conn
  end

  defp default_message,
    do: "{HIR}李莫愁大怒，喝道：我最恨你们这些薄情的臭男人，去死吧！{nl}{NOR}"

  defp render(text) when is_binary(text) do
    rendered =
      text
      |> replace_ansi_colors()
      |> String.replace("\\n", "\n")
      |> String.replace("{nl}", "\n")

    if String.ends_with?(rendered, "\n"), do: rendered, else: rendered <> "\n"
  end

  # 与 gumu_teach_sad / sect_master_grant 同源的 LPC ANSI 色码还原。
  defp replace_ansi_colors(text) when is_binary(text) do
    Enum.reduce(
      [
        {"{HIY}", "HIY"},
        {"{HIG}", "success"},
        {"{HIC}", "HIC"},
        {"{HIR}", "HIR"},
        {"{HIB}", "HIB"},
        {"{HIW}", "HIW"},
        {"{BOLD}", "BOLD"},
        {"{CYN}", "CYN"},
        {"{RED}", "RED"},
        {"{GRN}", "GRN"},
        {"{BLU}", "BLU"},
        {"{YEL}", "YEL"},
        {"{MAG}", "MAG"},
        {"{NOR}", "NOR"}
      ],
      text,
      fn {token, color_name}, acc ->
        case Message.color_class(color_name) do
          {pre, _post} -> String.replace(acc, token, pre)
          nil -> acc
        end
      end
    )
  end

  defp npc_meta(%{meta: meta}) when is_map(meta), do: meta
  defp npc_meta(_), do: %{}

  defp gender_of(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, :gender) || Map.get(env, "gender") || "男性"
  end

  defp gender_of(%{meta: meta}) when is_map(meta) do
    Map.get(meta, :gender) || Map.get(meta, "gender") || "男性"
  end

  defp gender_of(_), do: "男性"

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
