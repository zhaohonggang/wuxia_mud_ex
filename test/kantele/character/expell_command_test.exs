defmodule Kantele.Character.ExpellCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kalevala.World.Room.Context
  alias Kantele.Character.Combat
  alias Kantele.Character.ExpellCommand
  alias Kantele.Character.ExpellEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room.ExpellRequestEvent

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      mapped: Keyword.get(opts, :mapped, %{}),
      prepared: Keyword.get(opts, :prepared, %{}),
      combat_exp: 0,
      score: 0,
      weiwang: 0,
      gongxian: 0
    }

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:expell-master"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Combat.new(),
        family: Keyword.get(opts, :family, nil),
        title: Keyword.get(opts, :title, "武当派弟子"),
        temp: Keyword.get(opts, :temp, %{}),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp npc(name) do
    %Kalevala.Character{
      id: "wudang:yu",
      name: name,
      pid: spawn(fn -> :ok end),
      room_id: "test:room",
      inventory: [],
      meta: %NonPlayerMeta{}
    }
  end

  defp context(characters), do: %Context{characters: characters}

  defp call_room(requester, characters, data) do
    ExpellRequestEvent.call(
      context(characters),
      %Event{from_pid: requester.pid, topic: "family/expell", data: data}
    )
  end

  defp texts(ctx) do
    Enum.map(ctx.output, fn {_pid, text} -> IO.iodata_to_binary(text.data) end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp master_family do
    %{name: "武当派", master_id: "wudang:zhang", master_name: "张三丰"}
  end

  defp student_family(opts \\ []) do
    %{
      name: Keyword.get(opts, :name, "武当派"),
      master_id: Keyword.get(opts, :master_id, "wudang:zhang"),
      master_name: Keyword.get(opts, :master_name, "张三丰")
    }
  end

  describe "命令与路由" do
    test "expell/kaichu 均解析到 ExpellCommand 并携带目标名" do
      for command <- ["expell 李四", "kaichu 李四"] do
        assert {:ok, parsed} = Kantele.Character.Commands.parse(command)
        assert parsed.module == ExpellCommand
      end

      conn = ExpellCommand.run(build_conn(player()), %{"name" => "李四"})
      assert [%Event{topic: "family/expell", data: %{name: "李四"}}] = conn.events
      assert conn.assigns.prompt == false
    end
  end

  describe "房间侧四道门（LPC expell.c）" do
    test "空参数与房间内找不到目标都回「你要将谁逐出师门？」" do
      master = player()

      for data <- [%{name: ""}, %{name: "不存在的人"}] do
        result = call_room(master, [master], data)
        assert Enum.any?(texts(result), &String.contains?(&1, "你要将谁逐出师门？"))
        assert result.events == []
      end
    end

    test "NPC 过「是生物」门但过不了 userp 门" do
      master = player(family: master_family())
      npc = npc("俞莲舟")

      result = call_room(master, [master, npc], %{name: "俞莲舟"})

      assert Enum.any?(texts(result), &String.contains?(&1, "你只能开除玩家所扮演的人物。"))
      assert result.events == []
    end

    test "不是自己的弟子则拒绝" do
      master = player(family: master_family())

      other =
        player(
          id: "player:other",
          name: "李四",
          pid: spawn(fn -> :ok end),
          family: %{name: "少林派", master_id: "shaolin:x", master_name: "玄慈"}
        )

      result = call_room(master, [master, other], %{name: "李四"})

      assert Enum.any?(texts(result), &String.contains?(&1, "这个人不是你的弟子。"))
      assert result.events == []
    end

    test "弟子已 pending/detach 时用痛心文案，且只投递一次惩罚事件" do
      master = player(family: master_family())

      student =
        player(
          id: "player:student",
          name: "李四",
          pid: spawn(fn -> :ok end),
          family: student_family(),
          temp: %{"pending/detach" => 1}
        )

      result = call_room(master, [master, student], %{name: "李四"})
      rendered = texts(result)

      assert Enum.any?(rendered, &String.contains?(&1, "你痛心的对李四说：唉！你若能呆在我武当派"))
      assert Enum.any?(rendered, &String.contains?(&1, "张三痛心的对你说：唉！你若能呆在我武当派"))
      refute Enum.any?(rendered, &String.contains?(&1, "从今天起"))
      refute Enum.any?(rendered, &String.contains?(&1, "你被师父开革出师门了！"))

      student_pid = student.pid

      assert [{^student_pid, %Event{topic: "family/expell-apply"} = event}] = result.events
      assert event.data.family_name == "武当派"
      assert event.data.master_name == "张三"
      assert event.data.pending_detach == true
    end

    test "普通逐出用师父门派名文案，旁观者看到双方姓名" do
      master = player(family: %{name: "武当派", master_id: "wudang:zhang", master_name: "张三丰"})

      student =
        player(
          id: "player:student",
          name: "李四",
          pid: spawn(fn -> :ok end),
          family: student_family()
        )

      observer =
        player(
          id: "player:observer",
          name: "王五",
          pid: spawn(fn -> :ok end),
          family: nil
        )

      result = call_room(master, [master, student, observer], %{name: "李四"})
      rendered = texts(result)

      assert Enum.any?(rendered, &String.contains?(&1, "你对着李四说道：从今天起，你再也不是我武当派的弟子了"))
      assert Enum.any?(rendered, &String.contains?(&1, "张三对着你说道：从今天起，你再也不是我武当派的弟子了"))
      assert Enum.any?(rendered, &String.contains?(&1, "张三对着李四说道：从今天起，你再也不是我武当派的弟子了"))

      student_pid = student.pid

      assert [{^student_pid, %Event{topic: "family/expell-apply"} = expell_event}] = result.events
      assert expell_event.data.family_name == "武当派"
      assert expell_event.data.pending_detach == false
    end
  end

  describe "玩家侧惩罚（LPC skill_expell_penalty + detach 记录）" do
    test "按 LPC 顺序降技能、清映射、记 detach、删门派、改称号并昏迷" do
      character =
        player(
          id: "player:student",
          name: "李四",
          family: student_family(),
          title: "武当派弟子",
          skills: %{
            "literate" => 200,
            "sword" => 150,
            "force" => 60,
            "ghost-skill" => 80
          },
          mapped: %{"sword" => "liuxin-jian"},
          prepared: %{"sword" => "liuxin-jian"},
          env: %{detach: %{"少林派" => 1, times: 2}}
        )

      conn =
        ExpellEvent.expell_apply(
          build_conn(character),
          %Event{topic: "family/expell-apply", data: %{family_name: "武当派", pending_detach: false}}
        )

      updated = conn.private.update_character || conn.character

      assert updated.meta.stats.skills == %{"literate" => 200, "sword" => 100}
      assert updated.meta.stats.mapped == %{}
      assert updated.meta.stats.prepared == %{}

      assert Map.get(updated.meta.env, :detach) == %{
               "少林派" => 1,
               "武当派" => 1,
               times: 3
             }

      assert updated.meta.family == nil
      assert updated.meta.title == "普通百姓"
      assert updated.meta.vitals.qi == 0
      assert updated.meta.vitals.jing == 0
      assert output_text(conn) =~ "你被师父开革出师门了！"
    end
  end
end
