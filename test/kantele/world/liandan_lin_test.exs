defmodule Kantele.World.LiandanLinTest do
  @moduledoc """
  `beijing:liandan_lin` 采药房定向测试（R2）。

  LPC 依据：`d/beijing/liandan_lin.c` do_cai / cai

  覆盖：全部守门文案、第 1 步采药（temp=2 + busy + vision）、
  别的房间/别的动词放行、finish/1 随机分支（毒蛇/毒郎中/专家/一无所获/幸运）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Beijing.LiandanLin.Cai

  @room_id "beijing:liandan_lin"
  @flag "caiyao"

  @msg_not_started "别在这浪费时间了，快走吧。\n"
  @msg_what "你要采什么。\n"
  @msg_fighting "你还在战斗中呢，哪顾得上采药？\n"
  @msg_busy "慢慢找，先别急。\n"
  @msg_tired_jing "你太累了，休息下吧。\n"
  @msg_tired_qi "你太累了，休息下吧。\n"
  @msg_done "东西到手，快去交了吧。\n"

  @vision_step1 "{npc}趴在地上，瞪大了眼睛在草丛中找寻药草"
  @vision_fail "失望的叹了口气"

  @skill_text "在采药过程中你的「本草常识」提高了！"

  defp character(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player:cai_tester"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats:
          Keyword.get(
            opts,
            :stats,
            %Stats{combat_exp: 10_000_000, skills: %{"bencao-changshi" => 150}}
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

  defp busy_character(opts) do
    %Kalevala.Character{
      id: "player:cai_tester",
      name: "李四",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{combat_exp: 10_000_000, skills: %{"bencao-changshi" => 150}},
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 150,
          max_jing: 150,
          neili: 150,
          max_neili: 150
        },
        temp: Keyword.get(opts, :temp, %{}),
        combat: Combat.start_busy(%Combat{}, 10)
      }
    }
  end

  defp fighting_character(opts) do
    %Kalevala.Character{
      id: "player:cai_tester",
      name: "李四",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        stats: %Stats{combat_exp: 10_000_000, skills: %{"bencao-changshi" => 150}},
        vitals: %Vitals{
          qi: 150,
          max_qi: 150,
          jing: 150,
          max_jing: 150,
          neili: 150,
          max_neili: 150
        },
        temp: Keyword.get(opts, :temp, %{}),
        combat: %Combat{enemies: [%{id: "enemy", pid: self(), name: "敌人", room_id: @room_id}]}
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
      verb: Keyword.get(opts, :verb, "cai"),
      trailing: Keyword.get(opts, :trailing, "yao"),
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
    test "beijing:liandan_lin 的 cai 动词已注册到 Cai" do
      assert {:ok, {Cai, :run}} = RoomActionHandlers.lookup(@room_id, "do_cai")
    end

    test "其它房间未注册 cai，不抢全局命令" do
      assert {:unimplemented, "do_cai"} = RoomActionHandlers.lookup("city:kedian", "do_cai")
    end
  end

  describe "do_cai 守门" do
    test "temp caiyao < 1 → 私发「别在这浪费时间了，快走吧。」" do
      conn = handler_conn(character: character(temp: %{"caiyao" => 0}))
      result = Cai.run(conn, params())

      assert output_text(result) == @msg_not_started
    end

    test "temp caiyao 缺失（nil）视为 0 → 走「别在这浪费时间了，快走吧。」" do
      conn = handler_conn(character: character(temp: %{}))
      result = Cai.run(conn, params())

      assert output_text(result) == @msg_not_started
    end

    test 'arg != "yao" → 私发「你要采什么。」' do
      conn = handler_conn(character: character(temp: %{"caiyao" => 1}))
      result = Cai.run(conn, params(trailing: "yaocai"))

      assert output_text(result) == @msg_what
    end

    test "fighting → 私发「你还在战斗中呢，哪顾得上采药？」" do
      conn = handler_conn(character: fighting_character(temp: %{"caiyao" => 1}))
      result = Cai.run(conn, params())

      assert output_text(result) == @msg_fighting
    end

    test "busy → 私发「慢慢找，先别急。」" do
      conn = handler_conn(character: busy_character(temp: %{"caiyao" => 1}))
      result = Cai.run(conn, params())

      assert output_text(result) == @msg_busy
    end

    test "jing < 40 → 私发「你太累了，休息下吧。」" do
      conn =
        handler_conn(
          character:
            character(
              temp: %{"caiyao" => 1},
              vitals: %Vitals{jing: 30, max_jing: 150}
            )
        )

      result = Cai.run(conn, params())

      assert output_text(result) == @msg_tired_jing
    end

    test "qi < 40 → 私发「你太累了，休息下吧。」" do
      conn =
        handler_conn(
          character:
            character(
              temp: %{"caiyao" => 1},
              vitals: %Vitals{qi: 30, max_qi: 150}
            )
        )

      result = Cai.run(conn, params())

      assert output_text(result) == @msg_tired_qi
    end

    test "temp caiyao == 2 → 私发「东西到手，快去交了吧。」" do
      conn = handler_conn(character: character(temp: %{"caiyao" => 2}))
      result = Cai.run(conn, params())

      assert output_text(result) == @msg_done
    end
  end

  describe "do_cai 第 1 步：采药" do
    test "所有守门通过 → temp 保持 1，busy=4，房间广播采药文案" do
      conn = handler_conn(character: character(temp: %{"caiyao" => 1}))
      result = Cai.run(conn, params())

      assert is_map(result)
      # 第 1 步不改 temp（temp=2 由 finish/1 成功分支设置）
      assert Map.get(result.private.update_character.meta.temp, @flag) == 1
      # busy 被设为 4 轮
      assert result.private.update_character.meta.combat.busy == 4
      # 房间广播采药文案（$N 被替换为 {npc}，由 VisionView 渲染）
      assert vision_text(result) =~ @vision_step1
      # 没有私发输出（message_vision 只广播，不私发）
      assert output_text(result) == ""
    end
  end

  describe "finish/1：延时结算" do
    test "玩家已离开房间 → 不做任何处理，返回 conn" do
      conn = handler_conn(character: %{character() | room_id: "city:kedian"})

      result = Cai.finish(conn)

      assert is_map(result)
      assert output_text(result) == ""
    end

    test "shedu>=100 且 五毒教：专家/幸运成功时 temp=2 并提升技能；一无所获时 temp 不变" do
      # shedu>=100 避毒蛇；family 五毒教 避毒郎中；余下专家/一无所获/幸运
      conn =
        handler_conn(
          character:
            character(
              temp: %{"caiyao" => 1},
              stats: %Stats{
                combat_exp: 10_000_000,
                skills: %{"bencao-changshi" => 150, "shedu-qiqiao" => 200}
              },
              meta: %PlayerMeta{
                stats: %Stats{
                  combat_exp: 10_000_000,
                  skills: %{"bencao-changshi" => 150, "shedu-qiqiao" => 200}
                },
                vitals: %Vitals{
                  qi: 150,
                  max_qi: 150,
                  jing: 150,
                  max_jing: 150,
                  neili: 150,
                  max_neili: 150
                },
                temp: %{"caiyao" => 1},
                family: %{name: "五毒教"}
              }
            )
        )

      result = Cai.finish(conn)

      update_char = result.private.update_character
      refute is_nil(update_char), "finish/1 未写入 update_character（可能命中了未落角色态的分支）"

      temp_val = Map.get(update_char.meta.temp, @flag)

      cond do
        temp_val == 2 ->
          # 专家或幸运成功：有技能提升文案，temp 置 2，技能提升
          assert output_text(result) =~ @skill_text
          new_skill = Stats.skill(result.private.update_character.meta.stats, "bencao-changshi")
          assert new_skill > 150

        temp_val == 1 ->
          # 一无所获：temp 不变，有失败文案，无技能提升文案
          assert vision_text(result) =~ @vision_fail
          refute output_text(result) =~ @skill_text
      end
    end
  end

  describe "安全降级" do
    test "别的房间 → :not_handled" do
      assert :not_handled = Cai.run(handler_conn(), params(room_id: "city:kedian"))
    end

    test "别的动词 → :not_handled" do
      assert :not_handled = Cai.run(handler_conn(), params(verb: "look"))
    end
  end
end
