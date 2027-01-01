defmodule Kantele.World.RefereeTest do
  @moduledoc """
  city:leitai #N15-#N18 公平子擂台裁判定向测试。

  LPC 依据：`adm/npc/referee.c`
  - `do_bihua`（bihua/bi/hit/fight/qiecuo）：双方比武两步挑战
  - `do_halt`（halt/h）：静默消费
  - `do_no`（beg/steal/quanjia/persuade/touxi/ansuan/kill）：NPC say 训斥拒绝

  覆盖：全部 14 动词注册、do_no 拒绝文案、bihua 各路守卫、两步挑战流程、
  halt/h 静默消费、别的房间/别的 NPC 放行。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.Referee
  alias Kantele.World.Room

  @room_id "city:leitai"
  @referee_name "公平子"
  @refuse_suffix "！这里众目睽睽，岂能做此不才之事？"

  @no_verbs ["beg", "steal", "quanjia", "persuade", "touxi", "ansuan", "kill"]
  @bihua_verbs ["bihua", "bi", "hit", "fight", "qiecuo"]
  @halt_verbs ["halt", "h"]

  defp referee do
    %Kalevala.Character{
      id: "npc:adm_referee",
      name: @referee_name,
      room_id: @room_id,
      meta: %NonPlayerMeta{
        aliases: ["gongping zi", "zi", "referee"],
        init: %{
          add_actions: [
            "bihua",
            "bi",
            "hit",
            "fight",
            "qiecuo",
            "halt",
            "h",
            "beg",
            "steal",
            "quanjia",
            "persuade",
            "touxi",
            "ansuan",
            "kill"
          ]
        }
      },
      pid: nil
    }
  end

  defp challenger(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:referee_challenger"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 50_000, skills: %{}}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{
              qi: 150,
              max_qi: 150,
              jing: 150,
              max_jing: 150,
              neili: 150,
              max_neili: 150
            }
          ),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp target(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:referee_target"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 50_000, skills: %{}}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{
              qi: 150,
              max_qi: 150,
              jing: 150,
              max_jing: 150,
              neili: 150,
              max_neili: 150
            }
          ),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp handler_conn(opts \\ []) do
    %Conn{
      character: Keyword.get(opts, :character, challenger()),
      private: %Conn.Private{
        room: %{characters: Keyword.get(opts, :characters, [referee(), challenger(), target()])},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: Keyword.get(opts, :verb, "bihua"),
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: Keyword.get(opts, :room_id, @room_id),
      npc: Keyword.get(opts, :npc, referee())
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
    |> Enum.join("")
  end

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join("")
  end

  describe "注册与 UCL 数据" do
    test "city:leitai 的全部 14 个动词已注册到 Referee" do
      for verb <- @bihua_verbs ++ @halt_verbs ++ @no_verbs do
        assert {:ok, {Referee, :run}} = NpcActionHandlers.lookup(@room_id, verb)
      end
    end

    test "其它房间未注册 bihua/no 动词，不抢全局命令（halt/h 是全局动词，例外）" do
      for verb <- @bihua_verbs ++ @no_verbs do
        assert {:unimplemented, verb} = NpcActionHandlers.lookup("city:kedian", verb)
      end
    end
  end

  describe "do_no（beg/steal/quanjia/persuade/touxi/ansuan/kill）：NPC 训斥拒绝" do
    test "beg → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "beg", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "steal → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "steal", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "quanjia → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "quanjia", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "persuade → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "persuade", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "touxi → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "touxi", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "ansuan → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "ansuan", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end

    test "kill → 公平子说训斥文案，返回 conn（不放行全局命令）" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(verb: "kill", npc: referee()))

      assert is_map(result)
      assert vision_text(result) =~ "公平子说道：张三！这里众目睽睽，岂能做此不才之事？"
      refute output_text(result) =~ "不才之事"
    end
  end

  describe "bihua 守卫" do
    test "无参数 → 私发「你要和谁比划？」" do
      result = Referee.run(handler_conn(), params(trailing: ""))

      assert output_text(result) == "你要和谁比划？\n"
      refute vision_text(result) =~ "比划"
    end

    test "对自己挑战 → 私发拒绝文案" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(trailing: "张三"))

      assert output_text(result) == "你是不是以为天下就你自己是老大，再没有第二个英雄了。\n"
    end

    test "目标不是玩家（NPC） → 私发拒绝文案" do
      conn = handler_conn(characters: [referee(), challenger(), referee()])
      result = Referee.run(handler_conn(), params(trailing: "公平子"))

      assert output_text(result) == "你想向人家挑战，可是人家根本没有理你。\n"
    end

    test "发起者气 < 70% → 私发体力不足" do
      conn = handler_conn(character: challenger(vitals: %Vitals{qi: 60, max_qi: 150}))
      result = Referee.run(conn, params(trailing: "李四"))

      assert output_text(result) == "你现在体力不够充沛，何必忙着动手？\n"
    end

    test "目标气 < 70% → 私发对方体力不支" do
      conn = handler_conn(character: challenger())
      result = Referee.run(conn, params(trailing: "李四"))
      # 李四的气在 target() 里默认 150，这里把 target 换成低气版本
      low_qi_target = target(vitals: %Vitals{qi: 60, max_qi: 150})

      conn =
        handler_conn(
          character: challenger(),
          characters: [referee(), challenger(), low_qi_target]
        )

      result = Referee.run(conn, params(trailing: "李四"))

      assert output_text(result) == "人家现在似乎体力不支，还是等会儿再说吧。\n"
    end

    test "发起者经验 < 10000 → 公平子冷笑拒绝（私发）" do
      conn = handler_conn(character: challenger(stats: %Stats{combat_exp: 5000}))
      result = Referee.run(conn, params(trailing: "李四"))

      assert output_text(result) == "公平子冷笑道：你是哪儿来的？我怎么从来没有听说过？滚开！少在这里添乱。\n"
      refute vision_text(result) =~ "滚开"
    end

    test "目标经验 < 10000 → 公平子劝退（私发）" do
      low_exp_target = target(stats: %Stats{combat_exp: 5000})

      conn =
        handler_conn(
          character: challenger(),
          characters: [referee(), challenger(), low_exp_target]
        )

      result = Referee.run(conn, params(trailing: "李四"))

      assert output_text(result) == "公平子看看你道：算了吧，李四武功低微，你出手似乎有失身份。\n"
      refute vision_text(result) =~ "有失身份"
    end
  end

  describe "bihua 两步挑战" do
    test "第 1 步：发出挑战，设置 pending/fight，房间广播挑战文案" do
      conn = handler_conn(character: challenger(name: "张三"))
      result = Referee.run(conn, params(trailing: "李四"))

      assert is_map(result)
      # pending/fight 被设为目标 id
      assert PlayerMeta.get_temp(result.private.update_character.meta, "pending/fight") ==
               "player:referee_target"

      # 房间广播挑战文案（{npc}=张三，李四=目标名，公平子=裁判名）
      assert vision_text(result) =~ "{npc}朗声对李四道：今日幸会，我们何不一较高低，就由公平子先生为我们见证可好？"
    end

    test "第 2 步：接受挑战，广播接受文案，发布【以武会友】，加入 combat/attack 事件" do
      # 张三此前已对李四设置 pending/fight = 李四.id
      # 李四现在对张三使用 bihua
      challenger_with_pending =
        challenger(
          name: "张三",
          temp: %{"pending/fight" => "player:referee_target"}
        )

      conn =
        handler_conn(
          character: target(name: "李四"),
          characters: [referee(), challenger_with_pending, target(name: "李四")]
        )

      result =
        Referee.run(conn, params(verb: "bihua", trailing: "张三", character: target(name: "李四")))

      assert is_map(result)
      # 李四的 pending/fight 被清除（接受方不应持有 pending）
      assert PlayerMeta.get_temp(result.private.update_character.meta, "pending/fight") == nil
      # 房间广播接受文案
      assert vision_text(result) =~ "{npc}点头道：很好，来吧，不必客气！"
      # combat/attack duel 事件被加入
      assert length(result.events) == 1
      event = hd(result.events)
      assert event.topic == "combat/attack"
      assert event.data == %{name: "张三", type: "duel"}
    end

    test "发起者已有 pending 指向同一人 → 提示正在等待答应" do
      conn =
        handler_conn(
          character: challenger(name: "张三", temp: %{"pending/fight" => "player:referee_target"})
        )

      result = Referee.run(conn, params(trailing: "李四"))

      assert output_text(result) == "你正在向人家挑战，可是人家还没有答应。\n"
    end
  end

  describe "halt/h：静默消费" do
    test "halt → 返回 conn，无任何输出" do
      result = Referee.run(handler_conn(), params(verb: "halt"))

      assert is_map(result)
      assert output_text(result) == ""
      assert vision_text(result) == ""
    end

    test "h → 返回 conn，无任何输出" do
      result = Referee.run(handler_conn(), params(verb: "h"))

      assert is_map(result)
      assert output_text(result) == ""
      assert vision_text(result) == ""
    end
  end

  describe "安全降级" do
    test "别的房间 → :not_handled" do
      assert :not_handled = Referee.run(handler_conn(), params(room_id: "city:kedian"))
    end

    test "别的 NPC → :not_handled" do
      other_npc = %Kalevala.Character{
        id: "npc:other",
        name: "杂役",
        room_id: @room_id,
        meta: %NonPlayerMeta{aliases: ["杂役"]},
        pid: nil
      }

      assert :not_handled = Referee.run(handler_conn(), params(npc: other_npc))
    end
  end
end
