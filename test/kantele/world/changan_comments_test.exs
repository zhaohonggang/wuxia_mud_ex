defmodule Kantele.World.ChanganCommentsTest do
  @moduledoc """
  #66 长安 `changan.comments.txt` 迁移回归测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{InquiryHandlers, ItemEats, Items, RoomActionHandlers}
  alias Kantele.World.InquiryHandlers.ChanganXiangxiangLetter
  alias Kantele.World.RoomActions.Changan.{Duchang2, Huozhan, Rescue, Vetoes}

  @room_callbacks Kalevala.World.Room.Callbacks.Kantele.World.Room

  setup do
    for {id, name, aliases} <- [
          {"clone_lib:silver", "白银", ["silver", "ingot"]},
          {"changan:letter", "家书", ["xin", "letter"]},
          {"changan:yupei", "龙凤玉佩", ["yu pei"]},
          {"changan:book", "百变神通", ["book", "shu"]},
          {"changan:jinchuang", "金创药", ["jinchuang yao", "jinchuang", "yao"]},
          {"changan:yangjing", "养精丹", ["yangjing dan", "dan"]},
          {"changan:blade", "钢刀", ["blade"]}
        ] do
      meta =
        if id == "clone_lib:silver" do
          %{"aliases" => aliases, "is_money" => true, "amount" => 100, aliases: aliases}
        else
          %{"aliases" => aliases, aliases: aliases}
        end

      Items.put(id, %Kalevala.World.Item{
        id: id,
        name: name,
        meta: Map.put(meta, "aliases", aliases),
        callback_module: Kantele.World.Item
      })
    end

    :ok
  end

  # ---- 注册表与 UCL --------------------------------------------------------

  describe "注册表与 UCL" do
    test "长安新增房间动作与问询均已注册" do
      assert {:ok, {Huozhan.Work, :run}} = RoomActionHandlers.lookup("changan:huozhan", "do_work")
      assert {:ok, {Duchang2.Bet, :run}} = RoomActionHandlers.lookup("changan:duchang2", "do_bet")
      assert ChanganXiangxiangLetter == InquiryHandlers.lookup("changan_xiangxiang_letter")
    end

    test "UCL 已清理残留问询/拦阻并补齐道具元数据" do
      text = File.read!("data/world/changan.ucl")
      refute String.contains?(text, "(: execute_ask() :)")
      refute Regex.match?(~r/^direction = ~/m, text)
      assert String.contains?(text, "items \"jitui_bone\"")
      assert String.contains?(text, "finish_eat_to = \"changan:jitui_bone\"")
      assert String.contains?(text, "kind = \"changan_xiaoer\"")
      assert String.contains?(text, "kind = \"changan_xueshi\"")
      assert String.contains?(text, "kind = \"changan_yuanwai\"")
      assert String.contains?(text, "only_do_effect = 1")
    end
  end

  # ---- valid_leave --------------------------------------------------------

  describe "Changan.Vetoes" do
    test "kezhan 未付房钱不得上楼，付钱后放行" do
      assert {:deny, msg} = Vetoes.check(%{id: "changan:kezhan"}, %{}, mover(), "up")
      assert msg =~ "不是本店的客人"

      assert :allow =
               Vetoes.check(%{id: "changan:kezhan"}, %{}, mover(temp: %{"rent_paid" => 1}), "up")
    end

    test "qunyulou 打手在场时女性与携带兵刃者被拦" do
      context = %{characters: [npc("打手", ["da shou"])]}

      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "changan:qunyulou"},
                 context,
                 mover(env: %{"gender" => "女性"}),
                 "south"
               )

      assert msg =~ "这里不是女人该来的地方"

      weapon = inst("changan:blade", meta: %{weapon_prop: %{damage: 1}})

      assert {:deny, msg} =
               Vetoes.check(
                 %{id: "changan:qunyulou"},
                 context,
                 mover(inventory: [weapon]),
                 "south"
               )

      assert msg =~ "不准带武器进入"

      assert :allow = Vetoes.check(%{id: "changan:qunyulou"}, context, mover(), "south")

      assert :allow =
               Vetoes.check(
                 %{id: "changan:qunyulou"},
                 %{},
                 mover(env: %{"gender" => "女性"}),
                 "south"
               )
    end

    test "qunyuys8 打手在场拦下暗格并触发 kill_ob" do
      context = %{characters: [npc("打手", ["da shou"])]}

      assert {:deny, "糟糕！被发现了！\n", effects: effects} =
               Vetoes.check(%{id: "changan:qunyuys8"}, context, mover(), "enter")

      assert {:vision, "打手对{npc}喊道：那里是群玉楼的私人地方，外人不要进去！\n"} in effects
      assert {:npc_kill, "da shou"} in effects
      assert :allow = Vetoes.check(%{id: "changan:qunyuys8"}, %{}, mover(), "enter")
    end

    test "duchang 有押注临时树时离场清理，无押注时纯放行" do
      assert :allow = Vetoes.check(%{id: "changan:duchang"}, %{}, mover(), "south")

      assert {:allow, effects: effects} =
               Vetoes.check(
                 %{id: "changan:duchang"},
                 %{},
                 mover(temp: %{"gamble_bet/amount" => 10}),
                 "south"
               )

      assert {:delete_prefix, "gamble_bet"} in effects
      assert Enum.any?(effects, fn {kind, _} -> kind == :vision end)
    end

    test "room.ex 的 check_exit_vetoes 会调用长安 veto" do
      assert {:deny, _} =
               @room_callbacks.check_exit_vetoes(
                 %Kantele.World.Room{id: "changan:kezhan"},
                 %{},
                 mover(),
                 "up"
               )
    end
  end

  # ---- 房间动作 ------------------------------------------------------------

  describe "Changan.Duchang2.Bet / Huozhan.Work" do
    test "duchang2 停业提示与庄家在场校验" do
      context = %{room: %{characters: [npc("庄家", ["zhuang jia"])]}}

      out =
        Duchang2.Bet.run(conn(room: "changan:duchang2", private: context), %{
          room_id: "changan:duchang2"
        })

      assert text(out) =~ "系统测试，目前停止营业"

      out = Duchang2.Bet.run(conn(room: "changan:duchang2"), %{room_id: "changan:duchang2"})
      assert text(out) =~ "庄家都没有"

      dead = npc("庄家", ["zhuang jia"], meta: %{combat: %{dead: true}})

      out =
        Duchang2.Bet.run(
          conn(room: "changan:duchang2", private: %{room: %{characters: [dead]}}),
          %{room_id: "changan:duchang2"}
        )

      assert text(out) =~ "等庄家醒了"
    end

    test "huozhan 干活扣气血精力、发 10 铜钱并置 working_in_huozhan" do
      out = Huozhan.Work.run(conn(room: "changan:huozhan"), %{room_id: "changan:huozhan"})
      c = current_char(out)
      assert c.meta.coins == 10
      assert c.meta.vitals.qi == 280
      assert c.meta.vitals.jing == 80
      assert PlayerMeta.get_temp(c.meta, "working_in_huozhan") == 1
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "辛苦啦，这是你的工钱"))
    end

    test "huozhan 干活中再 work 提示歇一会儿，气血不足拒绝" do
      out =
        Huozhan.Work.run(
          conn(room: "changan:huozhan", temp: %{"working_in_huozhan" => 1}),
          %{room_id: "changan:huozhan"}
        )

      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "先歇一会儿"))

      low = %Vitals{qi: 20, max_qi: 300, jing: 100, max_jing: 100}

      out =
        Huozhan.Work.run(conn(room: "changan:huozhan", vitals: low), %{room_id: "changan:huozhan"})

      assert text(out) =~ "累坏了，干不动了"
    end
  end

  # ---- accept_object ------------------------------------------------------

  describe "长安 accept_object 特化" do
    test "店小二收 >=300 钱置 rent_paid，不足不收" do
      assert {:ok, reply} = accept(Kantele.World.ChanganXiaoerAccept, silver(300))
      assert reply.ok == true
      assert reply.temp_set == %{"rent_paid" => 1}

      assert :ok =
               Kantele.World.ChanganXiaoerAccept.handle(
                 nil,
                 %{},
                 silver(299),
                 %{reply_to: self()},
                 "张三"
               )

      refute_receive %Event{topic: "give_character_object/result"}
    end

    test "李博渊收 >=10000 钱按 value/50 累加 mark/李" do
      assert {:ok, reply} = accept(Kantele.World.ChanganXueshiAccept, silver(10_000))
      assert reply.ok == true
      assert reply.temp_add == %{"mark/李" => 200}

      assert :ok =
               Kantele.World.ChanganXueshiAccept.handle(
                 nil,
                 %{},
                 silver(5_000),
                 %{reply_to: self()},
                 "张三"
               )

      refute_receive %Event{topic: "give_character_object/result"}
    end

    test "萧员外在萧家大厅收家书发玉佩，异地拒收" do
      assert {:ok, reply} =
               accept(Kantele.World.ChanganYuanwaiAccept, inst("changan:letter"),
                 npc_room: "changan:xiaojiadt"
               )

      assert reply.ok == true
      assert reply.grant_items == ["changan:yupei"]

      assert {:ok, decline} =
               accept(Kantele.World.ChanganYuanwaiAccept, inst("changan:letter"),
                 npc_room: "changan:qunyums"
               )

      assert decline.ok == false
    end
  end

  # ---- 物品 do_effect -----------------------------------------------------

  describe "金创药 / 养精丹 do_effect" do
    test "金创药满气血拒服，受伤则回 50 气血并销毁" do
      conn = conn(inventory: [inst("changan:jinchuang")])

      {:done, out} =
        ItemEats.eat(conn, inst("changan:jinchuang"), item("changan:jinchuang"), conn.character)

      assert text(out) =~ "不需要用金创药"

      hurt =
        conn(
          inventory: [inst("changan:jinchuang")],
          vitals: %Vitals{qi: 100, max_qi: 300, jing: 100, max_jing: 100}
        )

      {:done, out} =
        ItemEats.eat(hurt, inst("changan:jinchuang"), item("changan:jinchuang"), hurt.character)

      assert current_char(out).meta.vitals.qi == 150
      assert current_char(out).inventory == []
    end

    test "养精丹回 max_jing/50 精力并销毁" do
      c =
        conn(
          inventory: [inst("changan:yangjing")],
          vitals: %Vitals{qi: 300, max_qi: 300, jing: 50, max_jing: 100}
        )

      {:done, out} =
        ItemEats.eat(c, inst("changan:yangjing"), item("changan:yangjing"), c.character)

      assert current_char(out).meta.vitals.jing == 52
      assert current_char(out).inventory == []
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "吃下一粒养精丹"))
    end
  end

  # ---- 湘湘救援链 ---------------------------------------------------------

  describe "湘湘取信与救援链" do
    test "经验不足 / 打手在场 / 黄衣在场分别拦截，条件满足发家书" do
      data = %{
        asker_id: "player:wudu_test",
        npc_room_id: "changan:qunyums",
        npc_name: "湘湘",
        npc_pid: self(),
        remaining: 1
      }

      low = conn(stats: %Stats{combat_exp: 10_000})
      out = ChanganXiangxiangLetter.run(low, %{"count" => "letter_count"}, data)
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "摇了摇头"))

      guard = %{characters: [npc("打手", ["da shou"])]}

      out =
        ChanganXiangxiangLetter.run(
          conn(private: %{room: guard}),
          %{"count" => "letter_count"},
          data
        )

      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "害怕"))

      huangyi = %{characters: [npc("黄衣", ["huang yi"])]}

      out =
        ChanganXiangxiangLetter.run(
          conn(private: %{room: huangyi}),
          %{"count" => "letter_count"},
          data
        )

      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "摇了摇头"))

      out =
        ChanganXiangxiangLetter.run(conn(), %{"count" => "letter_count"}, %{data | remaining: 0})

      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "摇了摇头"))

      out = ChanganXiangxiangLetter.run(conn(), %{"count" => "letter_count"}, data)
      assert Enum.any?(current_char(out).inventory, &(&1.item_id == "changan:letter"))
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "点了点头"))
      assert_receive %Event{topic: "npc/inquiry_consume", data: %{count_key: "letter_count"}}
    end

    test "带玉佩进 qunyums 认湘湘，再进萧家大厅得百变神通" do
      yupei = inst("changan:yupei")
      c1 = conn(room: "changan:qunyums", inventory: [yupei])
      out = Rescue.on_enter(c1, "changan:qunyums", fn _, _ -> false end)

      assert PlayerMeta.get_temp(current_char(out).meta, "changan/xiangxiang_leader") ==
               "player:wudu_test"

      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "快点儿带我去见我爹"))

      out = Rescue.on_enter(out, "changan:xiaojiadt", fn _, _ -> false end)
      assert PlayerMeta.get_temp(current_char(out).meta, "changan/xiangxiang_rescued") == 1
      refute Enum.any?(current_char(out).inventory, &(&1.item_id == "changan:yupei"))
      assert Enum.any?(current_char(out).inventory, &(&1.item_id == "changan:book"))
      assert vision_texts(out) |> Enum.any?(&String.contains?(&1, "救我儿湘湘"))
    end
  end

  # ---- 辅助 ---------------------------------------------------------------

  defp conn(opts \\ []) do
    vitals =
      Keyword.get(opts, :vitals, %Vitals{
        qi: 300,
        max_qi: 300,
        jing: 100,
        max_jing: 100,
        base_jing: 100,
        max_neili: 500
      })

    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: vitals,
      stats: Keyword.get(opts, :stats, %Stats{combat_exp: 50_000}),
      env: Keyword.get(opts, :env, %{"gender" => "男性"}),
      combat: %Combat{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:wudu_test",
        pid: nil,
        name: "张三",
        room_id: Keyword.get(opts, :room, "changan:kezhan"),
        meta: meta,
        inventory: Keyword.get(opts, :inventory, [])
      },
      private: struct(Private, Keyword.get(opts, :private, %{})),
      output: []
    }
  end

  defp mover(opts \\ []) do
    meta = %PlayerMeta{
      temp: Keyword.get(opts, :temp, %{}),
      vitals: %Vitals{qi: 300, max_qi: 300, jing: 100, max_jing: 100},
      env: Keyword.get(opts, :env, %{"gender" => "男性"}),
      combat: %Combat{}
    }

    %Kalevala.Character{
      id: "player:test",
      name: "张三",
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp inst(item_id, opts \\ []) do
    %Kalevala.World.Item.Instance{
      id: Keyword.get(opts, :id, "inst-#{item_id}"),
      item_id: item_id,
      meta: Keyword.get(opts, :meta, %{}),
      created_at: DateTime.utc_now()
    }
  end

  defp silver(amount) do
    inst("clone_lib:silver", id: "silver-#{amount}", meta: %{amount: amount})
  end

  defp item(item_id), do: Kantele.World.Item.fetch(item_id)

  defp npc(name, aliases, opts \\ []) do
    %{
      name: name,
      meta: %{
        aliases: aliases,
        combat: Keyword.get(opts, :meta, %{}) |> Map.get(:combat, %{})
      }
    }
  end

  defp accept(module, item_instance, opts \\ []) do
    parent = self()
    data = %{reply_to: parent}
    npc = %{room_id: Keyword.get(opts, :npc_room, "changan:xiaojiadt")}
    assert :ok = module.handle(nil, npc, item_instance, data, "张三")

    receive do
      %Event{topic: "give_character_object/result", data: payload} -> {:ok, payload}
    after
      100 -> :no_reply
    end
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> to_string(data)
      _ -> ""
    end)
    |> Enum.join("")
  end

  defp vision_texts(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.flat_map(fn
      {:publish, _chan, %Event{data: %Event.Message{text: text}}, _opts, _err} -> [text]
      {:publish, _chan, %{data: %{data: text}}, _opts, _err} -> [text]
      _ -> []
    end)
  end
end
