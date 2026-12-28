defmodule Kantele.World.RoomActions.Wudu.Liandu.Lianzhi do
  @moduledoc """
  #65 `d/wudu/liandu.c::do_lianzhi` + `liandu`（练毒室六方炼毒）。

  玩家侧门控（逐字顺序）：

  1. 门派须为「五毒教」；2. 未处于炼毒中（`temp liandu/wudu`）；3. 非 busy；
  4. `wudu-qishu >= 60`；5. `jing/qi >= 80`；6. 六方可选；7. 原料齐备。

  扣原料后置 `temp liandu/wudu = <key>`、广播投炉文案、`start_busy(time/2+1)`、
  `time = 15 + random(15)` 秒后经 `trap/effect` 的 `{:wudu_finish_liandu, key, lvl}`
  伪效果投回角色进程结算（成功/失败、毒物实例、经验/潜能/阅历、技能提升）。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:liandu"
  @flag "liandu/wudu"

  @recipes %{
    "heding hong" => %{
      key: "hedinghong",
      materials: ["du nang", "shexin zi", "qianri zui"],
      item: "wudu:poison_hedinghong",
      name: "鹤顶红剧毒",
      duration: 15,
      bonus: false
    },
    "furou gao" => %{
      key: "furougao",
      materials: ["du nang", "fugu cao", "chuanxin lian"],
      item: "wudu:poison_furougao",
      name: "腐肉膏剧毒",
      duration: 15,
      bonus: false
    },
    "kongque dan" => %{
      key: "kongquedan",
      materials: ["du nang", "fugu cao", "qianri zui"],
      item: "wudu:poison_kongquedan",
      name: "孔雀胆剧毒",
      duration: 15,
      bonus: false
    },
    "chixie fen" => %{
      key: "chixiefen",
      materials: ["du nang", "shexin zi", "duanchang cao"],
      item: "wudu:poison_chixiefen",
      name: "赤蝎粉剧毒",
      duration: 15,
      bonus: false
    },
    "duanchang san" => %{
      key: "duanchangsan",
      materials: ["du nang", "duanchang cao", "chuanxin lian"],
      item: "wudu:poison_duanchangsan",
      name: "断肠散剧毒",
      duration: 15,
      bonus: false
    },
    "wusheng san" => %{
      key: "wushengsan",
      materials: [
        "du nang",
        "heding hong",
        "duanchang san",
        "furou gao",
        "chixie fen",
        "kongque dan",
        "jinshe duye"
      ],
      item: "wudu:poison_wushengsan",
      name: "五圣散剧毒",
      duration: 25,
      bonus: true
    }
  }

  @impl true
  def run(conn, %{verb: "lianzhi", trailing: arg, room_id: @room_id}) do
    lianzhi(conn, String.trim(arg))
  end

  def run(_conn, _params), do: :not_handled

  defp lianzhi(conn, arg) do
    character = Common.current(conn)

    cond do
      Common.family_name(character) != "五毒教" ->
        Common.render(conn, "你不知道该如何下手。\n")

      Common.truthy?(Map.get(Common.temp(character), @flag)) ->
        Common.render(conn, "你现在正炼着呢，切勿分心。\n")

      Common.busy?(character) ->
        Common.render(conn, "你现在正忙着呢。\n")

      Common.skill(character, "wudu-qishu") < 60 ->
        Common.render(conn, "你的五毒奇术不够娴熟，无法炼毒。\n")

      Common.jing(character) < 80 or Common.qi(character) < 80 ->
        Common.render(conn, "你现在的精神状况不佳，无法炼毒。\n")

      not Map.has_key?(@recipes, arg) ->
        Common.render(conn, "你要炼制什么毒药？\n")

      true ->
        recipe = @recipes[arg]

        if Enum.all?(recipe.materials, &Common.carries?(character, &1)) do
          time = 15 + :rand.uniform(15) - 1

          conn
          |> Common.consume_items(recipe.materials)
          |> Common.put_temp(@flag, recipe.key)
          |> Common.vision(@room_id, "\n$N将身上的药品投入丹炉，按照秘法小心炼制起来。\n\n")
          |> Common.start_busy(div(time, 2) + 1)
          |> schedule_finish(character.pid, recipe.key, time)
        else
          Common.render(conn, "你身上的原料不齐，无法炼毒。\n")
        end
    end
  end

  defp schedule_finish(conn, pid, key, time) do
    if is_pid(pid) do
      # LPC lvl = poison/2 + wudu-qishu + 10（在投炉当下取技能值）
      character = Common.current(conn)
      lvl = div(Common.skill(character, "poison"), 2) + Common.skill(character, "wudu-qishu") + 10
      :timer.apply_after(time * 1000, __MODULE__, :fire, [pid, @room_id, key, lvl])
    end

    conn
  end

  @doc "`:timer.apply_after/4` 回调：向角色进程发出炼毒结算伪效果。"
  def fire(pid, room_id, key, lvl) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:wudu_finish_liandu, key, lvl}]}
    })

    :ok
  end

  def fire(_pid, _room_id, _key, _lvl), do: :ok

  @doc "角色进程内结算（由 `TrapEvent` 的 `{:wudu_finish_liandu, key, lvl}` 调用）。"
  def finish(conn, key, lvl) do
    character = Common.current(conn)

    # LPC `if (environment(me) != this_object()) return;`
    if character.room_id != @room_id or
         Common.get_room_state(@room_id, "liandu_active") == :cancelled do
      conn
    else
      recipe = Enum.find_value(@recipes, fn {_name, r} -> if r.key == key, do: r end)

      if is_nil(recipe) do
        conn
      else
        skill = Common.skill(character, "wudu-qishu")
        failed? = skill > 0 and :rand.uniform(skill) <= 50 and :rand.uniform(3) == 1

        conn =
          conn
          |> Common.damage_vital(:jing, 50 + :rand.uniform(30) - 1)
          |> Common.damage_vital(:qi, 50 + :rand.uniform(30) - 1)
          |> Common.delete_temp(@flag)

        if failed? do
          Common.vision(conn, @room_id, "\n突然间一股腥恶的焦臭至$N身旁传来，看来是炼毒失败了。\n")
        else
          succeed(conn, recipe, lvl)
        end
      end
    end
  end

  defp succeed(conn, recipe, lvl) do
    exp = 300 + :rand.uniform(300) - 1
    pot = 100 + :rand.uniform(200) - 1
    sco = 100 + :rand.uniform(100) - 1
    character = Common.current(conn)
    player_id = List.first(String.split(to_string(character.id), ":")) || ""

    conn =
      conn
      |> Common.vision(
        @room_id,
        "\n炉顶白雾渐渐转淡，传出阵刺鼻的腥味，$N连忙小心翼翼地将药粉取出。\n"
      )
      |> Common.give_item(recipe.item,
        meta: %{
          poison: %{
            level: lvl,
            id: player_id,
            name: recipe.name,
            duration: recipe.duration
          }
        }
      )

    text = "你炼成了「#{recipe.name}」。\n"

    conn =
      if recipe.bonus do
        conn
        |> Common.render(text)
        |> Common.render("你炼成了五毒教独门秘药「#{recipe.name}」。\n")
        |> Common.add_rewards(%{combat_exp: exp, potential: pot, score: sco})
        |> Common.render(
          "你获得了#{ChineseNumber.to_chinese(exp)}点经验、" <>
            "#{ChineseNumber.to_chinese(pot)}点潜能以及" <>
            "#{ChineseNumber.to_chinese(sco)}点江湖阅历。\n"
        )
      else
        Common.render(conn, text)
      end

    add = 50 + Common.int(Common.current(conn))

    conn
    |> Common.gain_skill("poison", add)
    |> Common.gain_skill("wudu-qishu", add)
    |> Common.render("炼毒过程中你的「基本毒技」和「五毒奇术」提高了！\n\n")
  end
end
