defmodule Kantele.World.ItemStudyTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.{PlayerMeta, Stats, StudyCommand, Vitals}
  alias Kalevala.World.Item.Instance

  defp player(opts) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 200),
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: Keyword.get(opts, :int, 20),
      combat_exp: Keyword.get(opts, :combat_exp, 500_000),
      potential: 100,
      learned_points: 0,
      skills: Keyword.get(opts, :skills, %{"literate" => 50}),
      mapped: %{},
      performs: MapSet.new(),
      score: 0,
      weiwang: 0,
      gongxian: 0,
      shen: 0
    }

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Kantele.Character.Combat.new()),
        temp: %{},
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  # 实例自带定义（不走 Items 缓存），id 即自定义 do_study 的派发键
  defp book(definition_id, name, aliases) do
    item = %Kalevala.World.Item{id: definition_id, name: name, meta: %{aliases: aliases}}

    %Instance{
      id: "inst-#{definition_id}",
      item_id: definition_id,
      created_at: DateTime.utc_now(),
      item: item,
      meta: %{}
    }
  end

  defp lyj_book, do: book("kunlun:items.lyj_book", "两仪剑心得", ["shu", "book"])

  defp iron_hand, do: book("lingxiao:items.book_iron", "铁手掌", ["iron hand", "hand", "shu"])

  defp current(conn), do: conn.private.update_character || conn.character

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "两仪剑心得（d/kunlun/obj/lyj-book.c）" do
    test "两仪剑法 100<lvl<=180：扣 40 精、技能 +1" do
      p = player(skills: %{"literate" => 50, "liangyi-jian" => 120}, inventory: [lyj_book()])
      conn = StudyCommand.run(build_conn(p), %{"parse" => "shu"})

      c = current(conn)
      assert c.meta.vitals.jing == 160
      assert Stats.skill(c.meta.stats, "liangyi-jian") == 121
    end

    test "两仪剑法 100 以下：无变化（LPC 静默 return 1）" do
      p = player(skills: %{"literate" => 50, "liangyi-jian" => 90}, inventory: [lyj_book()])
      conn = StudyCommand.run(build_conn(p), %{"parse" => "shu"})

      c = current(conn)
      assert c.meta.vitals.jing == 200
      assert Stats.skill(c.meta.stats, "liangyi-jian") == 90
    end

    test "精神不足 30：提示歇会" do
      p =
        player(
          jing: 20,
          skills: %{"literate" => 50, "liangyi-jian" => 120},
          inventory: [lyj_book()]
        )

      conn = StudyCommand.run(build_conn(p), %{"parse" => "shu"})
      assert output_text(conn) =~ "太累了"
      assert current(conn).meta.vitals.jing == 20
    end

    test "参数不是 shu/book/xinde：提示要学什么" do
      p = player(skills: %{"literate" => 50, "liangyi-jian" => 120}, inventory: [lyj_book()])
      conn = build_conn(p)

      assert {:done, out} = Kantele.World.ItemStudy.study(conn, lyj_book(), "xxx", p)
      assert output_text(out) =~ "你要学什么"
      assert current(out).meta.vitals.jing == 200
    end
  end

  describe "铁手掌（d/lingxiao/obj/book-iron.c）" do
    test "战斗中且 30<=parry<=100：扣 20 精、招架 +1（战斗中也能读）" do
      combat = %{Kantele.Character.Combat.new() | enemies: [%{id: "npc-1", pid: self()}]}

      p =
        player(
          skills: %{"literate" => 50, "parry" => 50},
          inventory: [iron_hand()],
          combat: combat
        )

      conn = StudyCommand.run(build_conn(p), %{"parse" => "iron hand"})

      c = current(conn)
      assert c.meta.vitals.jing == 180
      assert Stats.skill(c.meta.stats, "parry") == 51
      refute output_text(conn) =~ "无法在战斗中"
    end

    test "不在战斗中：不生效（LPC return 0）" do
      p = player(skills: %{"literate" => 50, "parry" => 50}, inventory: [iron_hand()])
      conn = StudyCommand.run(build_conn(p), %{"parse" => "iron hand"})

      assert current(conn).meta.vitals.jing == 200
      assert Stats.skill(current(conn).meta.stats, "parry") == 50
    end

    test "招架超出 100：不生效" do
      combat = %{Kantele.Character.Combat.new() | enemies: [%{id: "npc-1", pid: self()}]}

      p =
        player(
          skills: %{"literate" => 50, "parry" => 150},
          inventory: [iron_hand()],
          combat: combat
        )

      conn = StudyCommand.run(build_conn(p), %{"parse" => "hand"})

      assert Stats.skill(current(conn).meta.stats, "parry") == 150
    end
  end

  describe "忘情天书（clone/fam/max/tianshu1.c，read 动词，T7）" do
    defp tianshu do
      item = %Kalevala.World.Item{
        id: "clone_lib:tianshu1",
        name: "「忘情天书」",
        meta: %{
          aliases: ["wangqing tianshu", "wangqing", "tianshu"],
          actions: [%{verb: "read", handler: "do_read"}]
        }
      }

      %Instance{
        id: "inst-tianshu1",
        item_id: "clone_lib:tianshu1",
        created_at: DateTime.utc_now(),
        item: item,
        meta: %{}
      }
    end

    defp read(conn, arg) do
      inst = tianshu()
      Kantele.World.ItemStudy.read(conn, inst, inst.item, arg)
    end

    test "读成功：死亡保护 +1、busy 10、书被销毁" do
      p = player(inventory: [tianshu()])
      assert {:done, conn} = read(build_conn(p), "tianshu")

      c = current(conn)
      assert Kantele.Character.DeathPenalty.protection_count(c) == 1
      assert c.meta.combat.busy == 10
      assert c.inventory == []
      assert output_text(conn) =~ "往日的一切烦恼渐渐消逝殆尽"
    end

    test "参数不是本书 → :fallback（交回通用 read_text）" do
      p = player(inventory: [tianshu()])
      assert read(build_conn(p), "石头") == :fallback
    end

    test "空参数 → :fallback（LPC `arg && id(arg)` 不成立时穿底）" do
      p = player(inventory: [tianshu()])
      assert read(build_conn(p), "") == :fallback
    end

    test "忙碌 → 拒绝" do
      p =
        player(
          inventory: [tianshu()],
          combat: Kantele.Character.Combat.start_busy(Kantele.Character.Combat.new(), 3)
        )

      assert {:done, conn} = read(build_conn(p), "tianshu")

      assert output_text(conn) =~ "你现在正忙着呢"
      assert Kantele.Character.DeathPenalty.protection_count(current(conn)) == 0
      assert length(current(conn).inventory) == 1
    end

    test "已有死亡保护 → 强光刺眼，书保留" do
      p = player(inventory: [tianshu()], env: %{"skybook/guard/death" => 1})
      assert {:done, conn} = read(build_conn(p), "tianshu")

      assert output_text(conn) =~ "一道强光射来"
      assert Kantele.Character.DeathPenalty.protection_count(current(conn)) == 1
      assert length(current(conn).inventory) == 1
    end

    test "实战经验超 5 千万 → 同样读不了" do
      p =
        player(
          inventory: [tianshu()],
          combat_exp: 50_000_001
        )

      assert {:done, conn} = read(build_conn(p), "tianshu")
      assert output_text(conn) =~ "一道强光射来"
      assert Kantele.Character.DeathPenalty.protection_count(current(conn)) == 0
    end
  end
end
