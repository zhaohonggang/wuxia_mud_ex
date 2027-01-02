defmodule Kantele.World.SkyCommentsTest do
  @moduledoc """
  #31 `data/world/sky.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.Character.Conn, only: [get_session: 2]
  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{Combat, CoagentEvent, PlayerMeta, SkyXiStepEvent, Stats, Vitals}
  alias Kantele.World.{ItemActionHandlers, ItemDrinks, ItemEats, Loader, RoomActionHandlers}
  alias Kantele.World.ItemActions.SkyXi
  alias Kantele.World.RoomActions.Sky.Yunti

  defp player(opts \\ []) do
    stats = %{
      Stats.new()
      | combat_exp: Keyword.get(opts, :combat_exp, 3_000_000),
        skills:
          Map.merge(
            %{"force" => Keyword.get(opts, :force, 400), "dodge" => 100},
            Keyword.get(opts, :skills, %{})
          )
    }

    vitals =
      %Vitals{
        qi: 100,
        max_qi: 5000,
        jing: 100,
        max_jing: 5000,
        neili: 100,
        max_neili: 6000,
        jingli: 100,
        max_jingli: 1500
      }
      |> Map.merge(Keyword.get(opts, :vitals, %{}))

    %Character{
      id: "player:sky",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "sky:sky1"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, %Combat{}),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp conn(character, private \\ %{}) do
    base = build_conn(character)
    private = Enum.reduce(private, base.private, fn {k, v}, acc -> Map.put(acc, k, v) end)
    %{base | private: private}
  end

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp loaded(world, key) do
    Enum.find(world.items, &(&1.id == "sky:#{key}"))
  end

  defp character(world, name) do
    Enum.find(world.characters, &(&1.name == name))
  end

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp vision(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  test "sky1-sky5 do_move 守卫拦阻与无守卫逐层上升" do
    for room <- ~w(sky:sky1 sky:sky2 sky:sky3 sky:sky4 sky:sky5) do
      assert {:ok, {Yunti, :run}} = RoomActionHandlers.lookup(room, "do_move")
    end

    c = conn(player(room_id: "sky:sky1"), sky_guard_present: true)
    assert Yunti.run(c, %{trailing: "", room_id: "sky:sky1"}) == :not_handled
    assert Yunti.run(c, %{trailing: "other", room_id: "sky:sky1"}) == :not_handled
    assert text(Yunti.run(c, %{trailing: "yunti", room_id: "sky:sky1"})) =~ "只听铁传甲一声暴喝"
    assert text(Yunti.run(c, %{trailing: "yunti", room_id: "sky:sky2"})) =~ "剑气纵横"
    assert text(Yunti.run(c, %{trailing: "yunti", room_id: "sky:sky3"})) =~ "你还是下来吧"
    assert text(Yunti.run(c, %{trailing: "yunti", room_id: "sky:sky4"})) =~ "挡在你面前"
    assert text(Yunti.run(c, %{trailing: "yunti", room_id: "sky:sky5"})) =~ "挡在你面前"

    c2 = conn(player(room_id: "sky:sky1"), sky_guard_present: false)
    moved = Yunti.run(c2, %{trailing: "yunti", room_id: "sky:sky1"})
    assert vision(moved) =~ "顺着云梯轻轻一纵"
    assert current(moved).room_id == "sky:sky2"

    assert Yunti.run(conn(player(room_id: "sky:sky5"), sky_guard_present: false), %{
             trailing: "yunti",
             room_id: "sky:sky5"
           })
           |> current()
           |> Map.get(:room_id) == "mudren:workroom"
  end

  test "寇仲 / 徐子陵 kill_ob 互救链数据落地与事件", %{world: world} do
    kou = character(world, "寇仲")
    xu = character(world, "徐子陵")

    assert Enum.any?(
             kou.meta.coagents,
             &(&1["id"] == "xu ziling" and &1["startroom"] == "sky:sky4" and
                 &1["help_msg"] =~ "阁下欺人太甚")
           )

    assert Enum.any?(
             xu.meta.coagents,
             &(&1["id"] == "kou zhong" and &1["startroom"] == "sky:sky4" and
                 &1["help_msg"] =~ "阁下欺人太甚")
           )

    attacker = %{id: "player:sky", pid: self(), name: "测试玩家", room_id: "sky:sky4"}
    c = conn(player(room_id: "sky:sky4"))

    helped =
      CoagentEvent.help(c, %{
        data: %{
          attacker: attacker,
          mate_room: "sky:sky4",
          mate_name: "寇仲",
          help_msg: "{npc}大怒道：阁下欺人太甚，别怪我无情！\n"
        }
      })

    assert vision(helped) =~ "大怒道：阁下欺人太甚，别怪我无情！"
    assert_receive %Kalevala.Event{topic: "combat/start"}
  end

  test "何氏壁 xi 门序、7 拍吸能与成功奖励", %{world: world} do
    assert {:ok, {SkyXi, :run}} = ItemActionHandlers.lookup("do_xi_heshibi")
    assert {:ok, {SkyXi, :run}} = ItemActionHandlers.lookup("do_xi_sheli")

    item = loaded(world, "heshibi")
    instance = %Kalevala.World.Item.Instance{id: "inst:heshibi", item_id: "sky:heshibi"}

    c =
      conn(player(inventory: [instance]), sky_xi_tick: 0, sky_xi_roll: {35_000, 6_000, 350, 320})

    params = %{trailing: "heshi", item: item, instance: instance, handler: "do_xi_heshibi"}

    assert text(SkyXi.run(c, %{params | trailing: "wrong"})) == "你要干什么？\n"

    busy = conn(player(combat: %Combat{busy: 10}, inventory: [instance]))
    assert text(SkyXi.run(busy, params)) == "你现在正忙着呢。\n"

    already = conn(player(env: %{"power/何氏壁" => 1}, inventory: [instance]))
    assert text(SkyXi.run(already, params)) == "你已经吸取过一次了，恐怕不能再次经受能量的冲击。\n"

    started = SkyXi.run(c, params)
    assert vision(started) =~ "将双手紧紧贴住何氏壁一侧"
    assert Combat.busy?(current(started).meta.combat)
    issued_at = Map.get(current(started).meta.temp, "sky_xi/issued_at")

    data = %{kind: "heshibi", step: 1, issued_at: issued_at, instance_id: instance.id, tick_ms: 0}

    chain =
      Enum.reduce(1..7, started, fn step_no, acc ->
        SkyXiStepEvent.step(
          conn(current(acc), %{sky_xi_tick: 0, sky_xi_roll: {35_000, 6_000, 350, 320}}),
          %{
            data: %{data | step: step_no}
          }
        )
      end)

    assert vision(chain) =~ "光华稍退"
    assert vision(chain) =~ "变成了一堆粉末"
    assert text(chain) =~ "你获得了三万五千点经验"
    assert current(chain).meta.env["power/何氏壁"] == 1
    assert current(chain).meta.stats.combat_exp == 3_035_000
    assert current(chain).meta.vitals.max_neili == 6350
    assert current(chain).meta.vitals.max_jingli == 1820
    assert current(chain).inventory == []
    assert not Map.has_key?(current(chain).meta.temp, "sky_xi/issued_at")
  end

  test "何氏壁失败分支与魔尊舍利前置 power/何氏壁", %{world: world} do
    item = loaded(world, "sheli")
    instance = %Kalevala.World.Item.Instance{id: "inst:sheli", item_id: "sky:sheli"}
    params = %{trailing: "sheli", item: item, instance: instance, handler: "do_xi_sheli"}

    c = conn(player(inventory: [instance]), sky_xi_tick: 0)
    started = SkyXi.run(c, params)
    issued_at = Map.get(current(started).meta.temp, "sky_xi/issued_at")
    data = %{kind: "sheli", step: 7, issued_at: issued_at, instance_id: instance.id, tick_ms: 0}

    failed = SkyXiStepEvent.step(conn(current(started)), %{data: data})
    assert vision(failed) =~ "一声惨叫"
    assert vision(failed) =~ "变成了一堆粉末"
    # Damage.die 消费并清空 die_reason，死亡结算后进入死亡房间
    assert current(failed).meta.damage.ghost == true
    assert current(failed).meta.vitals.qi == 1
    assert current(failed).room_id != "sky:sky1"
  end

  test "天乙神酒 drink 两分支与天霞神丹 eat", %{world: world} do
    assert :fallback = ItemDrinks.drink(conn(player()), %{}, %{id: "sky:other"}, player())

    wine = loaded(world, "shenjiu")
    wine_inst = %Kalevala.World.Item.Instance{id: "inst:wine", item_id: "sky:shenjiu"}
    assert "jiu" in wine.meta.aliases

    ordinary =
      conn(player(inventory: [wine_inst]), sky_shenjiu_roll: 10)
      |> ItemDrinks.drink(wine_inst, wine, player(inventory: [wine_inst]))

    assert {:done, ordinary_conn} = ordinary
    assert vision(ordinary_conn) =~ "不过是普通的女儿红"
    assert current(ordinary_conn).inventory == []

    lucky =
      conn(player(inventory: [wine_inst]), sky_shenjiu_roll: 1)
      |> ItemDrinks.drink(wine_inst, wine, player(inventory: [wine_inst]))

    assert {:done, lucky_conn} = lucky
    assert vision(lucky_conn) =~ "精神顿时为之一振"
    assert current(lucky_conn).meta.vitals.neili == 6000
    assert get_session(lucky_conn, "conditions")["drunk"]["duration"] > 0

    pill = loaded(world, "tianxiadan")
    pill_inst = %Kalevala.World.Item.Instance{id: "inst:pill", item_id: "sky:tianxiadan"}
    assert pill.meta.only_do_effect == true

    busy = conn(player(combat: %Combat{busy: 5}, inventory: [pill_inst]))
    assert {:done, busy_conn} = ItemEats.eat(busy, pill_inst, pill, current(busy))
    assert text(busy_conn) == "急什么，小心别噎着了。\n"

    {:done, ate} =
      ItemEats.eat(
        conn(player(inventory: [pill_inst])),
        pill_inst,
        pill,
        player(inventory: [pill_inst])
      )

    assert vision(ate) =~ "吃下一粒天霞神丹"
    assert current(ate).meta.vitals.qi == 5000
    assert current(ate).meta.combat.busy == 6
    assert Map.get(current(ate).meta.temp, "last_eat/dan(full)") != nil
    assert current(ate).inventory == []
  end

  test "SKY 书籍技能名与物品别名完整落地", %{world: world} do
    expected = %{
      "jue" => "changsheng-jue",
      "miji1" => "tiexian-quan",
      "miji2" => "siji-jianfa",
      "miji3" => "feilong-shou",
      "yishu" => "badao-daofa"
    }

    for {key, skill} <- expected do
      assert loaded(world, key).meta.book.skill == skill
    end
  end
end
