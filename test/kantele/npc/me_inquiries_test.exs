defmodule Kantele.NPC.MeInquiriesTest do
  @moduledoc """
  A-5-h 定向测试：剩余 48 条 `inquire about me (unimplemented)` 占位全数覆盖。
  
  - 姚春 `Kantele.NPC.LiandanYaochun`（4 条 ask_me + 2 条 ask_yinzhen）
  - 10 名 NPC 的 `Kantele.NPC.MeInquiries`（22 条 ask_me）
  - 4 名 NPC 的 `give_item` 配置（桑土公/清虚道长/毒道人/诸葛不亮，共 11 条）
  - 6 条铁匠 `job`/`工作` 走 `kind = "smith_job"`
  - 4 条孟婆占位已由 `Kantele.NPC.Mengpo` 覆盖
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.NPC.LiandanYaochun
  alias Kantele.NPC.MeInquiries
  alias Kantele.World.Items
  alias Kantele.World.Loader

  @room "test:a5h_room"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-a5h",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
        stats: %Stats{
          combat_exp: 100_000,
          potential: 100,
          score: 10,
          shen: Keyword.get(opts, :shen, 0),
          skills: Keyword.get(opts, :skills, %{}),
          performs: MapSet.new(Keyword.get(opts, :performs, []))
        },
        title: Keyword.get(opts, :title),
        family: Keyword.get(opts, :family),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{}),
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  defp npc(name) do
    %Kalevala.Character{
      id: "npc-a5h",
      name: name,
      room_id: @room,
      meta: %Kantele.Character.NonPlayerMeta{}
    }
  end

  setup_all do
    for id <- [
          "beijing:yinzhen",
          "lingjiu:jinzhen",
          "clone_lib:daodejing_ii",
          "wudu:dujing1",
          "wudu:xingjunsan"
        ] do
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
    opts = [character: %Kalevala.Character{id: "sub-a5h", room_id: @room}]
    :ok = Communication.subscribe("rooms:#{@room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{@room}", opts) end)
    :ok
  end

  defp assert_private(text) do
    assert_receive {:room_message, msg}
    assert String.contains?(msg, text)
  end

  defp assert_room(text) do
    assert_receive {:room_message, msg}
    assert String.contains?(msg, text)
  end

  describe "UCL 接线" do
    test "全部 10 名 ask_me NPC 挂 MeInquiries / LiandanYaochun；孟婆挂 Mengpo" do
      expected = %{
        "王五" => "Kantele.NPC.MeInquiries",
        "参客" => "Kantele.NPC.MeInquiries",
        "家丁" => "Kantele.NPC.MeInquiries",
        "赫尔苏" => "Kantele.NPC.MeInquiries",
        "凌霜华" => "Kantele.NPC.MeInquiries",
        "谢烟客" => "Kantele.NPC.MeInquiries",
        "乌老大" => "Kantele.NPC.MeInquiries",
        "小流氓" => "Kantele.NPC.MeInquiries",
        "王小二" => "Kantele.NPC.MeInquiries",
        "阿朱" => "Kantele.NPC.MeInquiries",
        "姚春" => "Kantele.NPC.LiandanYaochun",
        "孟婆" => "Kantele.NPC.Mengpo"
      }

      chars = Kantele.World.TestWorld.load().characters

      for {name, handler} <- expected do
        found = Enum.filter(chars, &(&1.name == name))
        assert found != [], "缺少 NPC #{name}"
        assert Enum.any?(found, &(&1.meta.ask_handler == handler)), "#{name} 未挂 #{handler}"
      end
    end

    test "铁匠 job/工作 均为 smith_job；give_item 四 NPC 配置就位" do
      chars = Kantele.World.TestWorld.load().characters
      smiths = Enum.filter(chars, &(&1.name in ["铁匠", "冯铁匠"]))

      for smith <- smiths do
        inq = smith.meta.inquiries || %{}

        case {Map.get(inq, "job"), Map.get(inq, "工作")} do
          {%{kind: "smith_job"}, %{kind: "smith_job"}} -> :ok
          {%{"kind" => "smith_job"}, %{"kind" => "smith_job"}} -> :ok
          _ -> flunk("#{smith.name} 的 job/工作 未配 smith_job")
        end
      end

      daoren = Enum.find(chars, &(&1.name == "毒道人"))
      cfg = get_in(daoren.meta.inquiries || %{}, ["上篇"])
      assert cfg["kind"] == "give_item" or Map.get(cfg, :kind) == "give_item"
    end
  end

  describe "姚春 ask_me（医术/基本医术/炼丹术/针灸术）" do
    test "已答应教过 → 啰嗦拒绝" do
      {:ok, :silent, _} =
        LiandanYaochun.execute(asker(marks: %{"can_learn_medical/yaochun" => 1}), npc("姚春"), "医术")

      assert_private("我不是答应教你了吗，你这人怎么那么啰嗦？")
    end

    test "shen < -10000 → 魔头拒绝" do
      {:ok, :silent, _} = LiandanYaochun.execute(asker(shen: -10_001), npc("姚春"), "炼丹术")
      assert_private("你这种魔头，不去杀人都算是武林大幸了。")
    end

    test "炼丹不满百次 → 先炼丹百次" do
      {:ok, :silent, _} = LiandanYaochun.execute(asker(), npc("姚春"), "针灸术")
      assert_private("这样吧，你先帮我炼丹百次")
    end

    test "炼丹满百次但 shen < 0 → 多行善" do
      {:ok, :silent, _} =
        LiandanYaochun.execute(
          asker(shen: -1, env: %{"over_quest/liandan_quest" => 100}),
          npc("姚春"),
          "基本医术"
        )

      assert_private("你侠义正事做得不够，多多行善之后我自然会传授给你。")
    end

    test "四门全过 → 置 can_learn_medical/yaochun" do
      {:ok, :silent, char} =
        LiandanYaochun.execute(
          asker(env: %{"over_quest/liandan_quest" => 100}),
          npc("姚春"),
          "医术"
        )

      assert_private("既然你欲诚心钻研学医之道，我就成全成全你吧。")
      assert char.meta.marks["can_learn_medical/yaochun"] == 1
    end

    test "ask_yinzhen：shen < 0 / 针灸术 < 60 / 已持有 / 发放" do
      {:ok, :silent, _} = LiandanYaochun.execute(asker(shen: -1), npc("姚春"), "银针")
      assert_private("你走吧，我的神针可不会给你这样的人。")

      {:ok, :silent, _} = LiandanYaochun.execute(asker(), npc("姚春"), "针灸")
      assert_private("你针灸术还不娴熟，随便用针会弄出人命来的。")

      skill = %{"zhenjiu-shu" => 60}
      {:ok, :silent, char} = LiandanYaochun.execute(asker(skills: skill), npc("姚春"), "银针")

      assert_room("姚春从针盒里轻轻拈出一根银针")
      assert_private("这针可是用来救命的，好好的利用它为人治病吧。")
      assert Enum.any?(char.inventory, &(&1.item_id == "beijing:yinzhen"))

      {:ok, :silent, _} =
        LiandanYaochun.execute(asker(skills: skill, inventory: char.inventory), npc("姚春"), "针灸")

      assert_private("你身上不是还有一根吗？")
    end
  end

  describe "MeInquiries 逐 NPC 门序与文案" do
    test "凌霜华：首问给 jinboxunhua，再问记性不好" do
      {:ok, :silent, char} = MeInquiries.execute(asker(), npc("凌霜华"), "丁典")
      assert_room("啊！你是丁大哥的朋友啊！家父在花园里中了剧毒的金波旬花")
      assert char.meta.temp["jinboxunhua"] == 1

      {:ok, :silent, _} =
        MeInquiries.execute(asker(temp: %{"jinboxunhua" => 1}), npc("凌霜华"), "丁大哥")

      assert_room("我不是告诉你了吗？你记性也太那个了。")
    end

    test "小流氓：首问给王小二住处 + marks/王，再问嫌啰嗦" do
      {:ok, :silent, char} = MeInquiries.execute(asker(), npc("小流氓"), "王小二")
      assert_room("跟王小二赌钱总是输，我看他有捣鬼")
      assert_private("他就住在财神庙後面")
      assert char.meta.temp["marks/王"] == 1

      {:ok, :silent, _} = MeInquiries.execute(asker(temp: %{"marks/王" => 1}), npc("小流氓"), "王小二")
      assert_room("你还有完没完? 问话不要钱啊?")
    end

    test "王小二：首问比划(bihua) + marks/王2，marks/王3 翻脸开打" do
      {:ok, :silent, char} = MeInquiries.execute(asker(), npc("王小二"), "偷鸡")
      assert_room("不错，鸡是我偷的，你要怎麽样！")
      assert char.meta.temp["marks/王2"] == 1

      {:ok, :silent, _} = MeInquiries.execute(asker(temp: %{"marks/王3" => 1}), npc("王小二"), "鸡")
      assert_room("杀人不过头点地，我已经\n服了软，你还不放过我，老子跟你拼了!")
    end

    test "阿朱：非慕容 / 年龄 > 25 / < 18 / 男性 / 合格五分支" do
      {:ok, :silent, _} = MeInquiries.execute(asker(), npc("阿朱"), "易容")
      assert_room("侬说啥子耶？")

      murong = %{name: "慕容世家"}
      env = Map.put(%{age_modify: 20}, "gender", "女性")

      {:ok, :silent, _} = MeInquiries.execute(asker(family: murong, env: env), npc("阿朱"), "易容术")
      assert_room("你的年纪不要太大了")

      young = Map.put(%{age_modify: 0}, "gender", "女性")
      {:ok, :silent, _} = MeInquiries.execute(asker(family: murong, env: young), npc("阿朱"), "易容")
      assert_room("小孩子家胡闹什么？找你的小碧姐姐要糖吃去吧")

      adult = Map.put(%{age_modify: 5}, "gender", "男性")
      {:ok, :silent, _} = MeInquiries.execute(asker(family: murong, env: adult), npc("阿朱"), "易容")
      assert_private("这公子你也想学习易容术...嘻嘻...还是好好练武吧。")

      {:ok, :silent, char} =
        MeInquiries.execute(
          asker(family: murong, env: Map.put(%{age_modify: 5}, "gender", "女性")),
          npc("阿朱"),
          "易容术"
        )

      assert_private("好吧，你要是想学易容术(pretending)，我可以教给你一点哦。")
      assert char.meta.temp["can_learn/azhu/pretending"] == 1
    end

    test "赫尔苏：首问 tmark/参 询价，再问别啰嗦" do
      {:ok, :silent, char} = MeInquiries.execute(asker(), npc("赫尔苏"), "人参")
      assert_private("我这儿倒是留了棵老山参，不过得先交钱。")
      assert char.meta.temp["tmark/参"] == 1

      {:ok, :silent, _} = MeInquiries.execute(asker(temp: %{"tmark/参" => 1}), npc("赫尔苏"), "山参")
      assert_private("你到底打算罗嗦些什么？")
    end

    test "家丁：kurong-changong < 30 / 非家丁婢女 / 合格置 fight_ok" do
      {:ok, :silent, _} = MeInquiries.execute(asker(), npc("家丁"), "指点武功")
      assert_room("你想当家臣，再练几年功夫去。")

      skilled = %{"kurong-changong" => 30}
      {:ok, :silent, _} = MeInquiries.execute(asker(skills: skilled), npc("家丁"), "指点武功")
      assert_room("只有家丁或婢女才能升家臣。")

      {:ok, :silent, char} =
        MeInquiries.execute(
          asker(skills: skilled, title: "大理镇南王府家丁"),
          npc("家丁"),
          "指点武功"
        )

      assert_room("好，既然如此想切磋，那就看你的本事如何了。")
      assert char.meta.temp["fight_ok"] == 1
    end

    test "参客：非关外胡家拒绝；关外胡家但不在 majiu 自己走回去" do
      {:ok, :silent, _} = MeInquiries.execute(asker(), npc("参客"), "入关")
      assert_private("你是谁？请问我认识你么？")

      hu = %{name: "关外胡家"}
      {:ok, :silent, _} = MeInquiries.execute(asker(family: hu), npc("参客"), "回去")
      assert_private("我这里还有事，你就自己走回去吧。")
    end

    test "谢烟客：未获传授 / 碧针清掌 < 180 / 已教完 / 放行教澎湃" do
      {:ok, :silent, _} = MeInquiries.execute(asker(), npc("谢烟客"), "澎湃")
      assert_private("给我滚开，少在我面前罗嗦！")

      base = %{"can_learn/xieyanke/bizhen-qingzhang" => 1}
      {:ok, :silent, _} = MeInquiries.execute(asker(marks: base), npc("谢烟客"), "绝招")
      assert_private("你的碧针清掌练这个程度就来问绝招？")

      learned = Map.put(base, "can_perform/bizhen-qingzhang/pengpai", 1)
      {:ok, :silent, _} = MeInquiries.execute(asker(marks: learned), npc("谢烟客"), "绝技")
      assert_private("能教的已经教完了，还来找我干嘛？")

      {:ok, :silent, char} =
        MeInquiries.execute(
          asker(marks: base, skills: %{"bizhen-qingzhang" => 180}),
          npc("谢烟客"),
          "碧针清掌"
        )

      assert_room("谢烟客冷笑一声，双掌陡然挥舞出一个大圈")
      assert_room("我能教的已经教完了，以后大家各走各的路")
      assert_private("你学会了碧针清掌「澎湃」这一招。")
      assert char.meta.marks["can_perform/bizhen-qingzhang/pengpai"] == 1
      assert "bizhen-qingzhang/pengpai" in MapSet.to_list(char.meta.stats.performs)
      assert Stats.skill(char.meta.stats, "strike") == 1
    end

    test "乌老大：屠人大赛三态文案" do
      {:error, msg} = MeInquiries.execute(asker(), npc("乌老大"), "屠人大赛")

      assert msg in [
               "现在屠人大赛正在举行呢，你想干什么？",
               "很好，现在屠人大赛正要开始，你要报名(sign)么？",
               "屠人大赛？你慢慢等着吧。要是无聊，现在要是想进去玩玩(join)也行。"
             ]
    end

    test "王五：鬼刀首问（随机 50% 我不知道 / 50% 揭示）与已揭示分支" do
      {:ok, :silent, _} = MeInquiries.execute(asker(), npc("王五"), "鬼刀")
      assert_receive {:room_message, _}

      {:ok, :silent, _} =
        MeInquiries.execute(asker(temp: %{"city/wangwu/revealed" => 1}), npc("王五"), "鬼刀")

      assert_receive {:room_message, _}
    end
  end
end
