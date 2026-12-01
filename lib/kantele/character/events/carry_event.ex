defmodule Kantele.Character.CarryEvent do
  @moduledoc """
  被背着的角色收到「已被人带走」通知（LPC `kungfu/class/ouyang/ouyangke.c`
  `accept_object` 后半段，第 285–316 行）。

  LPC 在把昏迷的女子交给欧阳克之后，由**欧阳克进程**对这个角色对象依次做：

  ```lpc
  ob->move("/d/city/lichunyuan");
  move("/d/city/lichunyuan");
  message_vision("$N抱着昏迷不醒的$n走了进来。\\n", this_object(), ob);

  ob->add("sex/欧阳克", 1);
  ob->add("sex/times",  1);
  if (ob->query("sex/times") == 1) ob->set("sex/first", "欧阳克");

  ob->revive();
  tell_object(ob, HIY "你刚刚挣开眼睛，却发现一个人正抱着你，"
          "你大叫一声，几乎晕了过去。\\n\\n" NOR);

  if (! userp(ob))
  {
      ob->set("chat_chance", 15);
      ob->set("chat_msg", ({CYN + ob->name() + CYN "不住的抽泣。\\n" NOR, ...}) );
  }
  ```

  ex 的角色是独立进程，欧阳克进程不能直接改她的状态，故由
  `Kantele.World.OuyangkeAccept` 发本事件到她的进程，由本模块落地。

  ## 与 LPC 的偏差（如实登记）

  LPC 的 `set("chat_chance", 15)` + `set("chat_msg", {...})` 是**运行时**改写。
  ex 的闲聊节点在 `Kantele.World.Loader.build_brain/2` 装载期就编进行为树，
  没有运行时改写入口。本模块改为用 `Kantele.Scheduler` 周期性投递
  `characters/ouyangke_sob`，把三条抽泣台词按 LPC 的期望间隔（`chat_chance 15`
  在 2 秒心跳上 ⇒ 期望间隔 ≈ 2 / 0.15 ≈ 13 秒）播出来 —— 玩家可见行为一致，
  差异只在实现通道。
  """

  use Kalevala.Character.Event

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @lichunyuan "city:lichunyuan"

  # LPC `chat_chance 15`（%）在 2 秒心跳上 ⇒ 期望间隔 ≈ 13 秒
  @sob_interval_ms 13_000

  # LPC `set("chat_msg", ({ ... 三句 ... }))`，`$N` 由 `{npc}` 占位
  @sob_lines [
    "{npc}不住的抽泣。\n",
    "{npc}呜咽道：他…他…他这个坏东西。\n",
    "{npc}哭了起来：我不想活了！\n"
  ]

  @doc """
  欧阳克把昏迷的女子带到丽春院后，对她的进程发本事件。

  `data` 需含 `:by_name`（赠送者姓名，用于欧阳克那句「可是X把你送过来的啊」）。
  """
  def taken_by_ouyangke(conn, %{data: data}) do
    character = conn.character
    by_name = Map.get(data, :by_name) || "那个人"

    # 1. 先脱离「被背着」登记（LPC `ob->move(...)` 换了 environment）
    Kantele.Character.Carry.unmark(character.id)

    # 2. sex 计数（LPC 第 289–292 行）
    character = bump_sex(character)

    # 3. 传送到丽春院（LPC 第 285 行 `ob->move("/d/city/lichunyuan")`）
    conn = conn |> put_character(character) |> Teleport.teleport(@lichunyuan)

    # 4. 复活（LPC 第 294 行 `ob->revive()`）。
    #    LPC `revive()` 默认 `quiet = 0`，会先播「慢慢地你终于又有了知觉....」，
    #    这里用 quiet 模式做状态恢复，两行文案自己按 LPC 原文渲染，避免落到
    #    `Kantele.Feature.Damage.revive/2` 里那句英文占位提示。
    conn = revive_quietly(conn)

    # 5. 私发苏醒文案（LPC 第 295–296 行 tell_object）
    conn =
      render(conn, CommandView, "text", %{
        text: "\n慢慢地你终于又有了知觉....\n\n"
      })

    conn =
      render(conn, CommandView, "text", %{
        text:
          "你刚刚挣开眼睛，却发现一个人正抱着你，你大叫一声，几乎晕了过去。\n\n" <>
            "欧阳克说道：嘻嘻，你慌什么么嘛，可是#{by_name}把你送过来的啊。\n"
      })

    # 6. NPC 抽泣（LPC 第 307–315 行）
    schedule_sob(conn)
  end

  @doc "周期性投递抽泣台词（对应 LPC `chat_chance 15` 的 `chat_msg`）。"
  def sob(conn, _event) do
    line = Enum.random(@sob_lines)

    conn
    |> Helpers.broadcast_vision(
      conn.character.room_id,
      String.replace(line, "$N", "{npc}")
    )
    |> schedule_sob()
  end

  # ---- helpers ----

  defp bump_sex(character) do
    env = Map.get(character.meta, :env) || %{}
    times = integer_of(Map.get(env, "sex/times") || Map.get(env, :"sex/times"), 0)
    with_ke = integer_of(Map.get(env, "sex/欧阳克") || Map.get(env, :"sex/欧阳克"), 0)

    env =
      env
      |> Map.put("sex/欧阳克", with_ke + 1)
      |> Map.put("sex/times", times + 1)

    # LPC：`if (ob->query("sex/times") == 1) ob->set("sex/first", "欧阳克")`
    env = if times + 1 == 1, do: Map.put(env, "sex/first", "欧阳克"), else: env

    %{character | meta: Map.put(character.meta, :env, env)}
  end

  defp revive_quietly(conn) do
    case Damage.revive(conn.character, true) do
      {:ok, character} -> put_character(conn, character)
      _ -> conn
    end
  end

  # 只有 NPC 才有抽泣（LPC `if (! userp(ob))`）。
  defp schedule_sob(conn) do
    character = conn.character

    if player?(character) do
      conn
    else
      Process.send_after(
        self(),
        %Event{from_pid: self(), topic: "characters/ouyangke_sob", data: %{}},
        @sob_interval_ms
      )

      conn
    end
  end

  defp player?(character) do
    match?(%Kantele.Character.PlayerMeta{}, Map.get(character, :meta))
  end

  defp integer_of(value, _default) when is_integer(value), do: value
  defp integer_of(_value, default), do: default

  # 供测试核对 LPC 台词池
  @doc false
  def sob_lines, do: @sob_lines

  @doc false
  def sob_interval_ms, do: @sob_interval_ms
end
