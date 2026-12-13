defmodule Kantele.Character.TellCommand do
  @moduledoc """
  私聊命令：`tell <某人> <讯息` / (对应 LPC cmds/std/tell.c)

  跨房间私聊。发送前做守卫检查：
  - 参数完整（目标 + 讯息）
  - 目标在线（Presence.characters()，等价 LPC find_player）
  - 发送者未被禁言（meta.env["ban_say"]，等价 LPC ban_say）
  - 目标未屏蔽发送者（meta.env["no_tell"] 黑名单 / meta.env["can_tell"] 白名单，等价 LPC no_tell/can_tell）
  - 非自我 tell（等价 LPC obj == me → 喃喃自语）

  守卫通过后，把目标角色放入事件数据，由 TellEvent.broadcast 负责投递。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  def run(conn, params) do
    name = params["name"]
    text = params["text"]

    cond do
      is_nil(name) or is_nil(text) ->
        # 参数不足（等价 LPC sscanf(arg, "%s %s", target, msg) != 2 → help）
        conn
        |> render(CommandView, "text", %{text: "指令格式：tell <某人> <讯息>\n"})
        |> prompt(CommandView, "prompt", %{})
        |> assign(:prompt, false)

      true ->
        character = conn.character

        # 查找目标角色（等价 LPC find_player(target)）
        target = find_player(name)

        cond do
          is_nil(target) ->
            # 目标不存在（等价 LPC "这个用户没有登录，你无法和他交谈。"）
            conn
            |> render(CommandView, "text", %{text: "这个用户没有登录，你无法和他交谈。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          target.id == character.id ->
            # 自我 tell（等价 LPC obj == me → "$N喃喃自语。"）
            conn
            |> render(CommandView, "text", %{text: "#{character.name}喃喃自语。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          ban_say?(character) ->
            # 禁言（等价 LPC me->ban_say(1) → 拒绝）
            conn
            |> render(CommandView, "text", %{text: "你现在无法说话。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not can_tell?(character, target) ->
            # 骚扰过滤（等价 LPC no_tell/can_tell 黑白名单 → "这个人不想听你罗嗦啦。"）
            conn
            |> render(CommandView, "text", %{text: "这个人不想听你罗嗦啦。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          net_dead?(target) ->
            # 目标 net_dead（等价 LPC !interactive(obj) || obj->is_net_dead()）
            conn
            |> render(CommandView, "text", %{text: "此人现在不在线上，听不到你的话。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not living?(target) ->
            # 目标不可 living（等价 LPC !living(obj)）
            conn
            |> render(CommandView, "text", %{text: "这人现在恐怕听不到你说的话了...\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          true ->
            # 守卫通过，把目标角色放入事件数据，供 TellEvent 投递
            conn
            |> event("tell/send", %{"name" => name, "text" => text, "character" => target})
            |> assign(:prompt, false)
        end
    end
  end

  defp find_player(name) do
    key = name |> String.downcase() |> String.trim()

    characters =
      try do
        Presence.characters()
      rescue
        _ -> []
      end

    Enum.find(characters, fn c ->
      cname = to_string(c.name) |> String.downcase()
      cname == key
    end)
  end

  defp ban_say?(%{meta: meta}) do
    case Map.get(meta.env, "ban_say") do
      true ->
        until = Map.get(meta.env, "ban_say_until", 0)

        # ban_say_until == 0 表示永久封禁（未设置过期时间）；否则按时间戳判断是否过期
        until == 0 or until > :os.system_time(:second)

      _ ->
        false
    end
  end

  defp can_tell?(sender, target) do
    sender_id = to_string(sender.id)
    no_tell = Map.get(target.meta.env, "no_tell")

    cond do
      no_tell == "all" or no_tell == "ALL" ->
        # 黑名单所有人，检查白名单 can_tell
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      is_list(no_tell) and Enum.member?(no_tell, sender_id) ->
        # 在黑名单中，检查白名单 can_tell
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      true ->
        true
    end
  end

  defp is_sub?(_id, nil), do: false
  defp is_sub?(id, list) when is_list(list), do: Enum.member?(list, id)
  defp is_sub?(_id, _other), do: false

  # net_dead 检查：等价 LPC !interactive(obj) || obj->is_net_dead()
  # Presence 已通过 Process.monitor 追踪角色 pid，连接断开会收到 DOWN 消息
  # 并从 ETS 移除角色，因此 Presence.characters() 中的角色通常非 net_dead。
  # 本检查保留以与 LPC 语义对齐，若 pid 已不存活则视为 net_dead。
  defp net_dead?(%{pid: pid}), do: not Process.alive?(pid)

  # living 检查：等价 LPC !living(obj)
  # combat.dead 为 true 表示角色已死，不再 "living"
  defp living?(%{meta: meta}) do
    combat = Map.get(meta, :combat)
    combat == nil or not combat.dead
  end
end
