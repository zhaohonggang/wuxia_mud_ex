defmodule Kantele.NPC.WulaodaInquiriesTest do
  @moduledoc """
  A-5-i 定向测试：乌老大 `ask_skill()` / `ask_dao()` 及单件宝刀持有者分支。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.NPC.MeInquiries
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.SingletonItems

  @room "test:a5i_wulaoda"
  @dao "clone_lib:xiangludao"
  @yu_ping "lingjiu:yuping"
  @yu_ping_gate "pk:wulaoda/yuping_count"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-a5i-wu"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: @room,
      inventory: [],
      meta: %PlayerMeta{
        stats: %Stats{
          int: 30,
          combat_exp: 1_000_000,
          gongxian: Keyword.get(opts, :gongxian, 300),
          skills: Keyword.get(opts, :skills, %{}),
          performs: MapSet.new(Keyword.get(opts, :performs, []))
        },
        vitals: %Vitals{max_neili: 1200},
        family: Keyword.get(opts, :family),
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  defp npc do
    %Kalevala.Character{
      id: "npc-a5i-wu",
      name: "乌老大",
      room_id: @room,
      meta: %Kantele.Character.NonPlayerMeta{}
    }
  end

  defp lingjiu(opts \\ []),
    do: %{name: "灵鹫宫", master_id: Keyword.get(opts, :master_id, "xuzhu zi")}

  setup_all do
    for id <- [@dao, @yu_ping] do
      case Enum.find(Kantele.World.TestWorld.load().items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(item.id, item)
      end
    end

    case Communication.register("rooms:#{@room}", Kantele.RoomChannel, room_id: @room) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok
  end

  setup do
    :ok = SingletonItems.reset()

    opts = [character: %Kalevala.Character{id: "sub-a5i-wu", room_id: @room}]
    :ok = Communication.subscribe("rooms:#{@room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{@room}", opts) end)
    :ok
  end

  defp assert_private(text) do
    assert_receive {:room_message, msg}
    assert String.contains?(msg, text)
  end

  describe "ask_skill 门序" do
    test "已学会 / 非本派 / 未练碧烟刀法" do
      assert {:error, "我已经说得够多了，别跟我纠缠不休。"} =
               MeInquiries.execute(
                 asker(marks: %{"can_perform/biyan-dao/luo" => 1}),
                 npc(),
                 "瀑落九霄"
               )

      assert {:error, "哼！不知阁下这话是什么意思？"} = MeInquiries.execute(asker(), npc(), "瀑落九霄")

      assert {:error, "你碧烟刀法都未曾练过，还谈什么绝招。"} =
               MeInquiries.execute(asker(family: lingjiu()), npc(), "瀑落九霄")
    end

    test "贡献 / 内功 / 内力 / 刀法四级门" do
      skills = %{"biyan-dao" => 80, "force" => 120}

      assert {:error, "主公有令，不得传功给无功劳的弟子。"} =
               MeInquiries.execute(
                 asker(family: lingjiu(), gongxian: 249, skills: skills),
                 npc(),
                 "瀑落九霄"
               )

      assert {:error, "你的内功练成这样，还练什么刀法！"} =
               MeInquiries.execute(
                 asker(family: lingjiu(), skills: %{"biyan-dao" => 80, "force" => 119}),
                 npc(),
                 "瀑落九霄"
               )

      low_neili = asker(family: lingjiu(), skills: skills)
      low_neili = %{low_neili | meta: %{low_neili.meta | vitals: %Vitals{max_neili: 999}}}

      assert {:error, "你的内力弱成这样，还练什么刀法！"} = MeInquiries.execute(low_neili, npc(), "瀑落九霄")

      assert {:error, "你的碧烟刀法火候还差得远，再回去练练！"} =
               MeInquiries.execute(
                 asker(family: lingjiu(), skills: %{"biyan-dao" => 79, "force" => 120}),
                 npc(),
                 "瀑落九霄"
               )
    end

    test "成功：广播演出、学绝招、三项技能 +1、灵鹫宫扣 250 贡献" do
      skills = %{"biyan-dao" => 80, "force" => 120, "blade" => 80}

      assert {:ok, :silent, character} =
               MeInquiries.execute(
                 asker(family: lingjiu(), skills: skills),
                 npc(),
                 "瀑落九霄"
               )

      assert Stats.perform_known?(character.meta.stats, "biyan-dao/luo")
      assert character.meta.marks["can_perform/biyan-dao/luo"] == 1
      assert character.meta.stats.gongxian == 50
      assert Stats.skill(character.meta.stats, "blade") == 81
      assert Stats.skill(character.meta.stats, "biyan-dao") == 81
      assert Stats.skill(character.meta.stats, "martial-cognize") == 1

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "似乎是一种颇为神妙的刀诀")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "就是这般，你自己练去吧")
      assert_private("你学会了「瀑落九霄」")
    end
  end

  describe "ask_dao" do
    test "门派 / 师父 / 刀法三级门" do
      assert {:error, "哪里来的臭贼？居然敢打俺宝刀的主意！"} = MeInquiries.execute(asker(), npc(), "绿波香露刀")

      assert {:error, "我的宝刀可不是任何人都能用的，要用找你师父来拿。"} =
               MeInquiries.execute(asker(family: lingjiu(master_id: "other")), npc(), "绿波香露刀")

      assert {:error, "你还是先跟我学点刀法吧。"} =
               MeInquiries.execute(
                 asker(family: lingjiu(), skills: %{"biyan-dao" => 99}),
                 npc(),
                 "绿波香露刀"
               )
    end

    test "首次发放：宝刀 + 一次性解药 + 持有者转移" do
      player = asker(family: lingjiu(), skills: %{"biyan-dao" => 100})

      assert {:ok, :silent, character} = MeInquiries.execute(player, npc(), "绿波香露刀")

      item_ids = Enum.map(character.inventory, & &1.item_id)
      assert @dao in item_ids
      assert @yu_ping in item_ids
      assert SingletonItems.taken?(@dao)
      assert SingletonItems.taken?(@yu_ping_gate)
      assert %{kind: :character, id: "player-a5i-wu"} = SingletonItems.owner(@dao)

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "我这宝刀你就拿去用吧")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "这瓶解药你也拿着")
    end

    test "同一玩家再问：宝刀就在你手里" do
      player = asker(family: lingjiu(), skills: %{"biyan-dao" => 100})
      {:ok, :silent, character} = MeInquiries.execute(player, npc(), "绿波香露刀")

      assert {:error, msg} = MeInquiries.execute(character, npc(), "绿波香露刀")
      assert msg == "我的宝刀不就是你拿着在用吗？"
    end

    test "解药只发一次" do
      first = asker(id: "first", family: lingjiu(), skills: %{"biyan-dao" => 100})
      second = asker(id: "second", family: lingjiu(), skills: %{"biyan-dao" => 100})

      assert {:ok, :silent, _} = MeInquiries.execute(first, npc(), "绿波香露刀")

      # 手动把宝刀交回乌老大，模拟第二个玩家来取（LPC 单件不可回池，这里只测解药计数）。
      SingletonItems.transfer(@dao, %{kind: :npc, id: "npc-a5i-wu", name: "乌老大"})

      assert {:ok, :silent, character} = MeInquiries.execute(second, npc(), "绿波香露刀")
      refute @yu_ping in Enum.map(character.inventory, & &1.item_id)
    end

    test "宝刀在碧刀门 / 灵鹫宫 / 外人手中的三种回话" do
      player = asker(family: lingjiu(), skills: %{"biyan-dao" => 100})

      SingletonItems.transfer(@dao, %{
        kind: :character,
        id: "other-1",
        name: "徒弟甲",
        family: "碧刀门"
      })

      assert {:error, "我的宝刀现在是我徒弟徒弟甲在用，你要用就去找他吧。"} = MeInquiries.execute(player, npc(), "绿波香露刀")

      SingletonItems.transfer(@dao, %{
        kind: :character,
        id: "other-2",
        name: "宫中弟子",
        family: "灵鹫宫"
      })

      assert {:error, "我的宝刀被你们灵鹫宫的宫中弟子取去了，你要用就去找他吧。"} =
               MeInquiries.execute(player, npc(), "绿波香露刀")

      SingletonItems.transfer(@dao, %{kind: :character, id: "other-3", name: "路人", family: "少林派"})

      assert {:error, "我的宝刀现在落到了路人手中，你去找他吧！"} = MeInquiries.execute(player, npc(), "绿波香露刀")

      SingletonItems.transfer(@dao, %{kind: :object, name: "某物"})
      assert {:error, "你来晚了一步，我的宝刀已经让别人取去了。"} = MeInquiries.execute(player, npc(), "绿波香露刀")
    end
  end
end
