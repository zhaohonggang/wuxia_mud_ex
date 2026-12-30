defmodule Kantele.World.RoomActions.Shaolin.Init do
  @moduledoc """
  少林房间 `init()`（玩家进房触发，由 `Kantele.World.RoomItemInit.on_enter/3` 末尾派发）。

  对应 LPC `d/shaolin/*.c` 中那些「不是命令 handler、也没有 UCL 数据字段」的
  `init()` 逻辑：

  | 房间 | LPC | 实现 |
  |------|-----|------|
  | `andao2` | 清 `bonze_jail` 条件、复位 startroom、逃出生天文案 | `on_enter/3` |
  | `hantan1` | `call_out("down", 10, me)` → `hantan2` | `schedule_hantan/3` |
  | `hantan2` | `call_out("down", 5, me)` → `hantan3` | `schedule_hantan/3` |
  | `jlyuan` | 非 37 代无罪少林弟子进院跪下 + 3 秒链式审讯 | `:jlyuan_processing` |
  | `shulin9/11/13` | 1/2 概率竹签陷阱，封出口 20 秒后押送戒律院 | `:shulin_trapping` |
  | `damodong` | 竹片收集 14 + 轻功 30..100 的达摩洞面壁加成 | `on_enter/3` |
  | `dxbdian` | `set_temp("ketou_times", 50)` | `on_enter/3` |

  另：NPC `d/shaolin/npc/da-shou.c::init()` 的 1 秒 `beat_faint` 在
  `Kantele.World.NpcInit.Shaolin` 中落地；NPC `chuanfu1/2`、`yu-zu` 的
  `accept_object` 延时回调在 `Kantele.World.ShaolinGiveAccept` 中落地。
  """

  import Kalevala.Character.Conn, only: [get_session: 2, put_character: 2]

  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Conditions
  alias Kantele.Feature.Damage, as: FeatureDamage
  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @hantan_text "只觉脚底水流盘旋，一股强大的吸力把你往下拉去...\n"

  @kneel_vision "$N一进戒律院，...只听几声大喝，如同炸雷般在大殿里回响。" <>
                  "$N不禁浑身发抖，再也站立不住，腿一软，扑通一声跪了下来。\n\n"

  @trap_vision_one "\n$N一不小心，走进了僧兵们设下的陷阱！" <>
                     "$N只觉得脚下一阵巨痛，原来是踩上了埋在地下的竹签。\n\n"

  @trap_vision_two "\n$N痛得几乎失去了知觉......\n\n"

  @andao2_vision "只听水声哗啦啦地一响，一个满脸漆黑，全身泥浆的家伙爬了过来！\n\n"
  @andao2_text "你觉得混身轻松，总算走出了这个五行迷魂阵，逃出生天了！\n"

  def on_enter(conn, room_id) do
    case conn.character do
      %{id: "player:" <> _} = character -> handle_player(conn, room_id, character)
      _ -> conn
    end
  end

  defp handle_player(conn, "shaolin:andao2", character) do
    conds = get_session(conn, "conditions")

    case Conditions.query_condition(%{conditions: conds}, "bonze_jail") do
      %{"duration" => d} when is_integer(d) and d >= 0 ->
        Room.tell_room(%{id: "shaolin:andao2"}, @andao2_vision, [character.pid])

        conn
        |> Helpers.render_to_player(@andao2_text)
        |> ConditionEvent.clear_named("bonze_jail")
        |> put_character(Support.set_startroom(character, "city:kedian"))

      _ ->
        conn
    end
  rescue
    _ -> conn
  end

  defp handle_player(conn, "shaolin:hantan1", character),
    do: schedule_hantan(conn, character, 10_000, "shaolin:hantan2")

  defp handle_player(conn, "shaolin:hantan2", character),
    do: schedule_hantan(conn, character, 5_000, "shaolin:hantan3")

  defp handle_player(conn, "shaolin:jlyuan", character) do
    meta = character.meta || %{}
    family = Map.get(meta, :family) || %{}
    exempt? =
      Map.get(family, :name) == "少林派" and
        Map.get(family, :generation) == 37 and
        (Map.get(meta, :guilty, 0) || 0) == 0

    if exempt? do
      conn
    else
      character = Support.set_startroom(character, "shaolin:jlyuan")
      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision("shaolin:jlyuan", @kneel_vision)

      Support.schedule_callback(
        Support.pid(conn),
        %{kind: :jlyuan_processing, room_id: "shaolin:jlyuan"},
        3_000
      )

      conn
    end
  end

  defp handle_player(conn, room_id, character)
       when room_id in ["shaolin:shulin9", "shaolin:shulin11", "shaolin:shulin13"] do
    # 原 ID 规则 `ob->query("id") == "seng bing"` 对应僧兵 NPC，不是玩家。
    if Support.random(2) == 0 do
      conn
    else
      meta = character.meta || %{}
      family = Map.get(meta, :family) || %{}
      shaolin? = Map.get(family, :name) == "少林派"
      guilty = Map.get(meta, :guilty, 0) || 0

      meta =
        if shaolin? and guilty != 1, do: Map.put(meta, :guilty, 3), else: meta

      character = Support.set_startroom(%{character | meta: meta}, "shaolin:jlyuan")
      Records.save(character)
      Room.clear_exits(room_id)

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(room_id, @trap_vision_one)
        |> Helpers.broadcast_vision(room_id, @trap_vision_two)

      Support.schedule_callback(
        Support.pid(conn),
        %{kind: :shulin_trapping, room_id: room_id},
        20_000
      )

      conn
    end
  end

  defp handle_player(conn, "shaolin:damodong", character) do
    bamboo = Support.temp_int(character, "bamboo/count")
    dodge = Support.skill(character, "dodge")

    if bamboo == 14 and dodge >= 30 and dodge <= 100 and Helpers.carries?(character, "bamboo") do
      case FeatureDamage.receive_damage(character, "jing", 20) do
        {:ok, character} ->
          stats = Support.improve(character.meta.stats, "dodge", Support.attr(character, :dex))
          character = %{character | meta: %{character.meta | stats: stats}}
          Support.save(conn, character)

        _ ->
          conn
      end
    else
      conn
    end
  end

  defp handle_player(conn, "shaolin:dxbdian", character) do
    Support.save(conn, Support.put_temp(character, "ketou_times", 50))
  end

  defp handle_player(conn, _room_id, _character), do: conn

  defp schedule_hantan(conn, character, delay_ms, dest) do
    Support.schedule_effects(
      Support.pid(conn),
      [{:text, @hantan_text}, {:force_move_if_in, character.room_id, dest, nil}],
      delay_ms
    )

    conn
  end
end
