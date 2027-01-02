defmodule Kantele.Character.Mao18DuanjueTest do
  @moduledoc """
  A-5-g 定向测试：茅十八 `ask_skill1()`「断字诀」五道门 + 演出链
  （对应 LPC `d/city/npc/mao18.c:129-166`）。
  
  同时验证 `clone_lib:wudu_qiyunao` 旧转换器副本已同步正本 inquiries
  （3 个 skill + 2 个 me 占位清除）。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.SectMaster
  alias Kantele.World.Loader

  @npc_name "茅十八"
  @room "city:mao18_room"
  @perform_id "wuhu-duanmendao/duan"

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player-mao18",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      attributes: %{},
      inventory: [],
      meta: %Kantele.Character.PlayerMeta{
        vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
        stats: %Stats{
          str: 20,
          dex: 20,
          con: 20,
          int: 20,
          combat_exp: 100_000,
          potential: 100,
          score: Keyword.get(opts, :score, 10),
          skills: %{
            "force" => Keyword.get(opts, :force, 100),
            "wuhu-duanmendao" => Keyword.get(opts, :wuhu, 60)
          },
          performs: MapSet.new(Keyword.get(opts, :performs, [])),
          gongxian: 0
        }
      }
    }
  end

  setup_all do
    case Communication.register("rooms:#{@room}", Kantele.RoomChannel, room_id: @room) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok
  end

  defp config do
    character =
      Kantele.World.TestWorld.load().characters
      |> Enum.find(&(&1.name == @npc_name))

    assert character
    get_in(character.meta.inquiries || %{}, ["断字诀"])
  end

  describe "UCL 配置" do
    test "断字诀 走 sect_master_grant + lpc_mao18 门序" do
      config = config()
      assert Map.get(config, "kind") == "sect_master_grant"
      assert Map.get(config, "gate_order") == "lpc_mao18"
      assert Map.get(config, "perform_id") == @perform_id
      assert Map.get(config, "max_score") == 500_000
      assert Map.get(config, "npc_say") == "招式便是如此，你自己下去练吧。"
    end

    test "clone_lib 跨区齐云敖副本 inquiries 已同步正本，无 skill/me 占位" do
      characters = Kantele.World.TestWorld.load().characters
      qiyunaos = Enum.filter(characters, &(&1.name == "齐云敖"))
      assert qiyunaos != []

      for npc <- qiyunaos do
        inquiries = npc.meta.inquiries || %{}
        assert is_map(inquiries)
        assert Map.has_key?(inquiries, "腾蛇诀")
        assert Map.has_key?(inquiries, "毒蟾掌")
        assert Map.has_key?(inquiries, "夺命连环")

        for {key, value} <- inquiries do
          refute is_binary(value) and String.contains?(value, "unimplemented"),
                 "#{npc.id} 的 #{key} 仍是占位"
        end
      end
    end
  end

  describe "lpc_mao18 五道门（LPC 原序）" do
    test "已会断字诀 → 不重复教" do
      assert {:error, "这一招我不是已经教过你了吗？\n"} =
               SectMaster.inquiry_grant(player(performs: [@perform_id]).meta.stats, %{}, config())
    end

    test "未学五虎断门刀 → 拒绝" do
      assert {:error, "你连五虎断门刀都没学，还谈什么绝招可言？\n"} =
               SectMaster.inquiry_grant(player(wuhu: 0).meta.stats, %{}, config())
    end

    test "score > 500000 → 成名大侠拒绝" do
      assert {:error, "你已是成名大侠，就算学会这招又有什么用？\n"} =
               SectMaster.inquiry_grant(player(score: 500_001).meta.stats, %{}, config())
    end

    test "score == 500000 仍可通过" do
      assert {:ok, @perform_id, 0} =
               SectMaster.inquiry_grant(player(score: 500_000).meta.stats, %{}, config())
    end

    test "force < 100 → 内功不足" do
      assert {:error, "你的内功火候尚需提高，练好了再来找我吧。\n"} =
               SectMaster.inquiry_grant(player(force: 99).meta.stats, %{}, config())
    end

    test "五虎断门刀 < 60 → 火候不到家" do
      assert {:error, "你的五虎断门刀还练得不到家，自己下去练练再来吧！\n"} =
               SectMaster.inquiry_grant(player(wuhu: 59).meta.stats, %{}, config())
    end

    test "五门全过 → 学会断字诀，无贡献消耗" do
      assert {:ok, @perform_id, 0} = SectMaster.inquiry_grant(player().meta.stats, %{}, config())
    end
  end
end
