defmodule Kantele.World.RoomActions.Mingjiao.Init do
  @moduledoc """
  明教区房间 `init()` 入口分支（经 `Kantele.World.RoomItemInit.on_enter/2` 分发）：

  - `hsqtan1..5`：碧水寒潭冷水扣气（neili 清零）；qi 归零则「活活的冻死在冰冷的水中」。
  - `nushe`：非女性进入地门女舍 → 暗香晕眩，转送 `mingjiao:hsqtan2`。
  - `zhandao1`：`random(dodge) <= 10` 栈道踏空 → 伤 50/50、落入 `mingjiao:lhqpaifang`。
  - `rjqjiguan`：非明教弟子且 `dodge <= 100` → 机关箭雨重创，`eq <= 0` 则死。
  - `jmqjiguan`：巨木桩砸下 → 伤 15/15。
  - `youjing.query_rate/1`：`shenmu wangding` 在场 3000、否则 500（`insects/bingcan` 刷新率）。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @cold_rooms Enum.map(1..5, &"mingjiao:hsqtan#{&1}")
  @die_reason "活活的冻死在冰冷的水中"

  @nushe_vision "$N只觉暗香扑面，眼前一阵晕眩，恍惚间一女子云袖轻舒，你就...\n"
  @nushe_target "mingjiao:hsqtan2"

  @zhandao_vision "$N一不小心脚下踏了个空，... 啊...！\n"
  @zhandao_tell "你从栈道跌了下来，好疼 !还受了伤。\n"
  @zhandao_others "只见%{name}从栈道上扑通一声跌了下来，躺在地上半天爬不起来！\n"
  @zhandao_target "mingjiao:lhqpaifang"

  @rjq_vision "$N只觉犹如利刃加身，喷血而出，浑身被射成刺猬一般\n"
  @jmq_vision "突然一阵巨木桩遮天蔽日凌空砸向$N！\n"

  def on_enter(conn, room_id) do
    cond do
      room_id in @cold_rooms -> cold_water(conn, room_id)
      room_id == "mingjiao:nushe" -> nushe(conn, room_id)
      room_id == "mingjiao:zhandao1" -> zhandao1(conn, room_id)
      room_id == "mingjiao:rjqjiguan" -> rjqjiguan(conn, room_id)
      room_id == "mingjiao:jmqjiguan" -> jmqjiguan(conn, room_id)
      room_id == "mingjiao:gudi4" -> bigmonkey_pantao(conn, room_id)
      true -> conn
    end
  end

  # d/mingjiao/npc/bigmonkey.c::create：1/3 概率 handing 大蟠桃（房间 state 播种）
  defp bigmonkey_pantao(conn, room_id) do
    case Room.get_state_by_id(room_id, "pantao") do
      nil ->
        Room.put_state_by_id(room_id, "pantao", if(:rand.uniform(3) == 1, do: 1, else: 0))
        conn

      _ ->
        conn
    end
  end

  @doc "d/mingjiao/youjing.c::query_rate（冰蚕刷新率）。"
  def query_rate(room_id) do
    case Room.get_state_by_id(room_id, "shenmu wangding") do
      nil -> 500
      false -> 500
      _ -> 3000
    end
  end

  # d/mingjiao/hsqtan1..5.c::init
  defp cold_water(conn, _room_id) do
    character = Helpers.current(conn)
    vitals = character.meta.vitals || %{}
    qi = Map.get(vitals, :qi) || 0
    neili = Map.get(vitals, :neili) || 0
    max_qi = Map.get(vitals, :max_qi) || 0

    decqi = div(max_qi, :rand.uniform(4) + 4 + div(neili, 200))
    new_qi = qi - decqi
    new_vitals = %{vitals | neili: 0, qi: max(new_qi, 0)}
    character = put_vitals(character, new_vitals)

    if new_qi > 0 do
      Records.save(character)
      put_character(conn, character)
    else
      meta = PlayerMeta.put_temp(character.meta, "die_reason", @die_reason)

      conn
      |> put_character(%{character | meta: meta})
      |> Break.die()
    end
  end

  # d/mingjiao/nushe.c::init
  defp nushe(conn, room_id) do
    character = Helpers.current(conn)
    env = character.meta.env || %{}
    gender = Map.get(env, :gender) || Map.get(env, "gender") || Map.get(character.meta, :gender)

    if gender == "女性" do
      conn
    else
      conn
      |> Helpers.broadcast_vision(room_id, @nushe_vision)
      |> Helpers.move_to(@nushe_target)
    end
  end

  # d/mingjiao/zhandao1.c::init
  defp zhandao1(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")
    roll = if dodge > 0, do: :rand.uniform(dodge) - 1, else: 0

    if roll <= 10 do
      {:ok, character} = Damage.receive_damage(character, :qi, 50)
      {:ok, character} = Damage.receive_wound(character, :qi, 50)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(room_id, @zhandao_vision)
      |> Helpers.move_to(@zhandao_target)
      |> Helpers.render_to_player(@zhandao_tell)
      |> Helpers.broadcast_vision(
        room_id,
        String.replace(@zhandao_others, "%{name}", character.name),
        exclude_actor: true
      )
    else
      conn
    end
  end

  # d/mingjiao/rjqjiguan.c::init
  defp rjqjiguan(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")
    env = character.meta.env || %{}

    mingjiao =
      Map.get(env, :mingjiao) || Map.get(env, "mingjiao") || Map.get(character.meta, :mingjiao)

    if mingjiao != 1 and dodge <= 100 do
      vitals = character.meta.vitals || %{}
      max_qi = Map.get(vitals, :max_qi) || 0
      qi = Map.get(vitals, :qi) || 0
      eq = qi - max_qi + div(max_qi * dodge, 100)

      conn =
        conn
        |> Helpers.broadcast_vision(room_id, @rjq_vision)
        |> put_character(put_vitals(character, %{vitals | qi: max(eq, 0)}))

      if eq <= 0, do: Break.die(conn), else: conn
    else
      conn
    end
  end

  # d/mingjiao/jmqjiguan.c::init
  defp jmqjiguan(conn, room_id) do
    character = Helpers.current(conn)
    {:ok, character} = Damage.receive_damage(character, :qi, 15)
    {:ok, character} = Damage.receive_wound(character, :qi, 15)
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.broadcast_vision(room_id, @jmq_vision)
  end

  defp put_vitals(character, vitals) do
    %{character | meta: %{character.meta | vitals: vitals}}
  end
end
