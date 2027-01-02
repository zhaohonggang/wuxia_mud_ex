defmodule Kantele.Character.WhisperCommand do
  @moduledoc """
  耳语命令：`whisper <某人> <讯息` / (对应 LPC cmds/std/whisper.c)

  同房间耳语，包括 NPC。发送前做守卫检查：
  - 参数完整（目标 + 讯息）
  - 目标在同房间且是生物（等价 LPC present(dest, env) + is_character()）
  - 非自我耳语（等价 LPC ob == me → "你无法将嘴凑到自己的耳朵旁说话。"）
  - 发送者未被禁言（meta.env["ban_say"]，等价 LPC ban_say）
  - 房间未禁语（room data.no_say，等价 LPC env->query("no_say")）
  - scheme 扣精（doing == "scheme" → jing >= 100，扣 50，等价 LPC scheme 分支）

  守卫通过后，把目标角色放入事件数据，由 WhisperEvent.broadcast 负责投递。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.Room

  def run(conn, params) do
    name = params["name"]
    text = params["text"]

    cond do
      is_nil(name) or is_nil(text) ->
        # 参数不足（等价 LPC sscanf(arg, "%s %s", dest, msg) != 2 →
        # "你要对谁耳语些什么？"）
        conn
        |> render(CommandView, "text", %{text: "你要对谁耳语些什么？\n"})
        |> prompt(CommandView, "prompt", %{})
        |> assign(:prompt, false)

      true ->
        character = conn.character
        room = Room.snapshot(character.room_id)
        room_chars = Map.get(room.private || %{}, :characters, [])

        # 查找同房间目标（等价 LPC present(dest, env) + is_character()）
        target =
          Enum.find(room_chars, fn c ->
            cname = to_string(c.name) |> String.downcase()
            cname == String.downcase(String.trim(name))
          end)

        cond do
          is_nil(target) ->
            # 目标不在房间或非生物（等价 LPC "你要对谁耳语？"）
            conn
            |> render(CommandView, "text", %{text: "你要对谁耳语？\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          target.id == character.id ->
            # 自我拦截（等价 LPC ob == me → "你无法将嘴凑到自己的耳朵旁说话。"）
            conn
            |> render(CommandView, "text", %{text: "你无法将嘴凑到自己的耳朵旁说话。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          ban_say?(character) ->
            # 禁言（等价 LPC me->ban_say(1) → 拒绝）
            conn
            |> render(CommandView, "text", %{text: "你现在无法说话。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not say_allowed?(room) ->
            # 房间禁语（等价 LPC env->query("no_say")）
            no_say_msg = no_say_message(room)

            conn
            |> render(CommandView, "text", %{text: no_say_msg})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not scheme_ok?(character) ->
            # scheme 扣精（等价 LPC doing == "scheme" → jing < 100 拒绝，扣 50）
            conn
            |> render(CommandView, "text", %{text: "你现在的精神不济，等一会儿吧。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          true ->
            # 扣除 scheme jing（如适用），然后发送事件
            conn = deduct_scheme_jing(conn, character)

            conn
            |> event("whisper/send", %{"name" => name, "text" => text, "character" => target})
            |> assign(:prompt, false)
        end
    end
  end

  defp ban_say?(%{meta: meta}) do
    Map.get(meta.env, "ban_say") == true
  end

  defp say_allowed?(%{data: data}) do
    # ex 暂无 no_say 实现，默认允许。若房间 data 中设置了 no_say 字符串，则禁止。
    case Map.get(data, "no_say") do
      nil -> true
      _ -> false
    end
  end

  defp no_say_message(%{data: data}) do
    case Map.get(data, "no_say") do
      nil -> "这个地方不能讲话。\n"
      msg when is_binary(msg) -> msg <> "\n"
      _ -> "这个地方不能讲话。\n"
    end
  end

  defp scheme_ok?(%{meta: meta}) do
    # 等价 LPC me->query("doing") == "scheme" → jing < 100 拒绝
    # ex 暂无 scheme 命令，默认通过。未来若引入 scheme，在此检查 meta.temp["doing"]
    doing = Map.get(meta.temp, "doing")

    if doing == "scheme" do
      vitals = meta.vitals
      jing = Map.get(vitals, :jing, 0) || Map.get(vitals, "jing", 0)
      jing >= 100
    else
      true
    end
  end

  defp deduct_scheme_jing(conn, character) do
    # 等价 LPC me->add("jing", -50)
    doing = Map.get(character.meta.temp, "doing")

    if doing == "scheme" do
      vitals = character.meta.vitals
      jing = Map.get(vitals, :jing, 0) || Map.get(vitals, "jing", 0)
      new_jing = jing - 50
      new_vitals = %{vitals | jing: new_jing}
      new_meta = %{character.meta | vitals: new_vitals}
      put_character(conn, %{character | meta: new_meta})
    else
      conn
    end
  end
end
