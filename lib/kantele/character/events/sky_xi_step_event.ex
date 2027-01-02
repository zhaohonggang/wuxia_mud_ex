defmodule Kantele.Character.SkyXiStepEvent do
  @moduledoc """
  天界双宝吸能链（`d/sky/obj/heshibi.c` 与 `d/sky/obj/sheli.c` 的
  `xiqu1`–`xiqu7` `call_out` 链）。

  LPC `do_eat("xi")` `start_busy(60)` 后依次：

      call_out("xiqu1", 5, me) → xiqu2(4) → xiqu3(4) → xiqu4(4)
      → xiqu5(4) → xiqu6(2) → xiqu7(2)

  EX 以角色进程自投递 `character/sky_xi_step` 事件实现，每拍读房间 id 广播
  对应文案；`issued_at` 与 `meta.temp["sky_xi/issued_at"]` 比对避免过期定时器
  误触发。`step=7` 按 LPC 门（内力/精力/经验/基本内功，舍利另需 `power/何氏壁`）
  分成功/死亡两路，最后销毁宝物并广播「变成了一堆粉末」。

  ## 测试注入

  `conn.private[:sky_xi_tick]`（整数毫秒）覆盖每拍间隔；`conn.private[:sky_xi_roll]`
  可给 `{exp, pot, li1, li2}` 覆盖随机值（仅 `step=7` 使用）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.{ConditionEvent, LearnGate, PlayerMeta, Records, Stats}
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @topic "character/sky_xi_step"
  @delays %{1 => 5000, 2 => 4000, 3 => 4000, 4 => 4000, 5 => 4000, 6 => 2_000, 7 => 2000}

  @c_num ~w(零 一 二 三 四 五 六 七 八 九)

  @visions %{
    "heshibi" => %{
      1 => "\n只见一股光芒从何氏壁中流入$N的身子……\n",
      2 => "\n几许后，又一股光芒从$N的身体里流出，进入何氏壁……\n",
      3 => "\n过了一会儿，又是一股光芒从何氏壁中慢慢流出，流入了$N的身体……\n",
      4 => "\n随即又见一股光芒从$N的身体转入何氏壁……\n",
      5 => "\n刹那间光华暴涨，光芒又从何氏壁中流到$N的身体……\n",
      6 => "\n只见$N和何氏壁同时发出无比耀眼的光华。刹那间空气炽热，几欲沸腾，仿佛连天地都快被烧焦一般……\n",
      success: "\n光华稍退，犹见$N全身晶莹剔透，竟发出宝石光泽，似乎已和何氏壁合为一体了。\n\n",
      failure: "\n只听$N一声惨叫，经受不住能量的冲击，顿时全身筋脉尽断，鲜血狂喷，身体被炸了个粉碎。\n",
      powder: "\n何氏壁上的光华渐渐消逝，变成了一堆粉末。\n",
      tell: "你感到何氏壁中的能量源源不绝的流入了你的丹田，全身暖洋洋的，说不出的舒服受用。\n",
      die_reason: "妄图吸取何氏壁，结果全身筋脉尽断而亡。",
      power: "power/何氏壁"
    },
    "sheli" => %{
      1 => "\n只见一股光芒从魔尊舍利中流入$N的身子……\n",
      2 => "\n几许后，又一股光芒从$N的身体里流出，进入魔尊舍利……\n",
      3 => "\n过了一会儿，又是一股光芒从魔尊舍利中慢慢流出，流入了$N的身体……\n",
      4 => "\n随即又见一股光芒从$N的身体转入魔尊舍利……\n",
      5 => "\n刹那间光华暴涨，光芒又从魔尊舍利中流到$N的身体……\n",
      6 => "\n只见$N和舍利同时发出无比耀眼的光华。刹那间空气炽热，几欲沸腾，仿佛连天地都快被烧焦一般……\n",
      success: "\n光华稍退，犹见$N全身晶莹剔透，竟发出宝石光泽，似乎已和魔尊舍利合为一体了。\n\n",
      failure: "\n只听$N一声惨叫，经受不住能量的冲击，顿时全身筋脉尽断，鲜血狂喷，身体被炸了个粉碎。\n",
      powder: "\n魔尊舍利上的光华渐渐消逝，变成了一堆粉末。\n",
      tell: "你感到魔尊舍利中的能量源源不绝的流入了你的丹田，顿时有一阵说不出的舒服。\n",
      die_reason: "妄图吸取魔尊舍利，结果全身筋脉尽断而亡。",
      power: "power/魔尊舍利"
    }
  }

  @doc "起链：由 `SkyXi.run/2` 在 `start_busy(60)` 后调用。"
  def start(conn, kind, instance, tick_ms) do
    character = current(conn)
    issued_at = System.monotonic_time(:millisecond)

    character = %{
      character
      | meta: PlayerMeta.put_temp(character.meta, "sky_xi/issued_at", issued_at)
    }

    Records.save(character)
    conn = put_character(conn, character)

    schedule(conn, %{
      kind: kind,
      step: 1,
      issued_at: issued_at,
      instance_id: Map.get(instance, :id),
      tick_ms: tick_ms
    })

    conn
  end

  @doc "事件入口：逐拍推进并结算第 7 拍。"
  def step(conn, %{data: data}) do
    character = current(conn)
    issued_at = Map.get(data, :issued_at)
    temp = Map.get(character.meta, :temp) || %{}

    if is_integer(issued_at) and Map.get(temp, "sky_xi/issued_at") == issued_at do
      kind = Map.get(data, :kind)
      step_no = Map.get(data, :step) || 1
      texts = @visions[kind]

      if is_map(texts) and is_integer(step_no) and step_no >= 1 and step_no <= 7 do
        # LPC xiqu7 没有独立拍文案，直接分成功/死亡两路
        conn =
          if step_no < 7 do
            Helpers.broadcast_vision(conn, character.room_id, texts[step_no])
          else
            conn
          end

        advance(conn, character, texts, data, step_no)
      else
        conn
      end
    else
      conn
    end
  end

  def step(conn, _event), do: conn

  defp advance(conn, _character, _texts, data, step_no) when step_no < 7 do
    schedule(conn, Map.put(data, :step, step_no + 1))
  end

  defp advance(conn, character, texts, data, 7) do
    kind = Map.get(data, :kind)
    instance_id = Map.get(data, :instance_id)
    roll = roll_for(conn, data)

    vitals = character.meta.vitals || %{}
    stats = character.meta.stats || %Stats{}

    qualified? =
      (vitals.max_neili || 0) > 5000 and
        (vitals.max_jingli || 0) > 1200 and
        (stats.combat_exp || 0) > 2_000_000 and
        (Stats.skill(stats, "force") || 0) > 330 and
        (kind != "sheli" or Helpers.flag?(character, "power/何氏壁"))

    conn =
      if qualified? do
        conn
        |> Helpers.broadcast_vision(character.room_id, texts[:success])
        |> Helpers.render_to_player(texts[:tell])
        |> apply_success(character, texts, roll)
      else
        apply_failure(conn, character, texts)
      end

    conn = destroy_instance(conn, current(conn), instance_id)

    conn =
      conn
      |> Helpers.broadcast_vision(current(conn).room_id, texts[:powder])
      |> clear_chain_mark()

    if qualified? do
      conn
    else
      character = current(conn)

      character = %{
        character
        | meta: PlayerMeta.put_temp(character.meta, "die_reason", texts[:die_reason])
      }

      case Damage.die(character) do
        {:ok, dead} -> put_character(conn, dead)
        _ -> conn
      end
    end
  end

  defp apply_success(conn, character, texts, {exp, pot, li1, li2}) do
    vitals = character.meta.vitals || %{}
    stats = character.meta.stats || %Stats{}

    vitals = %{
      vitals
      | qi: vitals.max_qi || 0,
        jing: vitals.max_jing || 0,
        jingli: vitals.max_jingli || 0,
        neili: (vitals.max_neili || 0) + li1,
        max_neili: (vitals.max_neili || 0) + li1,
        max_jingli: (vitals.max_jingli || 0) + li2,
        food: Damage.max_food_capacity(character),
        water: Damage.max_water_capacity(character)
    }

    stats = %{
      stats
      | combat_exp: (stats.combat_exp || 0) + exp,
        potential: min((stats.potential || 0) + pot, Stats.potential_limit(stats))
    }

    {stats, _} = LearnGate.improve_skill(stats, "force")

    env = Map.put(character.meta.env || %{}, texts[:power], 1)

    character = %{
      character
      | meta: %{
          character.meta
          | vitals: vitals,
            stats: stats,
            env: env
        }
    }

    conn =
      conn
      |> put_character(character)
      |> ConditionEvent.clear_all()

    gain_text =
      "你获得了#{chinese_number(exp)}点经验、" <>
        "#{chinese_number(pot)}点潜能、" <>
        "#{chinese_number(li1)}点最大内力和\n" <>
        "#{chinese_number(li2)}点最大精力。\n"

    Helpers.render_to_player(conn, gain_text)
  end

  defp apply_failure(conn, character, texts) do
    Helpers.broadcast_vision(conn, character.room_id, texts[:failure])
  end

  defp destroy_instance(conn, character, instance_id) do
    inventory = List.wrap(character.inventory)

    if Enum.any?(inventory, &(&1.id == instance_id)) do
      character = %{character | inventory: Enum.reject(inventory, &(&1.id == instance_id))}
      Records.save(character)
      put_character(conn, character)
    else
      Room.remove_item(character.room_id, instance_id)
      conn
    end
  end

  defp clear_chain_mark(conn) do
    character = current(conn)

    character = %{
      character
      | meta: PlayerMeta.delete_temp(character.meta, "sky_xi/issued_at")
    }

    Records.save(character)
    put_character(conn, character)
  end

  defp roll_for(conn, data) do
    case Map.get(conn.private, :sky_xi_roll) || Map.get(data, :roll) do
      {exp, pot, li1, li2} ->
        {exp, pot, li1, li2}

      _ ->
        {
          30_000 + :rand.uniform(10_000) - 1,
          5_000 + :rand.uniform(3_000) - 1,
          300 + :rand.uniform(100) - 1,
          300 + :rand.uniform(100) - 1
        }
    end
  end

  defp schedule(conn, data) do
    case current(conn) do
      %{pid: pid} when is_pid(pid) ->
        delay = delay_for(data.step, Map.get(data, :tick_ms))
        Process.send_after(pid, %Event{from_pid: self(), topic: @topic, data: data}, delay)
        conn

      _ ->
        conn
    end
  end

  defp delay_for(_step, tick_ms) when is_integer(tick_ms) and tick_ms >= 0, do: tick_ms
  defp delay_for(step, _), do: Map.get(@delays, step, 4000)

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  # chinesed.c chinese_number（同 answer_command.ex 的移植）
  defp chinese_number(i) when i < 0, do: "负" <> chinese_number(-i)
  defp chinese_number(i) when i < 11, do: Enum.at(@c_num, i)
  defp chinese_number(i) when i < 20, do: "十" <> Enum.at(@c_num, i - 10)

  defp chinese_number(i) when i < 100 do
    if rem(i, 10) != 0,
      do: Enum.at(@c_num, div(i, 10)) <> "十" <> Enum.at(@c_num, rem(i, 10)),
      else: Enum.at(@c_num, div(i, 10)) <> "十"
  end

  defp chinese_number(i) when i < 1000 do
    case rem(i, 100) do
      0 -> Enum.at(@c_num, div(i, 100)) <> "百"
      r when r < 10 -> Enum.at(@c_num, div(i, 100)) <> "百零" <> chinese_number(r)
      r -> Enum.at(@c_num, div(i, 100)) <> "百" <> chinese_number(r)
    end
  end

  defp chinese_number(i) when i < 10_000 do
    case rem(i, 1000) do
      0 -> Enum.at(@c_num, div(i, 1000)) <> "千"
      r when r < 100 -> Enum.at(@c_num, div(i, 1000)) <> "千零" <> chinese_number(r)
      r -> Enum.at(@c_num, div(i, 1000)) <> "千" <> chinese_number(r)
    end
  end

  defp chinese_number(i) do
    case rem(i, 10_000) do
      0 -> chinese_number(div(i, 10_000)) <> "万"
      r when r < 1000 -> chinese_number(div(i, 10_000)) <> "万零" <> chinese_number(r)
      r -> chinese_number(div(i, 10_000)) <> "万" <> chinese_number(r)
    end
  end
end
