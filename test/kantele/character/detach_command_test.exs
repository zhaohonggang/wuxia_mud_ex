defmodule Kantele.Character.DetachCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.DetachCommand
  alias Kantele.Character.DetachEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.NpcFamilyEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @moduledoc """
  §65 detach 测试：命令层守卫/二次确认/cancel/目标解析（夹具房间私键）
  + 玩家侧回执落地（拒绝文案经房间广播、嫡传精确惩罚与副作用、
  转世豁免、幂等门）+ NPC 回执形态。
  """

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "wudang:yu"),
      name: Keyword.get(opts, :name, "俞莲舟"),
      pid: Keyword.get(opts, :pid, spawn(fn -> :ok end)),
      room_id: "test:room",
      meta: %NonPlayerMeta{
        teach: %{family: "武当派", teach_skills: %{}, no_teach: []}
      }
    }
  end

  # 夹具房间快照形态：%{private: %{characters: [...]}}（命令层
  # :detach_no_room 私键路径读取；快照带 meta.vitals 供 living 快判定）
  defp fixture_room(characters) do
    chars =
      Enum.map(characters, fn c ->
        %{
          id: c.id,
          name: c.name,
          pid: c.pid,
          meta: %{
            vitals:
              Map.get(
                c,
                :vitals,
                %Vitals{
                  jing: 2000,
                  qi: 5000,
                  max_qi: 5000
                }
              )
          }
        }
      end)

    %{private: %{characters: chars}}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # 房间广播原文（channel_changes 三形态，与 closed 测试同口径）
  defp room_broadcasts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rooms:test:room", %Event{data: %{text: text}}, _opts, _fun} -> [text]
      {:publish, "rooms:test:room", text, _opts, _fun} when is_binary(text) -> [text]
      _ -> []
    end)
  end

  defp updated_character(conn), do: conn.private.update_character || conn.character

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
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      mapped: Keyword.get(opts, :mapped, %{}),
      prepared: Keyword.get(opts, :prepared, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0),
      gongxian: Keyword.get(opts, :gongxian, 0)
    }

    combat =
      case Keyword.get(opts, :busy) do
        n when is_integer(n) -> %{Kantele.Character.Combat.new() | busy: n}
        _ -> Kantele.Character.Combat.new()
      end

    temp = Keyword.get(opts, :temp, %{})

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        temp: temp,
        family: Keyword.get(opts, :family, nil),
        title: Keyword.get(opts, :title, ""),
        quests: Keyword.get(opts, :quests, nil),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp with_fixture(conn, characters) do
    conn = %{conn | private: Map.merge(conn.private, %{detach_no_room: true})}
    %{conn | private: Map.put(conn.private, :detach_room, fixture_room(characters))}
  end

  describe "detach 命令层守卫（LPC :11-15）" do
    test "忙碌时拒绝（不设确认位）" do
      conn = DetachCommand.run(build_conn(player(busy: 3)), %{"name" => "俞莲舟"})
      assert output_text(conn) =~ "你现在正忙着呢。"
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/want") == nil
    end

    test "忙碌时裸跑也先拒绝（busy 优先于格式检查）" do
      conn = DetachCommand.run_bare(build_conn(player(busy: 1)), %{})
      assert output_text(conn) =~ "你现在正忙着呢。"
    end

    test "无参格式文案" do
      conn = DetachCommand.run(build_conn(player()), %{"name" => ""})
      assert output_text(conn) =~ "指令格式：detach|tuoli [cancel]|<对象>"

      conn2 = DetachCommand.run_bare(build_conn(player()), %{})
      assert output_text(conn2) =~ "指令格式：detach|tuoli [cancel]|<对象>"
    end
  end

  describe "二次确认（LPC :29-36）" do
    test "首次输入：HIR 警告 + HIC 再输入提示，置 pending/want，不发事件" do
      conn = DetachCommand.run(build_conn(player()), %{"name" => "俞莲舟"})
      text = output_text(conn)
      assert text =~ "请注意，一但你脱离师门，将会被废除掉所有的特殊武功。"
      assert text =~ "如果你下了决心，就再输入一次这条命令。"
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/want") == 1
      assert Enum.filter(conn.events, &(&1.topic == "family/detach")) == []
    end
  end

  describe "目标解析（LPC :38-58，夹具房间）" do
    test "二次输入且目标在场：置 pending/detach=目标pid 并发送 family/detach" do
      master = npc()
      p = player(temp: %{"pending/want" => 1})

      conn =
        p
        |> build_conn()
        |> with_fixture([master])
        |> then(&DetachCommand.run(&1, %{"name" => "俞莲舟"}))

      events = Enum.filter(conn.events, &(&1.topic == "family/detach"))
      assert length(events) == 1
      assert hd(events).data.name == "俞莲舟"
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/detach") == master.pid
    end

    test "目标不在场：清理 pending 两键并提示（LPC :42）" do
      p = player(temp: %{"pending/want" => 1})

      conn =
        p
        |> build_conn()
        |> with_fixture([])
        |> then(&DetachCommand.run(&1, %{"name" => "不存在的人"}))

      assert output_text(conn) =~ "你想和谁断绝师徒关系？"
      meta = updated_character(conn).meta
      assert PlayerMeta.get_temp(meta, "pending/want") == nil
      assert PlayerMeta.get_temp(meta, "pending/detach") == nil
    end

    test "指向自己：清理 pending 并提示（LPC :49）" do
      me = %{name: "张三", id: "player-1", pid: self()}
      p = player(temp: %{"pending/want" => 1})

      conn =
        p |> build_conn() |> with_fixture([me]) |> then(&DetachCommand.run(&1, %{"name" => "张三"}))

      assert output_text(conn) =~ "你想和自己断绝师徒关系？"
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/want") == nil
    end

    test "目标已死：清理 pending 并提示弄醒（LPC :56）" do
      dead = %{
        name: "俞莲舟",
        id: "wudang:yu",
        pid: spawn(fn -> :ok end),
        vitals: %Vitals{jing: 0, qi: 0, max_qi: 5000}
      }

      p = player(temp: %{"pending/want" => 1})

      conn =
        p
        |> build_conn()
        |> with_fixture([dead])
        |> then(&DetachCommand.run(&1, %{"name" => "俞莲舟"}))

      assert output_text(conn) =~ "你必须先把俞莲舟弄醒。"
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/want") == nil
    end
  end

  describe "cancel 分支（LPC :17-27；EX 用正确键，见模块文档）" do
    test "有在途请求：私发改变主意 + 投师父通知 + 清 pending" do
      master_pid = self()
      p = player(temp: %{"pending/detach" => master_pid, "pending/want" => 1})
      conn = DetachCommand.run(build_conn(p), %{"name" => "cancel"})

      assert output_text(conn) =~ "你改变主意不想脱离师门了。"
      meta = updated_character(conn).meta
      assert PlayerMeta.get_temp(meta, "pending/detach") == nil
      assert PlayerMeta.get_temp(meta, "pending/want") == nil

      assert_receive %Event{topic: "family/detach-cancel-notice", data: %{name: "张三"}}, 500
    end

    test "仅有 pending/want 未转发时 cancel 走无想法分支并保留 want（LPC 键口径）" do
      p = player(temp: %{"pending/want" => 1})
      conn = DetachCommand.run(build_conn(p), %{"name" => "cancel"})

      assert output_text(conn) =~ "你现在并没有脱离你的师父的想法。"
    end

    test "无任何在途请求：无想法文案" do
      conn = DetachCommand.run(build_conn(player()), %{"name" => "cancel"})
      assert output_text(conn) =~ "你现在并没有脱离你的师父的想法。"
    end
  end

  describe "NPC 侧叛师回执（family/detach-result）" do
    test "有 teach.family 的 NPC 回门派身份" do
      NpcFamilyEvent.detach(build_conn(npc()), %Event{
        topic: "family/detach",
        data: %{reply_to: self(), student_id: "player-1", student_name: "张三"}
      })

      assert_receive %Event{topic: "family/detach-result", data: data}
      assert data.ok == true
      assert data.family == "武当派"
      assert data.master_id == "wudang:yu"
      assert data.master_name == "俞莲舟"
    end

    test "无 teach 的 NPC 回 ok:false" do
      plain = %{npc() | meta: %NonPlayerMeta{}}

      NpcFamilyEvent.detach(build_conn(plain), %Event{
        topic: "family/detach",
        data: %{reply_to: self(), student_id: "player-1", student_name: "张三"}
      })

      assert_receive %Event{topic: "family/detach-result", data: data}
      assert data.ok == false
    end
  end

  describe "玩家侧回执：非嫡传拒绝（磕头广播在前，LPC :60-84）" do
    test "同门派非嫡传：磕头 + 大吃一惊拒绝，清 pending，不改门派" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:someone", master_name: "别人"},
          temp: %{"pending/detach" => self(), "pending/want" => 1}
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      broadcasts = room_broadcasts(conn)
      assert Enum.any?(broadcasts, &(&1 =~ "磕了一个头"))
      assert Enum.any?(broadcasts, &(&1 =~ "大吃一惊"))
      assert Enum.any?(broadcasts, &(&1 =~ "找你师父去"))

      updated = updated_character(conn)
      assert updated.meta.family.name == "武当派"
      assert PlayerMeta.get_temp(updated.meta, "pending/detach") == nil
      assert PlayerMeta.get_temp(updated.meta, "pending/want") == nil
      assert updated.meta.env == %{}
    end

    test "异门派：磕头 + 冷笑拒绝" do
      p =
        player(
          family: %{name: "峨眉派", master_id: "emei:x", master_name: "灭绝"},
          temp: %{"pending/detach" => self(), "pending/want" => 1}
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      broadcasts = room_broadcasts(conn)
      assert Enum.any?(broadcasts, &(&1 =~ "磕了一个头"))
      assert Enum.any?(broadcasts, &(&1 =~ "我又不是你师父，找我做甚？"))
      assert updated_character(conn).meta.family.name == "峨眉派"
    end

    test "ok:false 历史形态：磕头 + 异族拒绝，不落盘" do
      p = player(temp: %{"pending/detach" => self(), "pending/want" => 1})

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: false, reason: "老朽并无门派，何来叛师之说？", master_name: "老者"}
        })

      broadcasts = room_broadcasts(conn)
      assert Enum.any?(broadcasts, &(&1 =~ "磕了一个头"))
      assert Enum.any?(broadcasts, &(&1 =~ "我又不是你师父，找我做甚？"))
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/detach") == nil
    end

    test "无 pending/detach 令牌时嫡传回执幂等忽略（cancel 后迟到回执不结算）" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          skills: %{"sword" => 150},
          gongxian: 120
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      assert conn.private.update_character == nil
      assert room_broadcasts(conn) == []
    end
  end

  describe "玩家侧回执：嫡传落地（attempt_detach 罚时路径）" do
    test "精确惩罚：守卫类与未注册删除、其余 martial 封顶 100、知识类保留；清映射/准备/贡献/quest；写 env 计数；title 普通百姓；清 pending" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          skills: %{"sword" => 150, "parry" => 120, "taoism" => 80, "zha-hua-skill" => 50},
          mapped: %{"sword" => "parry"},
          prepared: %{"sword" => "parry"},
          gongxian: 120,
          quests: %{main: 1},
          temp: %{"pending/detach" => self(), "pending/want" => 1, "quest" => 1},
          env: %{}
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      updated = updated_character(conn)
      assert updated.meta.family == nil
      assert updated.meta.stats.skills == %{"sword" => 100, "taoism" => 80}
      assert updated.meta.stats.mapped == %{}
      assert updated.meta.stats.prepared == %{}
      assert updated.meta.stats.gongxian == 0
      assert updated.meta.title == "普通百姓"
      assert updated.meta.quests == nil
      assert PlayerMeta.get_temp(updated.meta, "pending/detach") == nil
      assert PlayerMeta.get_temp(updated.meta, "pending/want") == nil
      assert PlayerMeta.get_temp(updated.meta, "quest") == nil

      detach = Map.get(updated.meta.env, :detach)
      assert detach[:times] == 1
      assert detach["武当派"] == 1

      betrayer = Map.get(updated.meta.env, :betrayer)
      assert betrayer[:times] == 1
      assert betrayer["武当派"] == 1
    end

    test "场景广播：磕头 + sigh + 两句 say + 一指废功 + 尾句（顺序）" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          temp: %{"pending/detach" => self(), "pending/want" => 1}
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      # channel_changes 为逆序收集（最新在前），顺序断言须先 reverse
      broadcasts = room_broadcasts(conn) |> Enum.reverse()
      joined = Enum.join(broadcasts, "|")
      assert joined =~ "磕了一个头"
      assert joined =~ "叹了口气"
      assert joined =~ "既然如此，我也不便强留，你走吧！"
      assert joined =~ "不过走之前你得先把你学到的武功留下！"
      assert joined =~ "一声大喝，陡然一指正点在"
      assert joined =~ "的檀中大穴上。"
      assert joined =~ "你的武功我已给你废掉，今后你我再无师徒之份。"
      assert joined =~ "走吧走吧！走了就不要再回来！"

      idx = fn needle -> :binary.match(joined, needle) |> elem(0) end
      assert idx.("磕了一个头") < idx.("叹了口气")
      assert idx.("叹了口气") < idx.("一声大喝")
      assert idx.("一声大喝") < idx.("走吧走吧")
    end

    test "罚时眩晕：unconcious 置昏迷（jing 归零）" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          temp: %{"pending/detach" => self(), "pending/want" => 1},
          jing: 2000
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      assert updated_character(conn).meta.vitals.jing == 0
    end

    test "env 计数累加既有值（detach/betrayer）" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          temp: %{"pending/detach" => self(), "pending/want" => 1},
          env: %{betrayer: %{"times" => 1, "丐帮" => 1}, detach: %{times: 2}}
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      env = updated_character(conn).meta.env
      assert env.betrayer["times"] == 2
      assert env.betrayer["丐帮"] == 1
      assert env.betrayer["武当派"] == 1
      assert env.detach[:times] == 3
      assert env.detach["武当派"] == 1
    end
  end

  describe "转世豁免（old_family_name == 当前门派时不罚）" do
    test "技能/贡献不变、无眩晕、无一指场景，但尾句与副作用照发" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"},
          skills: %{"sword" => 150, "parry" => 120},
          gongxian: 120,
          temp: %{"pending/detach" => self(), "pending/want" => 1},
          env: %{old_family_name: "武当派"},
          jing: 2000
        )

      conn =
        DetachEvent.detach_result(build_conn(p), %Event{
          topic: "family/detach-result",
          data: %{ok: true, family: "武当派", master_id: "wudang:yu", master_name: "俞莲舟"}
        })

      updated = updated_character(conn)
      assert updated.meta.family == nil
      assert updated.meta.stats.skills == %{"sword" => 150, "parry" => 120}
      assert updated.meta.stats.gongxian == 120
      assert updated.meta.vitals.jing == 2000
      assert updated.meta.title == "普通百姓"

      joined = Enum.join(room_broadcasts(conn), "|")
      assert joined =~ "叹了口气"
      assert joined =~ "走吧走吧！走了就不要再回来！"
      refute joined =~ "檀中大穴"
      refute joined =~ "我也不便强留"
    end
  end

  describe "outcome 回执（房间转发分流）" do
    test ":not_found 提示并不发磕头" do
      p = player(temp: %{"pending/detach" => self(), "pending/want" => 1})

      conn =
        DetachEvent.detach_outcome(build_conn(p), %Event{
          topic: "family/detach-outcome",
          data: %{kind: :not_found, target_name: "", target_family: nil}
        })

      assert output_text(conn) =~ "你想和谁断绝师徒关系？"
      assert room_broadcasts(conn) == []
      assert PlayerMeta.get_temp(updated_character(conn).meta, "pending/detach") == nil
    end

    test ":dead 仅提示弄醒（不发磕头，LPC living 检查在磕头之前）" do
      p = player(temp: %{"pending/detach" => self(), "pending/want" => 1})

      conn =
        DetachEvent.detach_outcome(build_conn(p), %Event{
          topic: "family/detach-outcome",
          data: %{kind: :dead, target_name: "俞莲舟", target_family: nil}
        })

      assert output_text(conn) =~ "你必须先把俞莲舟弄醒。"
      assert room_broadcasts(conn) == []
    end

    test ":other_family 磕头 + 冷笑拒绝" do
      p =
        player(
          family: %{name: "峨眉派", master_id: "emei:x", master_name: "灭绝"},
          temp: %{"pending/detach" => self(), "pending/want" => 1}
        )

      conn =
        DetachEvent.detach_outcome(build_conn(p), %Event{
          topic: "family/detach-outcome",
          data: %{
            kind: :other_family,
            target_name: "俞莲舟",
            target_family: %{name: "武当派"}
          }
        })

      broadcasts = room_broadcasts(conn)
      assert Enum.any?(broadcasts, &(&1 =~ "磕了一个头"))
      assert Enum.any?(broadcasts, &(&1 =~ "我又不是你师父，找我做甚？"))
    end

    test ":same_family 磕头 + 大吃一惊拒绝" do
      p =
        player(
          family: %{name: "武当派", master_id: "wudang:someone", master_name: "别人"},
          temp: %{"pending/detach" => self(), "pending/want" => 1}
        )

      conn =
        DetachEvent.detach_outcome(build_conn(p), %Event{
          topic: "family/detach-outcome",
          data: %{
            kind: :same_family,
            target_name: "俞莲舟",
            target_family: %{name: "武当派"}
          }
        })

      broadcasts = room_broadcasts(conn)
      assert Enum.any?(broadcasts, &(&1 =~ "大吃一惊"))
      assert updated_character(conn).meta.family.name == "武当派"
    end
  end

  describe "路由解析" do
    test "detach/tuoli/叛师 均路由到 DetachCommand" do
      for input <- ["detach 俞莲舟", "tuoli 俞莲舟", "叛师 俞莲舟"] do
        {:ok, parsed} = Kantele.Character.Commands.parse(input)
        assert parsed.module == DetachCommand, input
      end
    end
  end
end
