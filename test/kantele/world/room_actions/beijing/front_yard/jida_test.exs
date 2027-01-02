defmodule Kantele.World.RoomActions.Beijing.FrontYard.JidaTest do
  @moduledoc """
  `d/beijing/front_yard.c::do_jida`（`jida shadai`）：

  击打沙袋，空手练 cuff / strike：

  - 错参 → 「你要击打什么？\n」
  - 忙 → 「你现在正忙着。\n」
  - 持兵器 → 房内广播武器文案
  - 技能低（cuff<30 或 strike<30）→ 「你击打半天，手都打出茧了，可还是什么都没学到，可能是拳掌等级太低的缘故。\n」
  - 技能满（双>=120）→ 「你对着沙袋击打了一会儿，发现这里已经不能再提高什么了。\n」
  - 气<40 → 「你现在累得胳膊都抬不起来了，先休息一会儿吧。\n」
  - 成功 → receive_damage("qi",30) + improve cuff/strike(con*2，上限120) + busy(random(2)) +
    房内 vision + 个人 insight

  注意：Jida.run 不校验 verb/room_id（与 shaolin:shang_lianwuw/Jida 同构），故不测
  「未知动词/非本房 → :not_handled」——那两条由调用方/注册表层保证。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Beijing.FrontYard.Jida

  @room "beijing:front_yard"

  # ---- 注册表 --------------------------------------------------------------

  describe "注册表" do
    test "do_jida 指向 Jida" do
      assert Kantele.World.RoomActionHandlers.lookup(@room, "do_jida") ==
               {:ok, {Jida, :run}}
    end
  end

  # ---- do_jida -------------------------------------------------------------

  describe "do_jida" do
    test "无参 → 你要击打什么？" do
      assert output(run("do_jida", "")) == "你要击打什么？\n"
    end

    test "错参（muzhuang 不是 shadai）→ 你要击打什么？" do
      assert output(run("do_jida", "muzhuang")) == "你要击打什么？\n"
    end

    test "忙 → 你现在正忙着。" do
      assert output(run("do_jida", "shadai", conn(busy: 2))) == "你现在正忙着。\n"
    end

    test "持兵器 → 房内广播武器破袋文案" do
      result = run("do_jida", "shadai", conn(weapon: true))

      assert published(result) == [
               "你操起手中兵器向沙袋砍去，「哧”的一声沙袋应声而破，里面的沙流了一地。\n"
             ]

      # 持兵器时不扣气、不提升、不 busy
      assert character_of(result).meta.vitals.qi == 100
      assert character_of(result).meta.combat.busy == 0
    end

    test "cuff<30 → 技能太低文案" do
      assert output(run("do_jida", "shadai", conn(cuff: 10, strike: 50))) ==
               "你击打半天，手都打出茧了，可还是什么都没学到，可能是拳掌等级太低的缘故。\n"
    end

    test "strike<30 → 技能太低文案" do
      assert output(run("do_jida", "shadai", conn(cuff: 50, strike: 10))) ==
               "你击打半天，手都打出茧了，可还是什么都没学到，可能是拳掌等级太低的缘故。\n"
    end

    test "双>=120 → 不能再提高文案" do
      assert output(run("do_jida", "shadai", conn(cuff: 120, strike: 120))) ==
               "你对着沙袋击打了一会儿，发现这里已经不能再提高什么了。\n"
    end

    test "qi<40 → 先休息文案" do
      assert output(run("do_jida", "shadai", conn(qi: 30))) ==
               "你现在累得胳膊都抬不起来了，先休息一会儿吧。\n"
    end

    test "成功：qi 扣 30 + cuff/strike 提升 con*2 + busy + vision + insight" do
      result = run("do_jida", "shadai", conn(cuff: 50, strike: 50, con: 15))

      c = character_of(result)
      assert c.meta.vitals.qi == 70
      # con*2 = 30，cuff 50+30=80，strike 50+30=80（未到上限 120）
      assert Stats.skill(c.meta.stats, "cuff") == 80
      assert Stats.skill(c.meta.stats, "strike") == 80
      assert c.meta.combat.busy >= 0
      assert c.meta.combat.busy <= 1

      assert published(result) == ["\n{npc}站稳马步，一掌一拳对着沙袋打了起来。\n"]

      assert output(result) ==
               "你在击打过程中领悟了不少「基本拳法」及「基本掌法」的窍门。\n"
    end

    test "cuff 达到 120 上限后不再提升，strike 仍提升" do
      result = run("do_jida", "shadai", conn(cuff: 120, strike: 50, con: 15))

      c = character_of(result)
      assert Stats.skill(c.meta.stats, "cuff") == 120
      # 50 + 30
      assert Stats.skill(c.meta.stats, "strike") == 80
    end

    test "前导/尾随空白被 trim（`jida  shadai ` 同样成立）" do
      result = run("do_jida", "  shadai  ", conn(cuff: 50, strike: 50))

      assert character_of(result).meta.vitals.qi == 70
    end
  end

  # ---- helpers --------------------------------------------------------------

  defp run(verb, trailing, conn \\ nil) do
    conn = conn || conn()

    conn = %{conn | output: [], private: %{conn.private | channel_changes: []}}

    case Jida.run(conn, %{verb: verb, trailing: trailing, room_id: @room}) do
      {:handled, conn2} -> conn2
      other -> other
    end
  end

  defp conn(opts \\ []) do
    cuff = Keyword.get(opts, :cuff, 50)
    strike = Keyword.get(opts, :strike, 50)
    con = Keyword.get(opts, :con, 15)
    qi = Keyword.get(opts, :qi, 100)
    busy = Keyword.get(opts, :busy, 0)
    weapon = Keyword.get(opts, :weapon, false)

    combat = %Combat{
      busy: busy,
      enemies: [],
      equipped: if(weapon, do: %{weapon: %{name: "长剑"}}, else: %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:front_yard_jida_test",
        name: "张三",
        room_id: @room,
        meta: %PlayerMeta{
          temp: %{
            "marks/str" => con
          },
          stats: %Stats{
            con: con,
            skills: %{
              "cuff" => cuff,
              "strike" => strike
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
