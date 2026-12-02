defmodule Kantele.World.InquiryHandlers.TaohuaGuide do
  @moduledoc """
  桃花岛带人过桃花阵（`kungfu/class/taohua/feng.c` 的 `ask_learn/0` 与 `ask_me/0`）。

  两个问询共用同一条「带人过阵」的传送链，门控不同，故用 `profile` 区分。

  ## profile = "ask_learn"（LPC feng.c:167-188）

      1. `!me->query("can_learn/huang/count")`
         → say「家师没跟我交代过这事，你自己再去问问吧！」（不传送）
      2. say「好吧，我带你过桃花阵，你自己去找岛主吧。」
      3. message_vision「$N大步的向南走去，$n紧随其后。」
      4. NPC move /d/taohua/damen；玩家 move /d/taohua/damen
      5. say「好了，我带你到大门，你进去就可以见到家师。」
      6. message_vision「$N头也不回的往北面离去。」
      7. NPC move 回 startroom；message_vision「$N急匆匆的走了过来。」

  ## profile = "ask_me"（LPC feng.c:199-240）

      1. 有门派且非桃花岛 →「阁下已有门派，家师是不会收留你的，请走吧！」
      2. 有门派=桃花岛且有师父 →「你不是已经入了我们桃花岛吗？」
      3. `detach/桃花岛` →「当年你离开了桃花岛，今天还敢回来见家师？」
      4. `betrayer/times` →「你这判师之人，家师是绝对不会收你为徒的！」
      5. 否则走与 ask_learn 相同的传送链，但台词为「好吧，我带你过桃花阵，你自己去找黄岛主吧。」

  UCL 配置（`inquiries` 的 map 值）：

      value = {
        kind = "taohua_guide"
        profile = "ask_learn"          # 或 "ask_me"
        target_room = "taohua:damen"
        startroom = "taohua:tao_in"
        vision_name = "冯默风"
      }

  ## 与 LPC 的差异

  - LPC 用 `query("can_learn/huang/count")` 直接读标记；ex 读 `meta.marks["can_learn/huang/count"]`。
  - NPC 的两次 `move`（去大门、回 startroom）在 LPC 里是同步调用；ex 通过
    `CallOut.schedule` 以 delay 0 投递到 NPC 进程执行（`Teleport.teleport/2`）。
    文案按 LPC 顺序广播到对应房间，不依赖 NPC 的实际位置。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.World.NpcActions.CallOut
  alias Kantele.World.NpcActions.Helpers

  @learn_mark "can_learn/huang/count"
  @taohua_family "桃花岛"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      true ->
        run_for(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  defp run_for(conn, character, config, data) do
    case Map.get(config, "profile") do
      "ask_me" -> run_ask_me(conn, character, config, data)
      _ -> run_ask_learn(conn, character, config, data)
    end
  end

  # ---- ask_learn ----

  defp run_ask_learn(conn, character, config, data) do
    if has_mark?(character, @learn_mark) do
      guide(conn, character, config, data, say: "好吧，我带你过桃花阵，你自己去找岛主吧。")
    else
      npc_say_only(conn, config, data, "家师没跟我交代过这事，你自己再去问问吧！")
    end
  end

  # ---- ask_me ----

  defp run_ask_me(conn, character, config, data) do
    family = Helpers.family_name(character)
    master_name = family_master_name(character)

    cond do
      is_binary(family) and family != "" and family != @taohua_family ->
        npc_say_only(conn, config, data, "阁下已有门派，家师是不会收留你的，请走吧！")

      family == @taohua_family and is_binary(master_name) and master_name != "" ->
        npc_say_only(conn, config, data, "你不是已经入了我们桃花岛吗？")

      detached?(character) ->
        npc_say_only(conn, config, data, "当年你离开了桃花岛，今天还敢回来见家师？")

      betrayer?(character) ->
        npc_say_only(conn, config, data, "你这判师之人，家师是绝对不会收你为徒的！")

      true ->
        guide(conn, character, config, data, say: "好吧，我带你过桃花阵，你自己去找黄岛主吧。")
    end
  end

  # ---- 传送链（两个 profile 共用）----

  defp guide(conn, character, config, data, opts) do
    room_id = Map.get(data, :npc_room_id)
    target_room = Map.get(config, "target_room")
    startroom = Map.get(config, "startroom")
    npc_name = Map.get(config, "vision_name") || Map.get(data, :npc_name) || "对方"
    player_name = character.name || "你"

    if is_binary(room_id) and is_binary(target_room) and is_binary(startroom) do
      # LPC 顺序：say → vision(旧房) → 双方 move → say(大门) → vision(大门) → NPC 回 startroom → vision(startroom)
      conn
      |> Helpers.say(room_id, npc_name, Keyword.get(opts, :say))
      |> broadcast_room(room_id, "\n#{npc_name}大步的向南走去，#{player_name}紧随其后。\n\n")
      |> Teleport.teleport(target_room)
      |> Helpers.say(target_room, npc_name, "好了，我带你到大门，你进去就可以见到家师。")
      |> broadcast_room(target_room, "#{npc_name}头也不回的往北面离去。\n")
      |> broadcast_room(startroom, "#{npc_name}急匆匆的走了过来。\n")
      |> move_npc(data, target_room, startroom)
    else
      conn
    end
  end

  # ---- NPC 走位：去大门再回 startroom（LPC 两次同步 move）----

  defp move_npc(conn, data, target_room, startroom) do
    case Map.get(data, :npc_pid) do
      pid when is_pid(pid) ->
        CallOut.schedule(%{pid: pid}, __MODULE__, :npc_step, 0, [target_room])
        CallOut.schedule(%{pid: pid}, __MODULE__, :npc_step, 0, [startroom])
        conn

      _ ->
        conn
    end
  end

  # ---- NPC 进程回调（CallOut.schedule 投递，在 NPC conn 上运行）----

  # 必须导出：CallOutEvent 用 function_exported?/3 + apply/3 调用，defp 会被静默跳过。
  def npc_step(conn, room_id) when is_binary(room_id), do: Teleport.teleport(conn, room_id)
  def npc_step(conn, _room_id), do: conn

  # ---- 只说话不传送（门控拒绝）----

  defp npc_say_only(conn, config, data, text) do
    case Map.get(data, :npc_room_id) do
      room_id when is_binary(room_id) ->
        npc_name = Map.get(config, "vision_name") || Map.get(data, :npc_name) || "对方"
        Helpers.say(conn, room_id, npc_name, text)

      _ ->
        reply(conn, text)
    end
  end

  # ---- 广播 / 私发 ----

  defp broadcast_room(conn, room_id, text) when is_binary(room_id) and is_binary(text) do
    Helpers.broadcast(conn, room_id, ensure_newline(text))
  end

  defp broadcast_room(conn, _room_id, _text), do: conn

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  # ---- 标记 / 门派 / 叛师判定 ----

  defp has_mark?(character, mark) do
    marks = Map.get(Map.get(character, :meta) || %{}, :marks) || %{}
    Map.get(marks, mark) not in [nil, 0, false]
  end

  defp family_master_name(character) do
    case Map.get(Map.get(character, :meta) || %{}, :family) do
      family when is_map(family) -> Map.get(family, :master_name)
      _ -> nil
    end
  end

  defp detached?(character) do
    env = Map.get(Map.get(character, :meta) || %{}, :env) || %{}
    detach = Map.get(env, :detach) || Map.get(env, "detach") || %{}
    is_map(detach) and Map.get(detach, @taohua_family) not in [nil, 0, false]
  end

  defp betrayer?(character) do
    env = Map.get(Map.get(character, :meta) || %{}, :env) || %{}
    betrayer = Map.get(env, :betrayer) || Map.get(env, "betrayer") || %{}

    times = Map.get(betrayer, :times) || Map.get(betrayer, "times") || 0
    is_integer(times) and times > 0
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp ensure_newline(text) do
    if String.ends_with?(text, "\n"), do: text, else: text <> "\n"
  end
end
