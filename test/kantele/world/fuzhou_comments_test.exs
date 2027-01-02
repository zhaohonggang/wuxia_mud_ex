defmodule Kantele.World.FuzhouCommentsTest do
  @moduledoc """
  #41 `data/world/fuzhou.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}

  alias Kantele.World.{
    ExitVetoContext,
    ItemActionHandlers,
    Items,
    Loader,
    LpcCondition,
    Room,
    RoomActionHandlers,
    RoomItemInit,
    RoomLeaveHandlers
  }

  alias Kantele.World.ItemActions.{FuzhouJiasha, FuzhouTiexiang}
  alias Kantele.World.NpcGreeting
  alias Kantele.World.RoomActions.Fuzhou.Mishi.Jump

  defp player(opts) do
    opts = if is_list(opts), do: Enum.into(opts, %{}), else: opts

    %Character{
      id: Map.get(opts, :id, "player:fuzhou"),
      name: Map.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: Map.get(opts, :room_id, "fuzhou:mishi"),
      inventory: Map.get(opts, :inventory, []),
      meta: %PlayerMeta{
        stats: Map.get(opts, :stats, Stats.new()),
        vitals: Map.get(opts, :vitals, Vitals.new()),
        combat: Map.get(opts, :combat, %Combat{}),
        env: Map.get(opts, :env, %{}),
        temp: Map.get(opts, :temp, %{}),
        password: Map.get(opts, :password, nil)
      }
    }
  end

  defp conn(character, private \\ %{}) do
    base = build_conn(character)
    private = Enum.reduce(private, base.private, fn {k, v}, acc -> Map.put(acc, k, v) end)
    %{base | private: private}
  end

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "fuzhou:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "fuzhou:#{key}"))

  defp npc(world, room_id, name),
    do: Enum.find(world.characters, &(&1.room_id == room_id and &1.name == name))

  defp veto_check(veto, dir, me, context \\ %{}, room \\ nil) do
    LpcCondition.check(
      veto,
      ExitVetoContext.build(dir: dir, me: me, room: room, context: context)
    )
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    for item <- world.items do
      Items.put(item.id, item)
    end

    %{world: world}
  end

  setup do
    Room.delete_state_by_id("fuzhou:mishi", "move")
    :ok
  end

  test "静态配置：房梁袈裟、陈阿婆问候、店小二收钱、物品动作与静态字段", %{world: world} do
    kuihua3 = Enum.find(world.items, &(&1.id == "clone_lib:kuihua3"))
    assert kuihua3 != nil
    assert "jia sha" in kuihua3.meta.aliases
    assert kuihua3.meta.no_sell == 1

    liang = room(world, "liang")
    assert Enum.any?(liang.item_instances, &(&1.item_id == "clone_lib:kuihua3"))

    chen = npc(world, "fuzhou:zahuopu", "陈阿婆")
    assert length(chen.meta.greetings) == 2
    assert Enum.any?(chen.meta.greetings, &(&1 =~ "人客来坐"))
    assert "buy" in chen.meta.init.add_actions

    xiaoer = npc(world, "fuzhou:rongcheng", "店小二")
    assert hd(xiaoer.meta.accept).kind == "fuzhou_xiaoer"
    assert hd(xiaoer.meta.accept).min == 5000

    assert ItemActionHandlers.lookup("do_climb_tiexiang") ==
             {:ok, {FuzhouTiexiang, :run}}

    assert ItemActionHandlers.lookup("do_move_jiasha") ==
             {:ok, {FuzhouJiasha, :run}}

    assert RoomActionHandlers.registered?("fuzhou:mishi", "do_jump")
    assert RoomActionHandlers.registered?("fuzhou:houyuan", "do_break")
    assert RoomActionHandlers.registered?("fuzhou:laozhai", "do_break")

    assert item(world, "tiexiang").meta.actions ==
             [%{verb: "climb", handler: "do_climb_tiexiang"}]

    assert item(world, "jiasha").meta.actions ==
             [%{verb: "move", handler: "do_move_jiasha"}]

    assert item(world, "fotiaoqiang").meta.food_remaining == 10
    assert item(world, "yadan").meta.food_remaining == 1
    assert item(world, "zongzi").meta.food_remaining == 3
    assert item(world, "jiuping").meta.liquid_type == "alcohol"
    assert item(world, "jiuping").meta.liquid.remaining == 15
    assert item(world, "xiuhua").meta.messages.wield =~ "从鬓间拈出一根"

    assert LpcCondition.enforceable?("! me->query_temp('rent_paid') && dir == 'up'")
    assert LpcCondition.enforceable?("me->query_temp('rent_paid') && dir == 'west'")

    assert LpcCondition.enforceable?(
             "objectp(ob = present('ge shiha',environment(me))) && dir != 'east' && living(ob)"
           )
  end

  test "liang init：袈裟在场时首次发现葵花宝典给随机经验/潜能/阅历，再次进入仅播报", %{world: world} do
    character = player(%{room_id: "fuzhou:liang"})
    conn = conn(character)
    jiasha = item(world, "jiasha")

    conn1 =
      RoomItemInit.on_enter(conn, "fuzhou:liang", fn _room_id, keyword ->
        keyword == "jia sha" and jiasha != nil
      end)

    updated = current(conn1)
    assert PlayerMeta.get_temp(updated.meta, "skybook/xiaoao/baodian") == nil

    assert Kantele.Util.TreeMap.query(updated.meta.env || %{}, ["skybook", "xiaoao", "baodian"]) ==
             1

    stats = updated.meta.stats
    assert stats.combat_exp >= 11_000 and stats.combat_exp <= 13_999
    assert stats.potential >= 3_100 and stats.potential <= 3_399
    assert stats.score >= 10 and stats.score <= 59
    assert text(conn1) =~ "你成功的找到了葵花宝典！"
    assert text(conn1) =~ "点经验、"
    assert text(conn1) =~ "点潜\n能以及"

    conn2 = RoomItemInit.on_enter(conn1, "fuzhou:liang", fn _room_id, _keyword -> true end)

    assert String.replace(text(conn2), text(conn1), "") ==
             "\n你刚跃上房梁，顿时发现一件袈裟摆放其中。\n\n"

    assert current(conn2).meta.stats.combat_exp == stats.combat_exp

    conn3 = RoomItemInit.on_enter(conn, "fuzhou:liang", fn _room_id, _keyword -> false end)
    assert text(conn3) == ""
  end

  test "mishi valid_leave：任意方向清 marks/辟1、marks/辟2；rongcheng2 out 清 rent_paid" do
    character =
      player(%{
        temp: %{"marks/辟1" => 1, "marks/辟2" => 1, "rent_paid" => 1}
      })

    conn = conn(character)

    conn = RoomLeaveHandlers.run(conn, "fuzhou:mishi", "down")
    assert PlayerMeta.get_temp(current(conn).meta, "marks/辟1") == nil
    assert PlayerMeta.get_temp(current(conn).meta, "marks/辟2") == nil

    conn = RoomLeaveHandlers.run(conn, "fuzhou:rongcheng2", "down")
    assert PlayerMeta.get_temp(current(conn).meta, "rent_paid") == 1
    conn = RoomLeaveHandlers.run(conn, "fuzhou:rongcheng2", "out")
    assert PlayerMeta.get_temp(current(conn).meta, "rent_paid") == nil
  end

  test "rongcheng / yamen valid_leave：未付账禁上楼、已付账禁西出、戈什哈守衙门", %{world: world} do
    rongcheng = room(world, "rongcheng")

    [up_veto, west_veto] = rongcheng.exit_vetoes

    assert veto_check(up_veto, "up", player(%{temp: %{}})) ==
             {:block, "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！"}

    assert veto_check(west_veto, "west", player(%{temp: %{"rent_paid" => 1}})) ==
             {:block, "店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！ 旁人还以为小店伺候不周呢！"}

    assert veto_check(up_veto, "up", player(%{temp: %{"rent_paid" => 1}})) == :allow

    yamen = room(world, "yamen")
    geshiha = %{Enum.find(world.characters, &(&1.name == "戈什哈")) | pid: self()}
    context = %{characters: [geshiha]}
    yamen_veto = hd(yamen.exit_vetoes)

    assert veto_check(yamen_veto, "north", player(%{}), context, yamen) ==
             {:block, "戈什哈喝道：“施大人已去校场阅兵，你来何干？”"}

    assert veto_check(yamen_veto, "east", player(%{}), context, yamen) == :allow
    assert veto_check(yamen_veto, "north", player(%{}), %{characters: []}, yamen) == :allow
  end

  test "mishi do_jump：dex>=40 跃上房梁并置房间 move；dex<40 与缺 marks/辟2 拒绝" do
    conn = conn(player(%{stats: %{Stats.new() | dex: 40}, temp: %{"marks/辟2" => 1}}))

    assert Jump.run(conn, %{trailing: "other", room_id: "fuzhou:mishi"}) == :not_handled

    conn_no_mark = conn(player(%{stats: %{Stats.new() | dex: 40}}))
    assert text(Jump.run(conn_no_mark, %{trailing: "liang", room_id: "fuzhou:mishi"})) == "什么？\n"

    conn_low = conn(player(%{stats: %{Stats.new() | dex: 39}, temp: %{"marks/辟2" => 1}}))

    assert text(Jump.run(conn_low, %{trailing: "liang", room_id: "fuzhou:mishi"})) =~
             "无奈身法不够敏捷"

    conn_ok = Jump.run(conn, %{trailing: "liang", room_id: "fuzhou:mishi"})
    assert current(conn_ok).room_id == "fuzhou:liang"
    assert text(conn_ok) =~ "\n你纵身轻轻一跃，跳上了房梁。\n\n"
    assert channel_text(conn_ok) =~ "只见测试玩家一纵身跃上了房梁。\n"
    assert channel_text(conn_ok) =~ "只见测试玩家从下面的柴房跃了上来。\n"
  end

  test "xiaofan greeting：男性吆喝大力丸，女性不吆喝", %{world: world} do
    xiaofan = npc(world, "fuzhou:nandajie", "小贩")

    assert NpcGreeting.greet(xiaofan, player(%{env: %{"gender" => "男性"}})) ==
             {:say, ["小贩吆喝道：大力丸，大力丸，一夜管睡百姑娘！"]}

    assert NpcGreeting.greet(xiaofan, player(%{env: %{"gender" => "女性"}})) == :skip
  end

  test "FuzhouXiaoerAccept：>= 5000 钱币置 rent_paid，不足不命中", %{world: world} do
    xiaoer = npc(world, "fuzhou:rongcheng", "店小二")
    assert hd(xiaoer.meta.accept).kind == "fuzhou_xiaoer"
    assert hd(xiaoer.meta.accept).min == 5000
    assert Enum.join(hd(xiaoer.meta.accept).msg) =~ "客官请上楼歇息"

    Items.put("test:fuzhou_gold_low", %Kalevala.World.Item{
      id: "test:fuzhou_gold_low",
      name: "黄金",
      meta: %{"is_money" => true, "amount" => 4999}
    })

    Items.put("test:fuzhou_gold_ok", %Kalevala.World.Item{
      id: "test:fuzhou_gold_ok",
      name: "黄金",
      meta: %{"is_money" => true, "amount" => 5000}
    })

    c = conn(player([]))
    data = %{reply_to: self(), from_id: "player:fuzhou"}

    :ok =
      Kantele.World.FuzhouXiaoerAccept.handle(
        c,
        xiaoer,
        %{id: "i1", item_id: "test:fuzhou_gold_low"},
        data,
        "测试玩家"
      )

    refute_received %Event{topic: "give_character_object/result"}

    :ok =
      Kantele.World.FuzhouXiaoerAccept.handle(
        c,
        xiaoer,
        %{id: "i2", item_id: "test:fuzhou_gold_ok"},
        data,
        "测试玩家"
      )

    assert_received %Event{
      topic: "give_character_object/result",
      data: %{ok: true, temp_set: %{"rent_paid" => 1}, message: msg}
    }

    assert msg =~ "多谢您老，客官请上楼歇息。"
  end

  test "tiexiang do_climb：爬箱置 marks/跳1，重复拒绝，错词拒绝", %{world: world} do
    tiexiang = item(world, "tiexiang")
    conn = conn(player(%{room_id: "fuzhou:houyuan"}))

    assert FuzhouTiexiang.run(conn, %{
             verb: "climb",
             trailing: "other",
             room_id: "fuzhou:houyuan",
             item: tiexiang
           })
           |> text() == "你要往哪儿爬？\n"

    conn1 =
      FuzhouTiexiang.run(conn, %{
        verb: "climb",
        trailing: "tie xiang",
        room_id: "fuzhou:houyuan",
        item: tiexiang
      })

    assert text(conn1) == "你爬上箱子。\n"
    assert channel_text(conn1) =~ "测试玩家爬上箱子。\n"
    assert PlayerMeta.get_temp(current(conn1).meta, "marks/跳1") == 1

    conn2 =
      FuzhouTiexiang.run(conn1, %{
        verb: "climb",
        trailing: "xiang",
        room_id: "fuzhou:houyuan",
        item: tiexiang
      })

    assert String.ends_with?(text(conn2), "你怎么爬个没完没了？\n")
  end

  test "jiasha do_move：巫师挪动只打喷嚏，非巫师中毒死亡，错词 :not_handled", %{world: world} do
    jiasha = item(world, "jiasha")
    conn_wiz = conn(player(%{room_id: "fuzhou:liang", password: "secret"}))
    conn_user = conn(player(%{room_id: "fuzhou:liang"}))

    assert FuzhouJiasha.run(conn_wiz, %{
             verb: "move",
             trailing: "other",
             room_id: "fuzhou:liang",
             item: jiasha
           }) == :not_handled

    conn_sneeze =
      FuzhouJiasha.run(conn_wiz, %{
        verb: "move",
        trailing: "jia sha",
        room_id: "fuzhou:liang",
        item: jiasha
      })

    assert channel_text(conn_sneeze) =~ "呛得{npc}直打喷嚏"
    assert current(conn_sneeze).meta.vitals.qi > 0

    conn_die =
      FuzhouJiasha.run(conn_user, %{
        verb: "move",
        trailing: "jia sha",
        room_id: "fuzhou:liang",
        item: jiasha
      })

    assert channel_text(conn_die) =~ "冒出一股毒气，钻进{npc}的鼻子中"
    assert current(conn_die).meta.vitals.qi == 1
    assert current(conn_die).meta.damage.ghost == true
  end
end
