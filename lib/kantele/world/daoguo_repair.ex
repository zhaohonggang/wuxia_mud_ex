defmodule Kantele.World.DaoguoRepair do
  @moduledoc """
  少林木人修理演出链（`kungfu/class/shaolin/dao-guo.c:79-170`）。

  LPC 原文在 `dao-guo.c#init()` 中用 `present("mu ren", environment())` 判定
  「道果与木人同房间」，然后 `call_out("repairing_1", 5, me, ob)`。本模块逐条
  对应五段回调与 `do_back`：

      repairing_1  5s          say「是这个木人吧？…」
      repairing_2  2+random(3) damaged? → 查看肢体的 vision；否则骂人 + follow none + 走
      repairing_3  2+random(2) say「唔，原来如此…」+ 掏工具 vision
      repairing_4  3+random(3) random(2) 修好/修不好；共同尾巴 say + wave + follow none + 走
      do_back      random(15)  move /d/shaolin/twdian

  端口要点：

  - `call_out` 用 `Kantele.World.NpcActions.CallOut.schedule/5`，回调必须 **public**
    （`CallOutEvent` 用 `function_exported?/3` 检查，私有函数会被静默跳过）。
  - 回调签名 `fun(conn, ...args) -> conn`；`opts[:delay_units]` / `opts[:success]`
    仅供定向测试注入，生产路径不传，完全按 LPC 掷骰。
  - generation token 对应 LPC `remove_call_out("repairing_1")`：每次进屋重排一记
    新链，旧链回调携带旧 token 到达时直接丢弃，避免并发演出。
  - `mu-ren.c` 继承 `inherit/char/fighter.c`，其 `damaged` / `fight_times` /
    `eff_status_msg` 都落在角色 `meta.env` / `meta.temp`；修好时经
    `npc/daoguo_repair` 事件让木人进程自己落地。
  - LPC 全库**没有** `/clone/npc/mu-ren` 的静态房间放置（`docs/build/room.md`
    只是示例，`xuan-ku.h` 只搬运已存在的木人），故本模块只检测房间内已有木人，
    不凭空生成/摆放实体。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Teleport
  alias Kantele.Communication.Message
  alias Kantele.World.NpcActions.{CallOut, Helpers}
  alias Kantele.World.Room

  @npc_name "道果禅师"
  @mu_ren_name "木人"
  @room_guangchang3 "shaolin:guangchang3"
  @room_twdian "shaolin:twdian"

  @daoguo_names ["道果禅师", "daoguo chanshi", "daoguo", "chanshi", "shaolin_dao_guo"]
  @mu_ren_aliases ["mu ren", "wood man", "wood"]

  @token_key "daoguo/repair_generation"
  @healthy_status_msg "它看起来还可以继续用来练功。"

  @say_1 "是这个木人吧？ 唔，我来瞧瞧！ 你在边上呆着，看能帮我什么忙。"
  @say_undamaged "这木人好端端地又没坏！ 还大老远地拖着我过来！"
  @say_3 "唔，原来如此，我来修修看吧！"
  @say_fixed "好，修好了！"
  @say_leave "好，那我走了！"

  @vision_inspect "\n道果禅师对着木人瞧了一会，又试着扳动木人的四肢和脑袋，嘴里喃喃念叨着什么。\n\n"
  @vision_undamaged "\n道果禅师气鼓鼓地走了。\n"
  @vision_tools "\n他接着从怀里掏出一大堆工具来，打开木人的身体，摆弄了几下。\n\n"
  @vision_fixed "\n木人的身体吱吱地扭动了几下，恢复了正常站立的姿态。\n\n"
  @vision_cannot "\n道果禅师叹了口气，说道：看来不行，这木人损坏得太厉害了，没法子修了！\n"
  @vision_left "\n道果禅师走了出去。\n"

  @doc "道果 generation token 在 `meta.temp` 中的键名（供事件落地端共用）。"
  def token_key, do: @token_key

  @doc "木人未被打坏时的 `set_temp(\"eff_status_msg\", ...)` 文案。"
  def healthy_status_msg, do: @healthy_status_msg

  @doc "道果进程判定（房间快照里的名字/别名/id 任一命中）。"
  def daoguo?(character) when is_map(character) do
    Map.get(character, :name) in @daoguo_names or
      Enum.any?(aliases(character), &(&1 in @daoguo_names)) or
      String.ends_with?(to_string(Map.get(character, :id) || ""), "shaolin_dao_guo")
  end

  def daoguo?(_), do: false

  @doc """
  LPC `init()`：`present("mu ren", environment())` 命中后排 `repairing_1`。

  返回 `:ok`（已投递）或 `:skip`（房间内无木人）。`opts[:delay_units]` 仅供
  定向测试把 5 秒改成 0；生产调用不传。
  """
  def start(npc, mu_ren, opts \\ [])

  def start(npc, mu_ren, opts) when is_map(npc) and is_map(mu_ren) do
    token = :erlang.unique_integer([:positive])
    pid = Map.get(npc, :pid) || self()

    send(pid, %Event{
      from_pid: self(),
      topic: "npc/daoguo_repair",
      data: %{action: "begin", token: token}
    })

    schedule(
      %{pid: pid},
      :repairing_1,
      [mu_ren_ref(mu_ren), token, opts],
      Keyword.get(opts, :delay_units, 5)
    )

    :ok
  end

  def start(_npc, _mu_ren, _opts), do: :skip

  @doc "房间内是否有 LPC `present(\"mu ren\")` 对应的木人；返回可下传的精简 ref。"
  def mu_ren_in_room(room_id) when is_binary(room_id) do
    room_id
    |> Room.npc_characters_by_id()
    |> Enum.find(&mu_ren?/1)
    |> case do
      nil -> nil
      character -> mu_ren_ref(character)
    end
  end

  def mu_ren_in_room(_room_id), do: nil

  # ---- public CallOut 回调（CallOutEvent 用 apply/3，必须导出）----

  def repairing_1(conn, mu_ren_ref, token, opts \\ []) do
    with true <- valid_token?(conn, token),
         true <- present?(current(conn), mu_ren_ref) do
      conn
      |> say(@say_1)
      |> schedule_next(:repairing_2, [mu_ren_ref, token, opts], lpc_delay(2, 3, opts))
    else
      _ -> conn
    end
  end

  def repairing_2(conn, mu_ren_ref, token, opts \\ []) do
    with true <- valid_token?(conn, token),
         mu_ren when is_map(mu_ren) <- fresh_mu_ren(current(conn), mu_ren_ref) do
      if damaged?(mu_ren) do
        conn
        |> broadcast_grn(@vision_inspect)
        |> schedule_next(:repairing_3, [mu_ren_ref, token, opts], lpc_delay(2, 2, opts))
      else
        conn
        |> say(@say_undamaged)
        |> stop_following()
        |> broadcast_grn(@vision_undamaged)
        |> move_to(@room_guangchang3)
        |> schedule_next(:do_back, [token, opts], lpc_delay(0, 15, opts))
      end
    else
      _ -> conn
    end
  end

  def repairing_3(conn, mu_ren_ref, token, opts \\ []) do
    if valid_token?(conn, token) do
      conn
      |> say(@say_3)
      |> broadcast_grn(@vision_tools)
      |> schedule_next(:repairing_4, [mu_ren_ref, token, opts], lpc_delay(3, 3, opts))
    else
      conn
    end
  end

  def repairing_4(conn, mu_ren_ref, token, opts \\ []) do
    if valid_token?(conn, token) do
      conn =
        if repair_success?(opts) do
          conn
          |> say(@say_fixed)
          |> notify_mu_ren_repaired(mu_ren_ref)
          |> broadcast_grn(@vision_fixed)
        else
          broadcast_grn(conn, @vision_cannot)
        end

      conn
      |> say(@say_leave)
      |> broadcast_wave()
      |> stop_following()
      |> broadcast_grn(@vision_left)
      |> move_to(@room_guangchang3)
      |> schedule_next(:do_back, [token, opts], lpc_delay(0, 15, opts))
    else
      conn
    end
  end

  def do_back(conn, token, opts \\ []) do
    if valid_token?(conn, token) do
      # do_back 没有下一记回调；opts 仅为与其它回调签名一致。
      _ = opts
      move_to(conn, @room_twdian)
    else
      conn
    end
  end

  @doc """
  LPC `random(2) == 0` 的端口：`:rand.uniform(2) == 1`（LPC 0..1，Elixir 1..2）。
  `opts[:success]` 只用于测试注入。
  """
  def repair_success?(opts \\ []) do
    case Keyword.get(opts, :success) do
      flag when is_boolean(flag) -> flag
      _ -> :rand.uniform(2) == 1
    end
  end

  # ---- 木人判定 / 状态读取 ----

  defp mu_ren?(character) when is_map(character) do
    Map.get(character, :name) == @mu_ren_name or
      String.ends_with?(to_string(Map.get(character, :id) || ""), "shaolin_mu_ren") or
      Enum.any?(aliases(character), &(&1 in @mu_ren_aliases))
  end

  defp mu_ren?(_), do: false

  defp mu_ren_ref(character) do
    %{
      id: Map.get(character, :id),
      pid: Map.get(character, :pid),
      name: Map.get(character, :name) || @mu_ren_name,
      room_id: Map.get(character, :room_id)
    }
  end

  defp same_mu_ren?(candidate, ref) do
    # 不用 pid 单独判等：测试夹具（以及 LPC 低版本同线程克隆）可能让多个对象
    # 共用一个 pid；id / 名字+别名才是稳定身份。
    (is_binary(Map.get(ref, :id)) and Map.get(candidate, :id) == Map.get(ref, :id)) or
      (Map.get(candidate, :name) == @mu_ren_name and
         Enum.any?(aliases(candidate), &(&1 in @mu_ren_aliases)))
  end

  defp present?(npc, ref) do
    room_id = Map.get(npc, :room_id)
    Enum.any?(Room.npc_characters_by_id(room_id), &same_mu_ren?(&1, ref))
  end

  defp fresh_mu_ren(npc, ref) do
    room_id = Map.get(npc, :room_id)

    room_id
    |> Room.npc_characters_by_id()
    |> Enum.find(&same_mu_ren?(&1, ref))
  end

  defp damaged?(mu_ren) do
    env = Map.get(Map.get(mu_ren, :meta) || %{}, :env) || %{}
    truthy?(Map.get(env, "damaged") || Map.get(env, :damaged))
  end

  defp truthy?(value) when value in [nil, false, 0, "false"], do: false
  defp truthy?(_), do: true

  defp aliases(character) do
    character
    |> Map.get(:meta)
    |> then(&(Map.get(&1 || %{}, :aliases) || []))
    |> Enum.map(&to_string/1)
  end

  # ---- LPC 语义投递 ----

  defp valid_token?(conn, token) do
    is_integer(token) and token == Map.get(temp(conn), @token_key)
  end

  defp temp(conn) do
    conn
    |> current()
    |> Map.get(:meta)
    |> then(&(Map.get(&1 || %{}, :temp) || %{}))
  end

  defp say(conn, text) do
    character = current(conn)
    Helpers.say(conn, Map.get(character, :room_id), @npc_name, text)
  end

  defp broadcast_grn(conn, text) do
    character = current(conn)
    Helpers.broadcast(conn, Map.get(character, :room_id), Message.s("GRN", text))
  end

  defp broadcast_wave(conn) do
    character = current(conn)
    Helpers.broadcast(conn, Map.get(character, :room_id), "#{@npc_name}挥了挥手。\n")
  end

  defp notify_mu_ren_repaired(conn, ref) do
    case Map.get(ref, :pid) do
      pid when is_pid(pid) -> send_repaired(pid)
      _ -> :ok
    end

    conn
  end

  defp send_repaired(pid) do
    if Process.alive?(pid) do
      send(pid, %Event{
        from_pid: self(),
        topic: "npc/daoguo_repair",
        data: %{action: "repaired"}
      })
    end
  end

  # LPC `command("follow none")`：清自己的 leader + 通知对方 unregister。
  defp stop_following(conn) do
    character = current(conn)
    leader = Map.get(Map.get(character, :meta) || %{}, :leader)

    if leader do
      leader_pid = Map.get(leader, :pid)

      if is_pid(leader_pid) and Process.alive?(leader_pid) do
        send(leader_pid, %Event{
          from_pid: self(),
          topic: "follow/unregister",
          data: %{follower_id: Map.get(character, :id)}
        })
      end

      put_character(conn, %{character | meta: %{character.meta | leader: nil}})
    else
      conn
    end
  end

  defp move_to(conn, room_id) when is_binary(room_id), do: Teleport.teleport(conn, room_id)
  defp move_to(conn, _room_id), do: conn

  defp schedule_next(conn, function, args, delay_units) do
    npc = current(conn)
    schedule(%{pid: Map.get(npc, :pid) || self()}, function, args, delay_units)
    conn
  end

  defp schedule(pid_or_npc, function, args, delay_units) do
    pid =
      case pid_or_npc do
        %{pid: pid} when is_pid(pid) -> pid
        pid when is_pid(pid) -> pid
      end

    CallOut.schedule(%{pid: pid}, __MODULE__, function, delay_units, args)
  end

  # LPC `base + random(sides)` → `base + uniform(sides) - 1`。
  defp lpc_delay(base, sides, opts) do
    Keyword.get(opts, :delay_units, base + :rand.uniform(sides) - 1)
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
