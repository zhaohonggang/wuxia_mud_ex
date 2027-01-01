defmodule Kantele.World.LiandanFangTest do
  @moduledoc """
  `beijing:liandan_fang` 炼丹房定向测试（R1）。

  LPC 依据：`d/beijing/liandan_fang.c` do_liandan / liandan

  覆盖：全部守门文案、第 1 步投炉（temp=3 + busy + vision）、
  别的房间/别的 NPC 放行、finish/1 三条分支（失败/珍品/普通）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.LiandanFang.Liandan

  @room_id "beijing:liandan_fang"

  @msg_busy "等你有空了再说吧。\n"
  @msg_not_started "炼丹之地，切勿滋扰。\n"
  @msg_no_materials "原料都没有，炼什么啊？\n"
  @msg_crafting "丹药炼制中，请勿分心。\n"
  @msg_finished "炼制成功，快去复命吧。\n"
  @msg_low_vitals "你现在的精神状况无法炼制丹药。\n"

  defp character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:liandan_tester"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, skills: %{"liandan-shu" => 150}}
          ),
        vitals:
          Keyword.get(
            opts,
            :vitals,
            %Vitals{qi: 150, max_qi: 150, jing: 150, max_jing: 150, neili: 150, max_neili: 150}
          ),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp busy_character do
    %Kalevala.Character{
      id: "player:liandan_tester",
      name: "张三",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{combat_exp: 10_000_000, skills: %{"liandan-shu" => 150}},
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 150,
          max_jing: 150,
          neili: 150,
          max_neili: 150
        },
        temp: %{},
        combat: Combat.start_busy(%Combat{}, 10)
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
      verb: Keyword.get(opts, :verb, "liandan"),
      trailing: Keyword.get(opts, :trailing, ""),
      room_id: Keyword.get(opts, :room_id, @room_id)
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
    test "beijing:liandan_fang 的 liandan 动词已注册到 Liandan" do
      assert {:ok, {Liandan, :run}} = RoomActionHandlers.lookup(@room_id, "do_liandan")
    end

    test "其它房间未注册 liandan，不抢全局命令" do
      assert {:unimplemented, "do_liandan"} =
               RoomActionHandlers.lookup("city:kedian", "do_liandan")
    end
  end

  describe "do_liandan 守门" do
    test "busy → 私发「等你有空了再说吧。」" do
      conn = handler_conn(character: busy_character())
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_busy
    end

    test "temp liandan < 1 → 私发「炼丹之地，切勿滋扰。」" do
      conn = handler_conn(character: character(temp: %{"liandan" => 0}))
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_not_started
    end

    test "temp liandan < 2（=1） → 私发「原料都没有，炼什么啊？」" do
      conn = handler_conn(character: character(temp: %{"liandan" => 1}))
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_no_materials
    end

    test "temp liandan == 3 → 私发「丹药炼制中，请勿分心。」" do
      conn = handler_conn(character: character(temp: %{"liandan" => 3}))
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_crafting
    end

    test "temp liandan == 4 → 私发「炼制成功，快去复命吧。」" do
      conn = handler_conn(character: character(temp: %{"liandan" => 4}))
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_finished
    end

    test "jing < 80 → 私发「你现在的精神状况无法炼制丹药。」" do
      conn =
        handler_conn(
          character:
            character(
              temp: %{"liandan" => 2},
              vitals: %Vitals{jing: 30, max_jing: 150}
            )
        )

      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_low_vitals
    end

    test "qi < 80 → 私发「你现在的精神状况无法炼制丹药。」" do
      conn =
        handler_conn(
          character:
            character(
              temp: %{"liandan" => 2},
              vitals: %Vitals{qi: 30, max_qi: 150}
            )
        )

      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_low_vitals
    end
  end

  describe "do_liandan 第 1 步：投炉" do
    test "所有守门通过 → temp=3，busy，房间广播投炉文案" do
      conn = handler_conn(character: character(temp: %{"liandan" => 2}))
      result = Liandan.run(conn, params())

      assert is_map(result)
      # temp 被设为 3
      assert Map.get(result.private.update_character.meta.temp, "liandan") == 3
      # 房间广播投炉文案（$N 被替换为 {npc}，由 VisionView 渲染）
      assert vision_text(result) =~ "{npc}将原料药材一一放进炉中，盘腿坐下，闭目静待。"
      # 没有私发输出（message_vision 只广播，不私发）
      assert output_text(result) == ""
    end

    test "temp liandan 缺失（nil）视为 0 → 走「炼丹之地，切勿滋扰。」" do
      conn = handler_conn(character: character(temp: %{}))
      result = Liandan.run(conn, params())

      assert output_text(result) == @msg_not_started
    end
  end

  describe "finish/1：延时结算" do
    test "玩家已离开房间 → 不做任何处理，返回 conn" do
      conn =
        handler_conn(
          character: %{
            character()
            | room_id: "city:kedian"
          }
        )

      result = Liandan.finish(conn)

      assert is_map(result)
      assert output_text(result) == ""
    end

    test "失败分支（skill 极低）：若随机命中则灰头土脸，temp 被置 1 或清理" do
      # skill=1，:rand.uniform(1) = 1，<= 100 恒真；:rand.uniform(5) == 1 20% 概率
      # 若随机命中，走失败分支（temp=1）；否则走普通分支（temp=nil）。两者都可接受。
      low_skill_char =
        character(stats: %Stats{combat_exp: 10_000_000, skills: %{"liandan-shu" => 1}})

      conn = handler_conn(character: low_skill_char)

      result = Liandan.finish(conn)

      # temp 要么是 1（失败分支），要么是 nil（普通分支已 delete_temp）
      assert Map.get(result.private.update_character.meta.temp, "liandan") in [nil, 1]
    end

    test "skill>=400：任一成功分支，不提升技能，只有物品文案" do
      conn =
        handler_conn(
          character:
            character(stats: %Stats{combat_exp: 10_000_000, skills: %{"liandan-shu" => 500}})
        )

      result = Liandan.finish(conn)

      # 特殊分支（珍品）或普通分支，都应有「你炼成了」私发文案
      assert output_text(result) =~ "你炼成了"
      # skill >= 400，不应有技能提升文案
      refute output_text(result) =~ "炼丹术」提高了"
      # temp 已被清理
      assert Map.get(result.private.update_character.meta.temp, "liandan") == nil
    end

    test "skill<400：任一成功分支，技能被提升" do
      conn =
        handler_conn(
          character:
            character(stats: %Stats{combat_exp: 10_000_000, skills: %{"liandan-shu" => 150}})
        )

      result = Liandan.finish(conn)

      temp_val = Map.get(result.private.update_character.meta.temp, "liandan")

      cond do
        temp_val == 1 ->
          # 失败分支：灰头土脸文案，无私发输出，无技能提升
          assert vision_text(result) =~ "灰头土脸"
          assert output_text(result) == ""

        temp_val == nil ->
          # 特殊或普通分支：有「你炼成了」私发文案 + 技能提升文案
          assert output_text(result) =~ "你炼成了"
          assert output_text(result) =~ "在炼丹过程中你的「炼丹术」提高了！"
          new_skill = Stats.skill(result.private.update_character.meta.stats, "liandan-shu")
          assert new_skill > 150
      end
    end
  end

  describe "安全降级" do
    test "别的房间 → :not_handled" do
      assert :not_handled = Liandan.run(handler_conn(), params(room_id: "city:kedian"))
    end

    test "别的动词 → :not_handled" do
      assert :not_handled = Liandan.run(handler_conn(), params(verb: "look"))
    end
  end
end
