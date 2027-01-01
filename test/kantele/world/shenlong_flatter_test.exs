defmodule Kantele.World.ShenlongFlatterTest do
  @moduledoc """
  神龙教 #N12 洪安通 flatter 定向测试。

  LPC 依据：`kungfu/class/shenlong/hong.c:106-132` 的 `do_flatter(string arg)`。
  覆盖：无 pending → NPC 说「你想嚷嚷什么，吵得我心烦意乱的。」；
  无 arg → notify_fail「你说我什么？」；清 pending 后广播 arg；
  四句全中（"万年不老"+"永享仙福"+"寿与天齐"+"文武仁圣"）→ smile + say + recruit；
  否则 → say 拒绝 + kill_ob。

  与 `Kantele.World.XingxiuFlatterTest` 对比：
  - 无 pending 时 Hong 会说话（房间广播），丁春秋静默放行（`:not_handled`）
  - 成功需四句全中（AND），丁春秋只需称号+任一颂词（OR）
  - 失败时 Hong 发起 kill_ob，丁春秋只播拒绝文案
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.NpcActionHandlers
  alias Kantele.World.NpcActions.ShenlongFlatter
  alias Kantele.World.Room

  @room_id "shenlong:dating"
  @npc_name "洪安通"
  @pending_key "pending/flatter"

  @all_praises "万年不老！永享仙福！寿与天齐！文武仁圣！"

  defp apprentice do
    %{
      family: "神龙教",
      permit_recruit: true,
      no_min_shen: true,
      min_exp: 0,
      min_skills: %{},
      accept_msg: "这还差不多。",
      pending_recruit: "flatter",
      pending_recruit_msg: "我洪安通比起古往今来的圣人怎么样啊？",
      pending_recruit_emote: "洪安通微闭双眼，手捻长须，一副等人拍马(flatter)的样子。",
      pending_recruit_deny: "你如此不把老仙放在眼里，老仙怎会收你？",
      pending_recruit_fail: "你如此不把我放在眼里，我怎能收你？",
      pending_recruit_no_arg: "你说洪安通什么？"
    }
  end

  defp stats(overrides \\ %{}) do
    Map.merge(
      %Stats{
        shen: -50_000,
        combat_exp: 500_000,
        skills: %{"shenlong-xinfa" => 100, "shedao-qigong" => 100}
      },
      overrides
    )
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:shenlong_flatter_test"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: Keyword.get(opts, :stats, stats()),
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 150,
          max_jing: 150,
          neili: 150,
          max_neili: 150
        },
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  # 测试 kill_ob 路径时 npc 无真实 pid，NpcAttack.kill_ob 返回 {:error, :no_process}，不崩溃。
  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "npc:shenlong_hong"),
      name: Keyword.get(opts, :name, @npc_name),
      room_id: @room_id,
      meta: %NonPlayerMeta{
        aliases: Keyword.get(opts, :aliases, ["hong antong", "hong"]),
        teach: %{family: "神龙教"},
        apprentice: apprentice()
      },
      pid: Keyword.get(opts, :pid, nil)
    }
  end

  defp handler_conn(opts \\ []) do
    %Conn{
      character: player(opts),
      private: %Conn.Private{
        room: %Room{id: @room_id},
        channel_changes: []
      },
      output: []
    }
  end

  defp params(opts \\ []) do
    %{
      verb: "flatter",
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: Keyword.get(opts, :room_id, @room_id),
      npc: Keyword.get(opts, :npc, npc())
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

  defp updated(conn), do: conn.private.update_character || conn.character

  describe "注册与 UCL 数据" do
    test "shenlong:dating 的 flatter 已注册到 ShenlongFlatter" do
      assert {:ok, {ShenlongFlatter, :run}} = NpcActionHandlers.lookup(@room_id, "flatter")
    end

    test "其它房间未注册 flatter，不抢同名动词" do
      assert {:unimplemented, "flatter"} = NpcActionHandlers.lookup("city:kedian", "flatter")
    end
  end

  describe "flatter handler（LPC do_flatter）" do
    test "无 pending → 房间广播「洪安通说道：你想嚷嚷什么，吵得我心烦意乱的。」" do
      result = ShenlongFlatter.run(handler_conn(), params())

      assert is_map(result)
      assert vision_text(result) =~ "#{@npc_name}说道：你想嚷嚷什么，吵得我心烦意乱的。"
      refute output_text(result) =~ "心烦意乱"
    end

    test "别的房间 → :not_handled" do
      assert :not_handled = ShenlongFlatter.run(handler_conn(), params(room_id: "city:kedian"))
    end

    test "别的 NPC → :not_handled" do
      assert :not_handled =
               ShenlongFlatter.run(
                 handler_conn(),
                 params(
                   npc: npc(name: "章老三", id: "npc:zhang3", aliases: ["zhang laosan", "zhang"])
                 )
               )
    end

    test "无参数 → 私发「你说我什么？」，pending 保留" do
      conn = handler_conn(temp: %{@pending_key => 1})
      result = ShenlongFlatter.run(conn, params(trailing: ""))

      assert output_text(result) == "你说我什么？\n"
      assert PlayerMeta.get_temp(updated(result).meta, @pending_key) == 1
    end

    test "只含部分口号 → 清 pending、广播 arg、说拒绝、不入门派、不崩溃（kill_ob 无 pid）" do
      conn = handler_conn(temp: %{@pending_key => 1})
      result = ShenlongFlatter.run(conn, params(trailing: "万年不老，你威武！"))

      enrolled = updated(result)
      assert PlayerMeta.get_temp(enrolled.meta, @pending_key) == nil
      assert enrolled.meta.family == nil
      assert vision_text(result) =~ "{npc}大声说道：万年不老，你威武！"
      assert vision_text(result) =~ "#{@npc_name}说道：你如此不把我放在眼里，我又怎能容你？!"
      refute output_text(result) =~ "这还差不多"
    end

    test "含四句口号 → 清 pending、广播 arg、smile、say「这还差不多。」、recruit 入神龙教" do
      conn = handler_conn(temp: %{@pending_key => 1})
      result = ShenlongFlatter.run(conn, params(trailing: @all_praises))

      enrolled = updated(result)
      assert PlayerMeta.get_temp(enrolled.meta, @pending_key) == nil
      assert enrolled.meta.family.name == "神龙教"
      assert enrolled.meta.family.master_name == @npc_name
      assert vision_text(result) =~ "{npc}大声说道：#{@all_praises}"
      assert vision_text(result) =~ "#{@npc_name}愉快地微笑着。"
      assert vision_text(result) =~ "#{@npc_name}说道：这还差不多。"
      # 成功台词只由 NPC 房间广播一次，FamilyEvent 不再私发一遍。
      refute output_text(result) =~ "这还差不多"
    end
  end
end
