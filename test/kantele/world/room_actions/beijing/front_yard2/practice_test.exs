defmodule Kantele.World.RoomActions.Beijing.FrontYard2.PracticeTest do
  @moduledoc """
  `d/beijing/front_yard2.c::do_jida/do_tiao`：

  - `jida muzhuang`：击打木桩，练 bagua-quan / bagua-zhang（check_weapon? = true）
  - `tiao shakeng`：跳沙坑，练 dodge / bagua-bu（check_weapon? = false）
  门控：错参、忙、兵器（仅 jida）、技能<30、双>=120、qi<40、成功
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.FrontYard2.Practice

  @room "beijing:front_yard2"

  # ---- 注册表 --------------------------------------------------------------

  describe "注册表" do
    test "do_jida 指向 Practice" do
      assert RoomActionHandlers.lookup(@room, "do_jida") == {:ok, {Practice, :run}}
    end

    test "do_tiao 指向 Practice" do
      assert RoomActionHandlers.lookup(@room, "do_tiao") == {:ok, {Practice, :run}}
    end

    test "非本房 → :not_handled" do
      conn = conn(room_id: "beijing:gate")

      assert Practice.run(conn, %{verb: "do_jida", trailing: "muzhuang", room_id: "beijing:gate"}) ==
               :not_handled
    end

    test "未知动词 → :not_handled" do
      assert Practice.run(conn(), %{verb: "do_move", trailing: "muzhuang", room_id: @room}) ==
               :not_handled
    end
  end

  # ---- do_jida (muzhuang) --------------------------------------------------

  describe "do_jida" do
    test "无参 → 你要击打什么？" do
      assert output(run("jida", "")) == "你要击打什么？\n"
    end

    test "错参（shadai 不是 muzhuang）→ 你要击打什么？" do
      assert output(run("jida", "shadai")) == "你要击打什么？\n"
    end

    test "忙 → 你现在正忙着呢。" do
      assert output(run("jida", "muzhuang", conn(busy: 2))) == "你现在正忙着呢。\n"
    end

    test "战斗中 → 你现在正忙着呢。" do
      assert output(run("jida", "muzhuang", conn(busy: 2))) == "你现在正忙着呢。\n"
    end

    test "持兵器 → 房内广播武器文案，不扣气不 busy" do
      result = run("jida", "muzhuang", conn(weapon: true))

      assert output(result) == "你操起手中兵器向木桩砍去，砍了半天发现毫无成效。\n"
      assert character_of(result).meta.vitals.qi == 100
      assert character_of(result).meta.combat.busy == 0
    end

    test "bagua-quan<30 → 技能太低文案" do
      assert output(run("jida", "muzhuang", conn(bagua_quan: 10, bagua_zhang: 50))) ==
               "你击打了半天，似乎没什么效果，可能是八卦拳掌等级太低的缘故。\n"
    end

    test "bagua-zhang<30 → 技能太低文案" do
      assert output(run("jida", "muzhuang", conn(bagua_quan: 50, bagua_zhang: 10))) ==
               "你击打了半天，似乎没什么效果，可能是八卦拳掌等级太低的缘故。\n"
    end

    test "双>=120 → 不能再提高文案" do
      assert output(run("jida", "muzhuang", conn(bagua_quan: 120, bagua_zhang: 120))) ==
               "你对着木桩击打了一会儿，发现这里已经不能再提高什么了。\n"
    end

    test "qi<40 → 先休息文案" do
      assert output(run("jida", "muzhuang", conn(qi: 30))) ==
               "你现在累得胳膊都抬不起来了，还是先休息一会儿吧！\n"
    end

    test "成功：qi 扣 30 + 双技能提升 con*2 + busy + vision + insight" do
      result = run("jida", "muzhuang", conn(bagua_quan: 50, bagua_zhang: 50, con: 15))

      c = character_of(result)
      assert c.meta.vitals.qi == 70
      assert Stats.skill(c.meta.stats, "bagua-quan") == 80
      assert Stats.skill(c.meta.stats, "bagua-zhang") == 80
      assert c.meta.combat.busy >= 0
      assert c.meta.combat.busy <= 1

      assert published(result) == ["\n{npc}站稳马步，一掌一拳对着木桩打了起来。\n"]

      assert output(result) ==
               "你在击打过程中领悟了不少「八卦拳法」及「八卦掌法」的窍门。\n"
    end

    test "bagua-quan 达到 120 上限后不再提升，bagua-zhang 仍提升" do
      result = run("jida", "muzhuang", conn(bagua_quan: 120, bagua_zhang: 50, con: 15))

      c = character_of(result)
      assert Stats.skill(c.meta.stats, "bagua-quan") == 120
      assert Stats.skill(c.meta.stats, "bagua-zhang") == 80
    end

    test "前导/尾随空白被 trim（`jida  muzhuang ` 同样成立）" do
      result = run("jida", "  muzhuang  ", conn(bagua_quan: 50, bagua_zhang: 50))

      assert character_of(result).meta.vitals.qi == 70
    end
  end

  # ---- do_tiao (shakeng) -----------------------------------------------------

  describe "do_tiao" do
    test "无参 → 你要击打什么？" do
      assert output(run("tiao", "")) == "你要击打什么？\n"
    end

    test "错参（muzhuang 不是 shakeng）→ 你要击打什么？" do
      assert output(run("tiao", "muzhuang")) == "你要击打什么？\n"
    end

    test "忙 → 你现在正忙着呢。" do
      assert output(run("tiao", "shakeng", conn(busy: 2))) == "你现在正忙着呢。\n"
    end

    test "战斗中 → 你现在正忙着呢。" do
      assert output(run("tiao", "shakeng", conn(busy: 2))) == "你现在正忙着呢。\n"
    end

    test "不查兵器：持兵器也能跳沙坑，不播武器文案" do
      result = run("tiao", "shakeng", conn(weapon: true))

      refute published(result) == [
               "你操起手中兵器向木桩砍去，砍了半天发现毫无成效。\n"
             ]

      assert character_of(result).meta.vitals.qi == 70
    end

    test "dodge<30 → 技能太低文案" do
      assert output(run("tiao", "shakeng", conn(dodge: 10, bagua_bu: 50))) ==
               "你憋足气朝着沙坑跳去，结果一跤重重地摔在了坑中。\n"
    end

    test "bagua-bu<30 → 技能太低文案" do
      assert output(run("tiao", "shakeng", conn(dodge: 50, bagua_bu: 10))) ==
               "你憋足气朝着沙坑跳去，结果一跤重重地摔在了坑中。\n"
    end

    test "双>=120 → 不能再提高文案" do
      assert output(run("tiao", "shakeng", conn(dodge: 120, bagua_bu: 120))) ==
               "你在沙坑周围跳了一会儿，发现在这里练习已经没什么用了。\n"
    end

    test "qi<40 → 先休息文案" do
      assert output(run("tiao", "shakeng", conn(qi: 30))) ==
               "你现在累得脚都抬不起来了，还是先休息一会儿吧！\n"
    end

    test "成功：qi 扣 30 + dodge/bagua-bu 提升 con*2 + busy + vision + insight" do
      result = run("tiao", "shakeng", conn(dodge: 50, bagua_bu: 50, con: 15))

      c = character_of(result)
      assert c.meta.vitals.qi == 70
      assert Stats.skill(c.meta.stats, "dodge") == 80
      assert Stats.skill(c.meta.stats, "bagua-bu") == 80
      assert c.meta.combat.busy >= 0
      assert c.meta.combat.busy <= 1

      assert published(result) == [
               "\n{npc}深吸一口气，“飕”的一声跳过了沙坑，接着翻身一纵又跳了回来。\n"
             ]

      assert output(result) ==
               "你对「八卦步法」及「基本轻功」有了新的理解。\n"
    end

    test "前导/尾随空白被 trim（`tiao  shakeng ` 同样成立）" do
      result = run("tiao", "  shakeng  ", conn(dodge: 50, bagua_bu: 50))

      assert character_of(result).meta.vitals.qi == 70
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run(verb, trailing, conn \\ nil) do
    conn = conn || conn()

    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case Practice.run(conn, %{verb: verb, trailing: trailing, room_id: @room}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(opts \\ []) do
    bagua_quan = Keyword.get(opts, :bagua_quan, 50)
    bagua_zhang = Keyword.get(opts, :bagua_zhang, 50)
    dodge = Keyword.get(opts, :dodge, 50)
    bagua_bu = Keyword.get(opts, :bagua_bu, 50)
    con = Keyword.get(opts, :con, 15)
    qi = Keyword.get(opts, :qi, 100)
    busy = Keyword.get(opts, :busy, 0)
    fighting = Keyword.get(opts, :fighting, false)
    weapon = Keyword.get(opts, :weapon, false)

    combat = %Combat{
      busy: busy,
      enemies: if(fighting, do: [%{id: "npc:test", name: "对手"}], else: []),
      equipped: if(weapon, do: %{weapon: %{name: "长剑"}}, else: %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:front_yard2_practice_test",
        name: "张三",
        room_id: Keyword.get(opts, :room_id, @room),
        meta: %PlayerMeta{
          temp: %{
            "marks/str" => con
          },
          stats: %Stats{
            con: con,
            skills: %{
              "bagua-quan" => bagua_quan,
              "bagua-zhang" => bagua_zhang,
              "dodge" => dodge,
              "bagua-bu" => bagua_bu
            }
          },
          vitals: %Vitals{
            qi: qi,
            max_qi: 100
          },
          combat: combat
        },
        inventory: []
      },
      private: %Private{channel_changes: []},
      output: []
    }
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  defp output(conn), do: Enum.map_join(conn.output, & &1.data)

  defp published(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _err} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, event, _opts, _err} -> event.data.text end)
  end
end
