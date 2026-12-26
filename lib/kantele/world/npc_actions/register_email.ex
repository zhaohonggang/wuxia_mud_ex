defmodule Kantele.World.NpcActions.RegisterEmail do
  @moduledoc """
  水笙（`d/register/npc/shuisheng.c`）的邮箱注册二连 `do_register` / `do_decide`。

  LPC 由 `init()` 中 `add_action("do_register", "register")` 与
  `add_action("do_decide", "decide")` 注册，UCL `register:entry` 的
  `shuisheng.init.add_actions` 已回填 `["register", "decide"]`。
  ex 由 `NpcActionDispatcher` 在全局命令之前分发到本模块。

  ## 门序（逐条对齐 shuisheng.c:82-151）

  - `do_register`：
    1. `registered` → 「你不是已经注册过了吗？不用再注册了。」
    2. 无参数 → `shake` + 「注册的email地址你得给我啊。请输入register你的email地址。」
    3. `strlen(arg) > 64` 或不含单个 `@` → 「我怎么没有见过这么怪的email地址？你看看清楚好吗？」
    4. 写 `meta.temp["email"]`，`nod`，`tell_object` 确认文案（提示输入 `decide`）
  - `do_decide`：
    1. `registered` → 「行了行了，我已经知道你的地址了，不用再说啦！」
    2. 无 `temp["email"]` → 「你要决定什么？是决定注册吗？要是那样请你先注册你的email地址。」
    3. 两句 `say` + `set("email", ...)` / `set("registered", 1)` / `save()`

  ## 差异

  - LPC `command("shake <id>")` / `command("nod <id>")` 表情由 `say` 台词近似，
    不新增表情通道（与 `NpcGreeting` 既有 emote 近似同类）。
  - `registered` 在 ex 对应 `meta.env[:registered]`（与 `SetupController` 同源）；
    `email` 落 `meta.env[:email]`，随 `Records.save/1` 的 env 整表落盘。
  """
  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @npc_name "水笙"
  @registered_when_register "你不是已经注册过了吗？不用再注册了。"
  @registered_when_decide "行了行了，我已经知道你的地址了，不用再说啦！\n"
  @need_email "注册的email地址你得给我啊。请输入register你的email地址。"
  @bad_email "我怎么没有见过这么怪的email地址？你看看清楚好吗？"
  @need_decide "你要决定什么？是决定注册吗？要是那样请你先注册你的email地址。"
  @shake "水笙摇了摇头。\n"
  @nod "水笙点了点头。\n"

  @impl true
  def run(conn, %{verb: "register", room_id: room_id, trailing: trailing}) do
    do_register(conn, room_id, String.trim(trailing || ""))
  end

  def run(conn, %{verb: "decide", room_id: room_id}) do
    do_decide(conn, room_id)
  end

  def run(_conn, _params), do: :not_handled

  def do_register(conn, room_id, arg) do
    character = current(conn)
    env = Map.get(character.meta || %{}, :env) || %{}

    cond do
      truthy?(Map.get(env, :registered) || Map.get(env, "registered")) ->
        Helpers.say(conn, room_id, @npc_name, @registered_when_register)

      arg == "" ->
        conn
        |> RoomHelpers.broadcast_vision(room_id, @shake)
        |> Helpers.say(room_id, @npc_name, @need_email)

      not valid_email?(arg) ->
        Helpers.say(conn, room_id, @npc_name, @bad_email)

      true ->
        meta = character.meta
        temp = Map.put(meta.temp || %{}, "email", arg)
        character = %{character | meta: %{meta | temp: temp}}

        conn
        |> put_character(character)
        |> RoomHelpers.broadcast_vision(room_id, @nod)
        |> RoomHelpers.render_to_player(confirm_text(arg))
    end
  end

  def do_decide(conn, room_id) do
    character = current(conn)
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    temp = Map.get(meta, :temp) || %{}
    email = Map.get(temp, "email") || Map.get(temp, :email)

    cond do
      truthy?(Map.get(env, :registered) || Map.get(env, "registered")) ->
        Helpers.say(conn, room_id, @npc_name, @registered_when_decide)

      not is_binary(email) ->
        Helpers.say(conn, room_id, @npc_name, @need_decide)

      true ->
        env =
          env
          |> Map.put(:email, email)
          |> Map.put("email", email)
          |> Map.put(:registered, true)
          |> Map.put("registered", true)

        character = %{character | meta: %{meta | env: env}}
        Records.save(character)

        conn
        |> put_character(character)
        |> Helpers.say(room_id, @npc_name, "好了！你的email地址已经注册了！现在快去附近选你的品质吧。")
        |> Helpers.say(room_id, @npc_name, "关于天赋的选择，你可以看看(help gift)帮助文件。")
    end
  end

  # LPC `strlen(arg) > 64 || sscanf(arg, "%s@%s", id, address) != 2`
  defp valid_email?(arg) do
    byte_size(arg) <= 64 and
      case String.split(arg, "@", parts: 2) do
        [id, address] -> id != "" and address != ""
        _ -> false
      end
  end

  defp confirm_text(email) do
    "\n请注意，由于本站没有采用mail确认，所以你即使注册个你无法收信的" <>
      "地址，系统也不能识别。当你决定下采用这个信箱地址以后，它将成为" <>
      "确认你身份的唯一途径，注册的信箱地址是永不改变的。当你丢失了密" <>
      "码以后系统管理人员可以将修改后的口令发送到你所注册的信箱中，如" <>
      "果你出于某种目的不愿意注册你的信箱，那么管理人员将不再为你的密" <>
      "码担负任何责任，这意味着你必须自己保管好你的密码。你注册的地址" <>
      "为(" <> email <> ")，如无错误，请输入(decide)决定。\n\n"
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
