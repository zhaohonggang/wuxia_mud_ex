defmodule Kantele.World.WuduOwnerStateTest do
  @moduledoc """
  GAP #977：五毒教武器/毒经的「谁持有该唯一物 → 各自文案」状态机。
  
  LPC 五处 `environment(ob)` 持有者遍历（逐条对照）：
  
  - `hetieshou.c:250-274` `ask_gou`   金蜈钩
  - `hetieshou.c:323-347` `ask_suo`   软红蛛索
  - `hetieshou.c:393-417` `ask_she`   含沙射影
  - `hetieshou.c:684-708` `ask_jing`  毒经下篇
  - `qiyunao.c:320-350`   `ask_me`    毒经中篇
  
  外加两条 LPC 副作用：
  
  - `ask_gou` / `ask_suo` 发完兵器后 `new("clone/weapon/changbian")` 自补长鞭
    （`replenish_item`）；
  - `ask_she` 发完 `command("whisper <id> ...")`（`whisper`）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.GiveItem
  alias Kantele.World.Items
  alias Kantele.World.Loader
  alias Kantele.World.SingletonItems

  @items [
    "clone_lib:jinwugou",
    "clone_lib:zhusuo",
    "clone_lib:sheying",
    "clone_lib:changbian",
    "wudu:dujing2",
    "wudu:dujing3"
  ]

  setup_all do
    world = Kantele.World.TestWorld.load()

    case Items.start_link(name: Items) do
      {:ok, _pid} -> :ok
      {:error, {:already_started, _pid}} -> :ok
    end

    for id <- @items do
      item = Enum.find(world.items, &(&1.id == id)) || raise("#{id} not found")
      Items.put(id, item)
    end

    hetieshou = Enum.find(world.characters, &(&1.name == "何铁手")) || raise("何铁手 not found")
    qiyunao = Enum.find(world.characters, &(&1.name == "齐云敖")) || raise("齐云敖 not found")

    %{hetieshou: hetieshou, qiyunao: qiyunao, world: world}
  end

  setup do
    SingletonItems.init()
    SingletonItems.reset()
    :ok
  end

  # ---- 夹具 ----

  defp conn(opts \\ []) do
    stats = %Stats{
      combat_exp: Keyword.get(opts, :combat_exp, 1_000_000),
      shen: Keyword.get(opts, :shen, -100_000),
      skills:
        Keyword.get(opts, :skills, %{
          "jinwu-goufa" => 200,
          "ruanhong-zhusuo" => 200,
          "hansha-sheying" => 200
        })
    }

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: stats,
      family: %{
        name: Keyword.get(opts, :family, "五毒教"),
        master_id: Keyword.get(opts, :master_id, "wudu_hetieshou")
      }
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "wudu:huating1",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp data(opts \\ []) do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: Keyword.get(opts, :npc_id, "wudu_hetieshou"),
      npc_name: Keyword.get(opts, :npc_name, "何铁手"),
      npc_pid: self(),
      npc_room_id: "wudu:huating1",
      owner: Keyword.get(opts, :owner)
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  # ---- UCL ----

  describe "UCL 持有者状态机配置" do
    test "何铁手 金蜈钩：四分支文案 + is_good + changbian 自补", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]

      assert cfg["owner_check"] in [true, "true"]
      assert cfg["singleton"] in [true, "true"]
      assert cfg["owner_item_label"] == "金蜈钩"
      assert cfg["owner_self_deny"] == "嗯？金蜈钩现在不是你拿着在用吗？"
      assert cfg["owner_lost_deny"] == "你来晚了一步，我已经把金蜈钩借给你同门师兄弟用去了。"
      assert cfg["owner_sect_deny"] == "金蜈钩现在暂时是你同门师兄弟{name}在用，你要用就去找他吧。"
      assert cfg["owner_outsider_deny"] == "本门的金蜈钩现在落在{name}手中，你去把它抢回来吧！"

      assert cfg["good_family_deny"] =~ "居然还有脸问我要金钩"
      assert cfg["good_other_deny"] =~ "居然敢在我面前打听这个"
      assert cfg["replenish_item"] == "clone_lib:changbian"
    end

    test "何铁手 软红蛛索：四分支文案 + is_good + changbian 自补", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["软红蛛索"]

      assert cfg["owner_item_label"] == "软红蛛索"
      assert cfg["owner_self_deny"] == "嗯？软红蛛索现在不是你拿着在用吗？"
      assert cfg["owner_lost_deny"] == "你来晚了一步，我已经把软红蛛索借给你同门师兄弟用去了。"
      assert cfg["owner_sect_deny"] =~ "软红蛛索现在暂时是你同门师兄弟{name}在用"
      assert cfg["owner_outsider_deny"] =~ "本门的软红蛛索现在落在{name}手中"
      assert cfg["good_family_deny"] =~ "居然还有脸问我要软红蛛索"
      assert cfg["replenish_item"] == "clone_lib:changbian"
    end

    test "何铁手 含沙射影：四分支文案 + is_good + whisper（无 changbian）", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["含沙射影"]

      assert cfg["owner_item_label"] == "含沙射影"
      assert cfg["owner_self_deny"] == "嗯？含沙射影现在不是你拿着在用吗？"
      assert cfg["owner_lost_deny"] == "含沙射影现在不在我这里。"
      assert cfg["owner_sect_deny"] == "含沙射影现在暂时是你同门{name}在用，你要用就去找他吧。"
      assert cfg["owner_outsider_deny"] == "我的含沙射影现在落在{name}手中，你去把它抢回来吧！"
      assert cfg["good_family_deny"] =~ "居然还有脸问我要含沙射影"
      assert cfg["whisper"] =~ "毒针用完了"
      refute Map.has_key?(cfg, "replenish_item")
    end

    test "何铁手 毒经下篇两键：四分支文案（毒经下篇/下篇同源）", %{hetieshou: npc} do
      for key <- ["毒经下篇", "下篇"] do
        cfg = npc.meta.inquiries[key]

        assert cfg["owner_item_label"] == "毒经下篇"
        assert cfg["owner_self_deny"] == "不就是你拿着么？怎么反倒问我来了？"
        assert cfg["owner_lost_deny"] == "…嗯…毒经下篇现在不在我手里。"
        assert cfg["owner_sect_deny"] == "毒经现在是你同门{name}在看，去找他吧。"
        assert cfg["owner_outsider_deny"] == "我教的毒经现落在{name}的手中，你去把它夺回来吧！"
      end
    end

    test "齐云敖 毒经中篇两键：四分支文案", %{qiyunao: npc} do
      for key <- ["毒经中篇", "中篇"] do
        cfg = npc.meta.inquiries[key]

        assert cfg["owner_check"] in [true, "true"]
        assert cfg["owner_item_label"] == "毒经中篇"
        assert cfg["owner_lost_deny"] == "…嗯…毒经中篇现在不在我手里。"
        assert cfg["owner_sect_deny"] == "毒经现在是你同门{name}在看，去找他吧。"
        assert cfg["owner_outsider_deny"] == "我教的毒经现落在{name}的手中，你去把它夺回来吧！"
      end
    end

    test "何铁手 carry：软红蛛索 → 金蜈钩 → 长鞭 三段链 + 含沙射影", %{hetieshou: npc} do
      zhusuo = Enum.find(npc.meta.carry, &is_map/1)

      assert zhusuo.id == "clone_lib:zhusuo"
      assert zhusuo.singleton == true

      jinwugou = zhusuo.fallback
      assert is_map(jinwugou)
      assert jinwugou.id == "clone_lib:jinwugou"
      assert jinwugou.singleton == true
      assert jinwugou.fallback == "clone_lib:changbian"

      sheying = Enum.find(npc.meta.carry, &(is_map(&1) and &1.id == "clone_lib:sheying"))
      assert sheying.singleton == true

      assert "city:moon_dress" in npc.meta.carry
    end

    test "三件兵器/暗器的 meta 与 LPC 定义对齐", %{world: world} do
      jinwugou = Enum.find(world.items, &(&1.id == "clone_lib:jinwugou"))
      assert jinwugou.meta.damage == 130
      assert jinwugou.meta.skill_type == "sword"
      assert jinwugou.meta.no_sell == 1

      zhusuo = Enum.find(world.items, &(&1.id == "clone_lib:zhusuo"))
      assert zhusuo.meta.damage == 120
      assert zhusuo.meta.skill_type == "whip"

      sheying = Enum.find(world.items, &(&1.id == "clone_lib:sheying"))
      assert sheying.meta.armor_type == "waist"
      assert sheying.meta.armor == 3
      assert sheying.meta.zhen == 10
      assert sheying.meta.no_sell =~ "何"
    end
  end

  # ---- is_good 分支 ----

  describe "is_good 前置门（message_vision，不私发）" do
    test "同门侠义 → 怒斥，且广播里的 {npc} 是何铁手而非「你」", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]
      result = GiveItem.run(conn(family: "五毒教", shen: 10_000), cfg, data())

      text = channel_texts(result)
      assert text =~ "何铁手"
      assert text =~ "居然还有脸问我要金钩"
      refute text =~ "你冷哼一声"
      # LPC return 1：不私发、不发放
      assert output_text(result) == ""
    end

    test "外人侠义 → 冷笑，文案是「你是什么人」", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["软红蛛索"]
      result = GiveItem.run(conn(family: "武当派", shen: 10_000), cfg, data())

      assert channel_texts(result) =~ "居然敢在我面前打听这个"
      assert output_text(result) == ""
    end
  end

  # ---- 持有者五分支 ----

  describe "持有者遍历文案（逐条对齐 LPC）" do
    setup %{hetieshou: npc} do
      %{cfg: npc.meta.inquiries["金蜈钩"]}
    end

    test "owner == 玩家 → 不就是你拿着在用吗", %{cfg: cfg} do
      result = GiveItem.run(conn(), cfg, data(owner: %{kind: :asker}))
      assert output_text(result) =~ "嗯？金蜈钩现在不是你拿着在用吗？"
    end

    test "owner 非角色（在房间里/背包容器）→ 已经借出去了", %{cfg: cfg} do
      result = GiveItem.run(conn(), cfg, data(owner: %{kind: :object}))
      assert output_text(result) =~ "你来晚了一步，我已经把金蜈钩借给你同门师兄弟用去了。"
    end

    test "owner 同门 → 暂时是你同门师兄弟 X 在用", %{cfg: cfg} do
      owner = %{kind: :character, name: "鲁有脚", family: "五毒教"}
      result = GiveItem.run(conn(), cfg, data(owner: owner))
      assert output_text(result) =~ "金蜈钩现在暂时是你同门师兄弟鲁有脚在用，你要用就去找他吧。"
    end

    test "owner 外人 → 落在 X 手中，你去抢回来", %{cfg: cfg} do
      owner = %{kind: :character, name: "欧阳克", family: "白驼山"}
      result = GiveItem.run(conn(), cfg, data(owner: owner))
      assert output_text(result) =~ "本门的金蜈钩现在落在欧阳克手中，你去把它抢回来吧！"
    end

    test "owner 是别的 NPC（重生换了 id）→ 借出去了", %{cfg: cfg} do
      owner = %{kind: :npc, id: "wudu_hetieshou_old", name: "何铁手"}
      result = GiveItem.run(conn(), cfg, data(owner: owner))
      assert output_text(result) =~ "你来晚了一步，我已经把金蜈钩借给你同门师兄弟用去了。"
    end

    test "owner 就是本 NPC → 正常发放", %{cfg: cfg} do
      owner = %{kind: :npc, id: "wudu_hetieshou", name: "何铁手"}
      result = GiveItem.run(conn(), cfg, data(owner: owner))

      updated = result.private.update_character || result.character
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:jinwugou"))
    end
  end

  # ---- 副作用 ----

  describe "发放后副作用" do
    test "金蜈钩发放 → NPC 自补长鞭（replenish_item）", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]
      GiveItem.run(conn(), cfg, data())

      assert_receive %Kalevala.Event{
                       topic: "npc/replenish",
                       data: %{item_id: "clone_lib:changbian"}
                     },
                     500
    end

    test "软红蛛索发放 → NPC 自补长鞭", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["软红蛛索"]
      GiveItem.run(conn(), cfg, data())

      assert_receive %Kalevala.Event{
                       topic: "npc/replenish",
                       data: %{item_id: "clone_lib:changbian"}
                     },
                     500
    end

    test "含沙射影发放 → 耳语私发（LPC command(\"whisper ...\")）", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["含沙射影"]
      result = GiveItem.run(conn(), cfg, data())

      # 私发那一句；房间第三人称「何铁手对X低声耳语。」走 Room.tell_room，
      # 需要真实房间进程才可观测（本用例只覆盖私发侧）。
      assert output_text(result) =~ "何铁手在你耳边低声说道：这含沙射影里的毒针用完了"
      assert output_text(result) =~ "可以拿(show)回来让我给你装"
    end
  end

  # ---- 单件持有者转移 ----

  describe "singleton 发放后的持有者转移（LPC ob->move(玩家)）" do
    test "单件在 NPC 身上 → 发给玩家后 owner 变成玩家", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]

      assert :ok =
               SingletonItems.claim("clone_lib:jinwugou", %{
                 kind: :npc,
                 id: "wudu_hetieshou",
                 name: "何铁手"
               })

      result = GiveItem.run(conn(), cfg, data())

      updated = result.private.update_character || result.character
      assert Enum.any?(updated.inventory, &(&1.item_id == "clone_lib:jinwugou"))

      assert %{kind: :character, id: "player:test"} = SingletonItems.owner("clone_lib:jinwugou")
    end

    test "单件已在玩家手上 → 第二次问询落到「不就是你拿着么」", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]

      SingletonItems.transfer("clone_lib:jinwugou", %{
        kind: :character,
        id: "player:test",
        name: "测试玩家",
        family: "五毒教"
      })

      # 玩家侧 owner 快照由 NPC 侧 zhihuan_owner 产出（:asker）
      result = GiveItem.run(conn(), cfg, data(owner: %{kind: :asker}))
      assert output_text(result) =~ "嗯？金蜈钩现在不是你拿着在用吗？"
    end

    test "单件被别人拿走 → claim_singleton 拒绝并给出 lost 文案", %{hetieshou: npc} do
      cfg = npc.meta.inquiries["金蜈钩"]

      SingletonItems.transfer("clone_lib:jinwugou", %{
        kind: :character,
        id: "player:other",
        name: "别的玩家",
        family: "武当派"
      })

      result = GiveItem.run(conn(), cfg, data())
      assert output_text(result) =~ "你来晚了一步"
    end
  end
end
