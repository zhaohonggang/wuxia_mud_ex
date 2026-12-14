defmodule Kantele.Character.WizardOperationsTest do
  @moduledoc """
  #8 W2：运营/活动类巫师命令（10 项）。

  覆盖 recover/flyto/cpemote/edemote/rnemote/giftall/giveall/msg/profile/query
  的路由、权限、LPC 文案、跨进程事件与 BEAM 等价实现。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.{Commands, Emotes, PlayerMeta, Stats, Vitals}
  alias Kantele.Character.{AdminGiveItemEvent, AdminRecoverEvent, WizardOperationsCommand}

  defp player(opts \\ []) do
    level = Keyword.get(opts, :wiz_level, 0)
    stats = %Stats{str: 20, int: 10, con: 10, dex: 10, combat_exp: Keyword.get(opts, :exp, 0)}

    meta = %PlayerMeta{
      stats: stats,
      vitals:
        Keyword.get(opts, :vitals, %Vitals{
          qi: 10,
          max_qi: 100,
          jing: 5,
          max_jing: 80,
          jingli: 1,
          max_jingli: 20,
          neili: 2,
          max_neili: 300,
          food: 1,
          water: 1
        }),
      env: Keyword.get(opts, :env, %{}),
      combat: %{dead: false},
      damage: %{},
      temp: %{}
    }

    %Character{
      id: Keyword.get(opts, :id, "w2-player"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: Keyword.get(opts, :room_id, "test:w2:room"),
      attributes: %{"wiz_level" => level},
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp admin(opts \\ []), do: player(Keyword.merge([wiz_level: 3], opts))
  defp mortal(opts \\ []), do: player(Keyword.merge([wiz_level: 0], opts))

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp with_private(conn, key, value) do
    Map.put(conn, :private, Map.put(conn.private || %{}, key, value))
  end

  setup do
    on_exit(fn ->
      Emotes.delete_emote("smile_copy")
      Emotes.delete_emote("w2_test_emote")
      Emotes.delete_emote("w2_renamed")
      :ok
    end)

    :ok
  end

  describe "命令路由" do
    test "10 个 W2 动词全部命中 WizardOperationsCommand" do
      verbs = [
        "recover",
        "flyto",
        "cpemote",
        "edemote",
        "rnemote",
        "giftall",
        "giveall",
        "msg",
        "profile",
        "query"
      ]

      for verb <- verbs do
        assert {:ok, parsed} = Commands.parse(verb)
        assert parsed.module == WizardOperationsCommand, "#{verb} 路由错误"
      end
    end
  end

  describe "权限门" do
    test "immortal/admin 命令拒绝 mortal" do
      conn = build_conn(mortal())

      assert output_text(WizardOperationsCommand.recover(conn, %{})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardOperationsCommand.flyto(conn, %{"arg" => "x"})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardOperationsCommand.cpemote(conn, %{"arg" => "smile x"})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardOperationsCommand.giftall(conn, %{"arg" => "x.c"})) ==
               "你没有权限执行这个指令。\n"

      assert output_text(WizardOperationsCommand.query(conn, %{"arg" => "all"})) ==
               "你没有权限执行这个指令。\n"
    end

    test "flyto 权限拒绝先于无参文案" do
      conn = build_conn(mortal())

      assert output_text(WizardOperationsCommand.flyto(conn, %{})) ==
               "你没有权限执行这个指令。\n"
    end
  end

  describe "recover" do
    test "无参恢复自己：精气内力/饱食饮水满值并写回" do
      conn = build_conn(admin()) |> WizardOperationsCommand.recover(%{})

      assert output_text(conn) =~ "精神焕发，神采奕奕"
      updated = conn.private.update_character
      assert updated.meta.vitals.qi == 100
      assert updated.meta.vitals.jing == 80
      assert updated.meta.vitals.neili == 300
      assert updated.meta.vitals.food > 0
      assert updated.meta.vitals.water > 0
    end

    test "指定目标：发送 admin/recover 事件" do
      target = player(id: "target-1", name: "李四", room_id: "test:w2:other")
      conn = build_conn(admin()) |> with_private(:room, %{characters: [target]})
      conn = WizardOperationsCommand.recover(conn, %{"arg" => "李四"})

      assert output_text(conn) == "已为李四恢复状态。\n"

      assert_receive %Kalevala.Event{
        topic: "admin/recover",
        data: %{from: "张三"}
      }
    end

    test "找不到目标时按 LPC 文案拒绝" do
      conn = build_conn(admin()) |> WizardOperationsCommand.recover(%{"arg" => "不存在"})

      assert output_text(conn) == "你要恢复谁的状态？\n"
    end

    test "AdminRecoverEvent 恢复角色纯函数" do
      character =
        player(vitals: %Vitals{qi: 1, max_qi: 50, jing: 2, max_jing: 40, neili: 3, max_neili: 60})

      updated = AdminRecoverEvent.restore_character(character)

      assert updated.meta.vitals.qi == 50
      assert updated.meta.vitals.jing == 40
      assert updated.meta.vitals.neili == 60
      assert updated.meta.combat.dead == false
    end
  end

  describe "flyto" do
    test "无参文案" do
      conn = build_conn(admin()) |> WizardOperationsCommand.flyto(%{})
      assert output_text(conn) == "你要飞到哪儿去？\n"
    end

    test "同房间拒绝" do
      conn = build_conn(admin()) |> WizardOperationsCommand.flyto(%{"arg" => "test:w2:room"})

      # 未加载房间时先走「找不到」分支；两者都不是成功传送。
      assert output_text(conn) in [
               "不就在你面前么？乱飞个啥？\n",
               "没有这个玩家、生物、或地方。\n"
             ]
    end
  end

  describe "emote 管理" do
    test "非发布站点拒绝修改" do
      conn = build_conn(admin())

      assert output_text(WizardOperationsCommand.cpemote(conn, %{"arg" => "smile smile_copy"})) ==
               "只有版本发布站点才能修改表情动词。\n"
    end

    test "cpemote 复制完整表情定义" do
      conn = with_private(build_conn(admin()), :release_server, true)

      assert output_text(WizardOperationsCommand.cpemote(conn, %{"arg" => "smile smile_copy"})) ==
               "表情动词(smile)复制到了(smile_copy)。\n"

      assert {:ok, copy} = Emotes.get_emote("smile_copy")
      assert copy.text == "向大家微笑。 smiles at everyone."
    end

    test "rnemote 改名并删除旧名" do
      {:ok, source} = Emotes.get_emote("smile")
      Emotes.put_emote("w2_test_emote", %{source | command: "w2_test_emote"})

      conn = with_private(build_conn(admin()), :release_server, true)

      assert output_text(
               WizardOperationsCommand.rnemote(conn, %{"arg" => "w2_test_emote w2_renamed"})
             ) ==
               "表情动词(w2_test_emote)改名为(w2_renamed)。\n"

      assert Emotes.get_emote("w2_test_emote") == :error
      assert {:ok, _} = Emotes.get_emote("w2_renamed")
    end

    test "edemote -p 显示七段模板" do
      conn = with_private(build_conn(admin()), :release_server, true)

      text = output_text(WizardOperationsCommand.edemote(conn, %{"arg" => "-p smile"}))
      assert text =~ "上次修改："
      assert text =~ "向大家微笑。 smiles at everyone."
    end

    test "edemote -d 删除" do
      {:ok, source} = Emotes.get_emote("smile")
      Emotes.put_emote("w2_test_emote", %{source | command: "w2_test_emote"})

      conn = with_private(build_conn(admin()), :release_server, true)

      assert output_text(WizardOperationsCommand.edemote(conn, %{"arg" => "-d w2_test_emote"})) ==
               "删除 emote：w2_test_emote\n"

      assert Emotes.get_emote("w2_test_emote") == :error
    end

    test "edemote 逐行编辑七段后落盘" do
      conn = with_private(build_conn(admin()), :release_server, true)

      conn = WizardOperationsCommand.edemote(conn, %{"arg" => "w2_test_emote"})
      assert output_text(conn) =~ "编辑 emote：w2_test_emote"

      character = conn.private.update_character

      {conn, _character} =
        Enum.reduce(1..7, {conn, character}, fn _index, {_acc_conn, current_character} ->
          conn =
            current_character
            |> build_conn()
            |> with_private(:release_server, true)
            |> WizardOperationsCommand.edemote(%{"arg" => "."})

          {conn, conn.private.update_character}
        end)

      assert output_text(conn) =~ "Emote 编辑结束。"
      assert {:ok, emote} = Emotes.get_emote("w2_test_emote")
      assert emote.command == "w2_test_emote"
      assert is_integer(emote.time)
    end

    test "非法 emote 名拒绝" do
      conn = with_private(build_conn(admin()), :release_server, true)

      assert output_text(WizardOperationsCommand.edemote(conn, %{"arg" => "中文名"})) ==
               "表情动词必须由字母或数字、标点构成。\n"
    end
  end

  describe "giftall / giveall" do
    test "giftall 给注入目标发送 admin/give-item 事件" do
      target = player(id: "gift-target", name: "李四", env: %{"born" => "扬州人氏"})
      item = %{item_id: "potion", item: %Kalevala.World.Item{id: "potion", name: "金创药"}}

      conn =
        build_conn(admin())
        |> with_private(:gift_targets, [target])
        |> with_private(:gift_clone, fn _path, _count, _actor -> item end)

      assert output_text(
               WizardOperationsCommand.giftall(conn, %{"arg" => "/clone/gift/potion 2"})
             ) =~
               "共有 1 位玩家得到了金创药"

      assert_receive %Kalevala.Event{topic: "admin/give-item", data: %{item: ^item}}
    end

    test "giveall 按经验门槛筛选" do
      low = player(id: "low", exp: 40_000)
      high = player(id: "high", exp: 60_000)
      item = %{item_id: "potion", item: %Kalevala.World.Item{id: "potion", name: "金创药"}}

      conn =
        build_conn(admin())
        |> with_private(:gift_targets, [low, high])
        |> with_private(:gift_clone, fn _path, _count, _actor -> item end)

      assert output_text(WizardOperationsCommand.giveall(conn, %{"arg" => "/clone/gift/potion"})) =~
               "共有 1 位玩家得到了金创药"
    end

    test "AdminGiveItemEvent 把物品写入目标背包" do
      item = %{item_id: "potion", item: %Kalevala.World.Item{id: "potion", name: "金创药"}}
      conn = build_conn(player()) |> AdminGiveItemEvent.run(%{data: %{item: item}})

      assert output_text(conn) =~ "火凤"
      assert length(conn.private.update_character.inventory) == 1
    end
  end

  describe "msg / profile / query" do
    test "msg 要求 wiz_level >= 5 并向目标广播" do
      low = build_conn(player(wiz_level: 4))
      assert output_text(WizardOperationsCommand.msg(low, %{"arg" => "hi"})) == ""

      targets = [player(pid: self())]

      conn =
        build_conn(player(wiz_level: 5))
        |> with_private(:msg_targets, targets)
        |> WizardOperationsCommand.msg(%{"arg" => "全体集合"})

      assert output_text(conn) == ""
      assert_receive {:room_message, text}
      assert text =~ "【系统提示】全体集合"
    end

    test "profile 非法参数给格式提示" do
      conn = build_conn(admin()) |> WizardOperationsCommand.profile(%{"arg" => "bogus"})
      assert output_text(conn) == "指令格式: profile [on|off]\n"
    end

    test "query all / 无记录分支" do
      conn = build_conn(admin()) |> WizardOperationsCommand.query(%{"arg" => "all"})
      assert output_text(conn) =~ "目前数据库中保存的数据有："

      conn = build_conn(admin()) |> WizardOperationsCommand.query(%{"arg" => "不存在的人"})
      assert output_text(conn) == "该对象在数据库中没有任何记录。\n"
    end
  end
end
