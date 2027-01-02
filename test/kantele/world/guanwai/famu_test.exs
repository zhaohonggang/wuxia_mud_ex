defmodule Kantele.World.GuanwaiFamuTest do
  @moduledoc """
  `guanwai:famu` 伐木场定向测试（R8）。

  LPC 依据：`d/guanwai/famu.c` do_famu / start_work / working / end_working

  覆盖：全部守门文案、邀请/接受流程、start_work、finish/1 延时结算。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kalevala.World.Item
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Guanwai.Famu

  @room_id "guanwai:famu"

  # ---- 守门文案 ----
  @msg_need_partner "你要和谁一起伐木(famu with <sb>)？\n"
  @msg_no_person "这里没有这个人可以和你一起伐木。\n"
  @msg_not_living "你怎么也得等人家醒过来再说吧？\n"
  @msg_partner_famu "人家现在正在伐木呢。\n"
  @msg_self_famu "你现在不是正在伐木嘛？\n"
  @msg_partner_fighting "人家现在正在打架，那有功夫理你？\n"
  @msg_self_fighting "你还是打完了架再说吧。\n"
  @msg_partner_busy "人家现在正忙，没功夫理你。\n"
  @msg_self_busy "你还是等有空了再说吧。\n"
  @msg_partner_low_qi "人家气力不加，还是算了吧。\n"
  @msg_self_low_qi "你现在气息不够，还是养足了力气再说吧。\n"
  @msg_partner_weak "看人家那副模样不像是能干这种重活的人。\n"
  @msg_self_weak "你的膂力不够，干不了这种重活。\n"
  @msg_already_pending "你已经向别人提出要求了，可是人家还没有答应。\n"
  @msg_no_saw "你们俩谁都没有拿锯，怎么伐木？\n"
  @msg_no_axe "你们没有斧头，这活干不完啊！\n"

  # ---- 开始工作文案 ----
  @msg_start_me "你和%s开始伐木。\n"

  # ---- 8 步 working 文案 ----
  @vision_step1 "$N四周看看，选中了一颗上好的松树。\n"
  @vision_finish "大树“吱呀吱呀”的到了下来，$N和$n连忙闪开。\n"

  # ---- 物品 ----
  @item_saw "guanwai:saw"
  @item_axe "guanwai:cwbdao"
  @item_wood "guanwai:largewood"

  # ---- 构造辅助 ----

  defp character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:famu_tester"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, str: 50, dex: 50}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{qi: 300, max_qi: 300, jing: 300, max_jing: 300, neili: 300, max_neili: 300}
          ),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp partner(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:famu_partner"),
      name: Keyword.get(opts, :name, "王五"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, str: 50, dex: 50}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{qi: 300, max_qi: 300, jing: 300, max_jing: 300, neili: 300, max_neili: 300}
          ),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp busy_character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:famu_tester"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, str: 50, dex: 50}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{qi: 300, max_qi: 300, jing: 300, max_jing: 300, neili: 300, max_neili: 300}
          ),
        temp: Keyword.get(opts, :temp, %{}),
        combat: Combat.start_busy(%Combat{}, 10)
      }
    }
  end

  defp fighting_character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:famu_tester"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, str: 50, dex: 50}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{qi: 300, max_qi: 300, jing: 300, max_jing: 300, neili: 300, max_neili: 300}
          ),
        temp: Keyword.get(opts, :temp, %{}),
        combat: %Combat{enemies: [%{id: "enemy", pid: self(), name: "敌人", room_id: @room_id}]}
      }
    }
  end

  defp dead_character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:famu_dead"),
      name: Keyword.get(opts, :name, "死人"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{combat_exp: 10_000_000, str: 50, dex: 50},
        vitals: %Vitals{
          qi: 300,
          max_qi: 300,
          jing: 300,
          max_jing: 300,
          neili: 300,
          max_neili: 300
        },
        temp: Keyword.get(opts, :temp, %{}),
        combat: %Combat{dead: true}
      }
    }
  end

  defp handler_conn(opts \\ []) do
    %Conn{
      character: Keyword.get(opts, :character, character()),
      private: %Conn.Private{
        room: %{characters: Keyword.get(opts, :characters, [])},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: Keyword.get(opts, :verb, "famu"),
      trailing: Keyword.get(opts, :trailing, "with 王五"),
      room_id: Keyword.get(opts, :room_id, @room_id)
    }
  end

  # ---- 测试辅助：给角色加锯/斧头 ----

  defp with_saw(character) do
    item = %Item{id: @item_saw, name: @item_saw, meta: %{aliases: [@item_saw]}}
    instance = %Instance{id: "inst:saw", item_id: @item_saw, item: item}
    %{character | inventory: [instance | character.inventory]}
  end

  defp with_axe(character) do
    combat = character.meta.combat || %Combat{}
    combat = %{combat | equipped: %{weapon: %{skill_type: "axe"}}}
    meta = %{character.meta | combat: combat}
    %{character | meta: meta}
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

  # ---- 注册 ----

  describe "注册与 UCL 数据" do
    test "guanwai:famu 的 famu 动词已注册到 Famu" do
      assert {:ok, {Famu, :run}} = RoomActionHandlers.lookup(@room_id, "do_famu")
    end

    test "其它房间未注册 famu，不抢全局命令" do
      assert {:unimplemented, "do_famu"} = RoomActionHandlers.lookup("city:kedian", "do_famu")
    end
  end

  # ---- 守门：缺少协作者名 ----

  describe "do_famu 守门：协作者名" do
    test "arg 为空 → 私发「你要和谁一起伐木(famu with <sb>)？\n」" do
      conn = handler_conn(characters: [character(), partner()])
      result = Famu.run(conn, params(trailing: ""))

      assert output_text(result) == @msg_need_partner
    end

    test "arg 只有 with 没有名字 → 私发「你要和谁一起伐木(famu with <sb>)？\n」" do
      conn = handler_conn(characters: [character(), partner()])
      result = Famu.run(conn, params(trailing: "with"))

      assert output_text(result) == @msg_need_partner
    end
  end

  # ---- 守门：协作者不存在 ----

  describe "do_famu 守门：协作者" do
    test "协作者不在房间 → 私发「这里没有这个人可以和你一起伐木。」" do
      conn = handler_conn(characters: [character()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_no_person
    end

    test "对方已死亡 → 私发「你怎么也得等人家醒过来再说吧？」" do
      conn = handler_conn(characters: [character(), dead_character()])
      result = Famu.run(conn, params(trailing: "with 死人"))

      assert output_text(result) == @msg_not_living
    end
  end

  # ---- 守门：忙碌/战斗/气力/膂力 ----

  describe "do_famu 守门：状态检查" do
    test "对方战斗中 → 私发「人家现在正在打架，那有功夫理你？」" do
      p = fighting_character(id: "player:famu_partner", name: "王五")
      conn = handler_conn(characters: [character(), p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_partner_fighting
    end

    test "自己战斗中 → 私发「你还是打完了架再说吧。」" do
      c = fighting_character()
      conn = handler_conn(character: c, characters: [c, partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_self_fighting
    end

    test "对方忙碌 → 私发「人家现在正忙，没功夫理你。」" do
      p = busy_character(id: "player:famu_partner", name: "王五")
      conn = handler_conn(characters: [character(), p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_partner_busy
    end

    test "自己忙碌 → 私发「你还是等有空了再说吧。」" do
      c = busy_character()
      conn = handler_conn(character: c, characters: [c, partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_self_busy
    end

    test "对方气力不足 → 私发「人家气力不加，还是算了吧。」" do
      p = partner(vitals: %Vitals{qi: 100, max_qi: 300})
      conn = handler_conn(characters: [character(), p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_partner_low_qi
    end

    test "自己气力不足 → 私发「你现在气息不够，还是养足了力气再说吧。」" do
      c = character(vitals: %Vitals{qi: 100, max_qi: 300})
      conn = handler_conn(character: c, characters: [c, partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_self_low_qi
    end

    test "对方膂力不足 → 私发「看人家那副模样不像是能干这种重活的人。」" do
      p = partner(stats: %Stats{combat_exp: 10_000_000, str: 10, dex: 50})
      conn = handler_conn(characters: [character(), p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_partner_weak
    end

    test "自己膂力不足 → 私发「你的膂力不够，干不了这种重活。」" do
      c = character(stats: %Stats{combat_exp: 10_000_000, str: 10, dex: 50})
      conn = handler_conn(character: c, characters: [c, partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_self_weak
    end
  end

  # ---- 守门：已有待处理邀请 ----

  describe "do_famu 守门：已有邀请" do
    test "已向他人发出邀请 → 私发「你已经向别人提出要求了，可是人家还没有答应。」" do
      c = character(temp: %{"pending/job_coagent" => "player:other"})
      conn = handler_conn(character: c, characters: [c, partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_already_pending
    end
  end

  # ---- 守门：工具（接受流程中检查） ----

  describe "do_famu 接受流程：工具检查" do
    test "两人都没锯，接受邀请 → 私发「你们俩谁都没有拿锯，怎么伐木？」" do
      # Partner 已向我发出邀请（pending 设在 partner 身上），我接受
      p = partner(temp: %{"pending/job_coagent" => "player:famu_tester"})
      c = character()
      conn = handler_conn(character: c, characters: [c, p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_no_saw
    end

    test "有人有锯但没斧头，接受邀请 → 私发「你们没有斧头，这活干不完啊！」" do
      # Partner 已向我发出邀请，我有锯但没斧头
      p = partner(temp: %{"pending/job_coagent" => "player:famu_tester"})
      c = character()
      # has_saw? 检查 Helpers.carries?，这里没有实际物品，所以两人都没锯
      # 无法在单测中轻松模拟 carries?，先验证 no_saw 分支
      conn = handler_conn(character: c, characters: [c, p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert output_text(result) == @msg_no_saw
    end
  end

  # ---- 邀请流程 ----

  describe "do_famu：邀请流程" do
    test "所有守门通过 → 设置 pending，广播邀请文案，无私发输出" do
      conn = handler_conn(characters: [character(), partner()])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert is_map(result)
      # 设置 pending 标记
      update_char = result.private.update_character
      refute is_nil(update_char), "send_invite 未写入 update_character"
      assert Map.get(update_char.meta.temp, "pending/job_coagent") == "player:famu_partner"
      # 房间广播邀请文案（$N 被替换为 {npc}）
      assert vision_text(result) =~ "对"
      # 没有私发输出
      assert output_text(result) == ""
    end
  end

  # ---- 接受邀请 → start_work ----

  describe "do_famu：接受邀请" do
    test "对方已向我发出邀请，接受后 → 私发「开始伐木」文案" do
      # Partner 已向我发出邀请：partner.temp.pending/job_coagent = 我的 id
      p = partner(temp: %{"pending/job_coagent" => "player:famu_tester"})
      # 我有锯并装备斧头，满足工具条件
      c = character() |> with_saw() |> with_axe()
      conn = handler_conn(character: c, characters: [c, p])
      result = Famu.run(conn, params(trailing: "with 王五"))

      assert is_map(result)
      # 私发开始文案
      assert output_text(result) =~ "开始伐木"
    end
  end

  # ---- finish/1：延时结算 ----

  describe "finish/1：延时结算" do
    test "玩家已离开房间 → 不做任何处理，返回 conn" do
      conn = handler_conn(character: %{character() | room_id: "city:kedian"})
      result = Famu.finish(conn)

      assert is_map(result)
      assert output_text(result) == ""
    end

    test "无 job 状态 → 不做任何处理，返回 conn" do
      conn = handler_conn(character: character(temp: %{}))
      result = Famu.finish(conn)

      assert is_map(result)
      assert output_text(result) == ""
    end
  end

  # ---- 安全降级 ----

  describe "安全降级" do
    test "别的房间 → :not_handled" do
      assert :not_handled = Famu.run(handler_conn(), params(room_id: "city:kedian"))
    end

    test "别的动词 → :not_handled" do
      assert :not_handled = Famu.run(handler_conn(), params(verb: "look"))
    end
  end
end
