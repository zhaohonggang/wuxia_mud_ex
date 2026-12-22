defmodule Kantele.NPC.MeInquiries do
  @moduledoc """
  A-5-h 剩余 `ask_me()` 问询处理器（10 名 NPC / 22 条转换器占位）。

  按 `{NPC 名, 关键词}` 分派，逐字对齐 LPC 原序门控与文案：

  | NPC | 关键词 | LPC 源 |
  |---|---|---|
  | 王五 | 鬼刀 | `d/city/npc/guidao.c::ask_me` |
  | 参客 | 入关 / 回去 | `d/guanwai/npc/shenke.c::ask_me` |
  | 家丁 | 指点武功 | `d/dali/npc/jiading.c::ask_me` |
  | 赫尔苏 | 人参 / 山参 | `d/guanwai/npc/heersu.c::ask_me` |
  | 凌霜华 | 丁典 / 丁大哥 | `d/jingzhou/npc/shuanghua.c::ask_me` |
  | 谢烟客 | 澎湃 / 碧针清掌 / 绝技 / 绝招 | `d/motianya/npc/xieyan.c::ask_me` |
  | 乌老大 | 屠人大赛 / 屠人比赛 / 屠人赛 | `d/pk/npc/wu.c::ask_me` |
  | 乌老大 | 瀑落九霄 | `d/pk/npc/wu.c::ask_skill` |
  | 乌老大 | 绿波香露刀 | `d/pk/npc/wu.c::ask_dao` |
  | 小流氓 | 王小二 | `d/village/npc/punk.c::ask_me` |
  | 王小二 | 偷鸡 / 鸡 | `d/village/npc/wang.c::ask_me` |
  | 阿朱 | 易容 / 易容术 | `d/yanziwu/npc/azhu.c::ask_me` |

  LPC 的 `command("say …")` 走房间广播（`Room.tell_room`），
  `write` / `tell_object` / `return` 字符串走私发（`send(pid, {:room_message, text})`）。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Age
  alias Kantele.Character.Family
  alias Kantele.Character.LearnGate
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room
  alias Kantele.World.SingletonItems

  @cyn "\e[36m"
  @hic "\e[1;36m"
  @hiw "\e[1;37m"
  @hir "\e[1;31m"
  @hiy "\e[1;33m"
  @nor "\e[0m"

  # 参客 startroom = /d/beijing/majiu；传送目标 /d/guanwai/xiaoyuan
  @shenke_startroom "beijing:majiu"
  @shenke_target "guanwai:xiaoyuan"

  # d/pk/npc/wu.c:4/241：宝刀与一次性解药的全局语义。
  @xianglu_dao "clone_lib:xiangludao"
  @yu_ping "lingjiu:yuping"
  @yu_ping_gate "pk:wulaoda/yuping_count"

  @impl true
  def ask_specs do
    %{
      {"王五", "鬼刀"} => :guidao,
      {"参客", "入关"} => :shenke,
      {"参客", "回去"} => :shenke,
      {"家丁", "指点武功"} => :jiading,
      {"赫尔苏", "人参"} => :heersu,
      {"赫尔苏", "山参"} => :heersu,
      {"凌霜华", "丁典"} => :shuanghua,
      {"凌霜华", "丁大哥"} => :shuanghua,
      {"谢烟客", "澎湃"} => :xieyan,
      {"谢烟客", "碧针清掌"} => :xieyan,
      {"谢烟客", "绝技"} => :xieyan,
      {"谢烟客", "绝招"} => :xieyan,
      {"乌老大", "屠人大赛"} => :wu,
      {"乌老大", "屠人比赛"} => :wu,
      {"乌老大", "屠人赛"} => :wu,
      {"乌老大", "瀑落九霄"} => :wu_skill,
      {"乌老大", "绿波香露刀"} => :wu_dao,
      {"小流氓", "王小二"} => :punk,
      {"王小二", "偷鸡"} => :wang,
      {"王小二", "鸡"} => :wang,
      {"阿朱", "易容"} => :azhu,
      {"阿朱", "易容术"} => :azhu
    }
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case Map.get(ask_specs(), {npc.name, keyword}) do
      nil ->
        {:error, "#{npc.name}闭目不语。"}

      kind ->
        run(asker, npc, kind)
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  # ---- 王五 / 鬼刀（d/city/npc/guidao.c）----

  defp run(asker, npc, :guidao) do
    if temp_truthy?(asker, "city/wangwu/revealed") do
      tell_room(npc, @hir <> "王五喝道：你既然知道了我的身分，今日休想活命！\n" <> @nor)
      NpcAttack.kill_ob(npc, asker)
      reply(asker, "老子就是鬼刀王五，鬼刀王五就是你老子！纳命来吧！\n")
    else
      case :rand.uniform(10) do
        n when n <= 5 ->
          reply(asker, "我……我不知道。\n")

        _ ->
          tell_room(
            npc,
            @hiy <>
              "王五眼中突然放出异样的光芒，颤声说道，看…看来…你都知道了？\n" <>
              "王五大喝一声，叫道，既然如此，老子今天反正豁出去，跟你拼了。\n" <>
              "王五使开单刀，招数精奇，沉猛狠辣，和刚才的醉鬼简直判若两人。\n" <> @nor
          )

          # LPC `all_inventory(environment())` 对房间内所有玩家 kill_ob
          for char <- room_characters(npc) do
            if is_player?(char), do: NpcAttack.kill_ob(npc, char)
          end

          character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "city/wangwu/revealed", 1)}
          reply(character, @hir <> "老子就是鬼刀王五，鬼刀王五就是你老子！纳命来吧！\n" <> @nor)
          {:ok, :silent, character}
      end
    end
  end

  # ---- 参客 / 入关·回去（d/guanwai/npc/shenke.c）----

  defp run(asker, npc, :shenke) do
    cond do
      family_name(asker) != "关外胡家" ->
        reply(asker, "你是谁？请问我认识你么？")

      Map.get(npc, :room_id) != @shenke_startroom ->
        reply(asker, "我这里还有事，你就自己走回去吧。")

      true ->
        tell_room(npc, "参客呵呵笑道：既然是平四爷朋友的事，我怎么可能不帮？\n")

        tell_room(
          npc,
          @hic <>
            "\n便见参客指着" <>
            asker.name <>
            "对马夫道「这是我朋友，现在要回关外，你找个伙计送他，路费伙食全部由我担负，一切以三倍计算。」马夫听后立忙连声称是，将" <>
            asker.name <>
            "送上马车，绝尘而去。\n\n" <> @nor
        )

        if is_pid(asker.pid) do
          send(
            asker.pid,
            %Event{
              from_pid: self(),
              topic: "character/teleport",
              data: %{room_id: @shenke_target}
            }
          )

          send(
            asker.pid,
            {:room_message,
             @cyn <>
               "\n马夫笑道：这位" <>
               asker.name <>
               "已经到了，请下车吧。\n\n" <> @nor}
          )
        end

        {:ok, :silent, asker}
    end
  end

  # ---- 家丁 / 指点武功（d/dali/npc/jiading.c）----

  defp run(asker, npc, :jiading) do
    cond do
      Stats.skill(asker.meta.stats || %Stats{}, "kurong-changong") < 30 ->
        tell_room(npc, "家丁说道：你想当家臣，再练几年功夫去。\n")
        {:ok, :silent, asker}

      title_matches?(asker, ["大理镇南王府家丁", "大理镇南王府婢女"]) ->
        character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "fight_ok", 1)}
        tell_room(npc, "家丁说道：好，既然如此想切磋，那就看你的本事如何了。\n")
        {:ok, :silent, character}

      true ->
        tell_room(npc, "家丁说道：只有家丁或婢女才能升家臣。\n")
        {:ok, :silent, asker}
    end
  end

  # ---- 赫尔苏 / 人参·山参（d/guanwai/npc/heersu.c）----

  defp run(asker, _npc, :heersu) do
    cond do
      not stock?(asker) ->
        reply(asker, "嘿嘿，你下次再来吧，现在我手里也没货。\n")

      temp_truthy?(asker, "tmark/参") ->
        reply(asker, "你到底打算罗嗦些什么？\n")

      true ->
        character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "tmark/参", 1)}
        reply(character, "我这儿倒是留了棵老山参，不过得先交钱。\n")
        {:ok, :silent, character}
    end
  end

  # ---- 凌霜华 / 丁典·丁大哥（d/jingzhou/npc/shuanghua.c）----

  defp run(asker, npc, :shuanghua) do
    if temp_truthy?(asker, "jinboxunhua") do
      tell_room(npc, "凌霜华说道：我不是告诉你了吗？你记性也太那个了。")
      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        "凌霜华说道：啊！你是丁大哥的朋友啊！家父在花园里中了剧毒的金波旬花，你进去后屏住呼吸就可以了。"
      )

      character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "jinboxunhua", 1)}
      {:ok, :silent, character}
    end
  end

  # ---- 谢烟客 / 澎湃·碧针清掌·绝技·绝招（d/motianya/npc/xieyan.c）----

  defp run(asker, npc, :xieyan) do
    marks = asker.meta.marks || %{}
    stats = asker.meta.stats || %Stats{}
    can_learn = Map.get(marks, "can_learn/xieyanke/bizhen-qingzhang")
    can_perform = Map.get(marks, "can_perform/bizhen-qingzhang/pengpai")

    cond do
      truthy?(can_perform) ->
        reply(asker, "能教的已经教完了，还来找我干嘛？")

      not truthy?(can_learn) ->
        reply(asker, "给我滚开，少在我面前罗嗦！")

      Stats.skill(stats, "bizhen-qingzhang") < 180 ->
        reply(asker, "你的碧针清掌练这个程度就来问绝招？")

      true ->
        tell_room(
          npc,
          @hiw <>
            "谢烟客冷笑一声，双掌陡然挥舞出一个大圈，横推而出，顿时一股汹涌澎湃的劲气如波浪一般向" <>
            asker.name <>
            "涌来。\n" <>
            asker.name <>
            "大骇，硬接了这一招，只感内息翻腾，全身骨骼快要散架一般。突然目光一亮，似乎明白了什么。\n" <> @nor
        )

        tell_room(npc, "谢烟客嘿嘿一笑，说道：我能教的已经教完了，以后大家各走各的路。")

        stats = Stats.learn_perform(stats, "bizhen-qingzhang/pengpai")
        # LPC improve_skill("strike", 300000)：N 是经验点，单次最多 +1 级
        {stats, _} = Stats.improve_skill(stats, "strike")
        marks = Map.put(marks, "can_perform/bizhen-qingzhang/pengpai", 1)
        marks = Map.put(marks, "can_learn/xieyanke/bizhen-qingzhang", 1)

        character = %{asker | meta: %{asker.meta | stats: stats, marks: marks}}
        Records.save(character)
        reply(character, @hic <> "你学会了碧针清掌「澎湃」这一招。\n" <> @nor)
        {:ok, :silent, character}
    end
  end

  # ---- 乌老大 / 屠人大赛·屠人比赛·屠人赛（d/pk/npc/wu.c）----

  defp run(_asker, _npc, :wu) do
    cond do
      Pkd.is_pking() ->
        {:error, "现在屠人大赛正在举行呢，你想干什么？"}

      Pkd.is_ready() ->
        {:error, "很好，现在屠人大赛正要开始，你要报名(sign)么？"}

      true ->
        {:error, "屠人大赛？你慢慢等着吧。要是无聊，现在要是想进去玩玩(join)也行。"}
    end
  end

  # ---- 乌老大 / 瀑落九霄（d/pk/npc/wu.c::ask_skill）----

  defp run(asker, npc, :wu_skill) do
    marks = asker.meta.marks || %{}
    stats = asker.meta.stats || %Stats{}
    family = family_name(asker)
    max_neili = Map.get(asker.meta.vitals || %Kantele.Character.Vitals{}, :max_neili, 0)

    cond do
      truthy?(Map.get(marks, "can_perform/biyan-dao/luo")) ->
        {:error, "我已经说得够多了，别跟我纠缠不休。"}

      family not in ["灵鹫宫", "碧刀门"] ->
        {:error, "哼！不知阁下这话是什么意思？"}

      Stats.skill(stats, "biyan-dao") < 1 ->
        {:error, "你碧烟刀法都未曾练过，还谈什么绝招。"}

      family == "灵鹫宫" and (stats.gongxian || 0) < 250 ->
        {:error, "主公有令，不得传功给无功劳的弟子。"}

      Stats.skill(stats, "force") < 120 ->
        {:error, "你的内功练成这样，还练什么刀法！"}

      max_neili < 1000 ->
        {:error, "你的内力弱成这样，还练什么刀法！"}

      Stats.skill(stats, "biyan-dao") < 80 ->
        {:error, "你的碧烟刀法火候还差得远，再回去练练！"}

      true ->
        tell_room(
          npc,
          @hiy <>
            asker.name <>
            @hiy <>
            "愣了一愣，随即大笑数声。伸手将乌老大" <>
            @hiy <>
            "招到身前，低声在乌老大" <>
            @hiy <>
            "耳旁嘀咕了半天。不时还拔出腰刀挥舞几下，似乎是一种颇为神妙的刀诀。\n" <> @nor
        )

        tell_room(
          npc,
          "乌老大哈哈一笑。\n乌老大说道：就是这般，你自己练去吧。\n"
        )

        {stats, _} = LearnGate.improve_skill(stats, "blade")
        {stats, _} = LearnGate.improve_skill(stats, "biyan-dao")
        {stats, _} = LearnGate.improve_skill(stats, "martial-cognize")
        stats = if family == "灵鹫宫", do: %{stats | gongxian: stats.gongxian - 250}, else: stats
        stats = Stats.learn_perform(stats, "biyan-dao/luo")
        marks = Map.put(marks, "can_perform/biyan-dao/luo", 1)
        character = %{asker | meta: %{asker.meta | stats: stats, marks: marks}}
        Records.save(character)
        reply(character, @hic <> "你学会了「瀑落九霄」。\n" <> @nor)
    end
  end

  # ---- 乌老大 / 绿波香露刀（d/pk/npc/wu.c::ask_dao）----

  defp run(asker, npc, :wu_dao) do
    family = family_name(asker)
    stats = asker.meta.stats || %Stats{}

    master_id =
      case asker.meta.family do
        family_map when is_map(family_map) ->
          Map.get(family_map, :master_id) || Map.get(family_map, "master_id")

        _ ->
          nil
      end

    cond do
      family not in ["灵鹫宫", "碧刀门"] ->
        {:error, "哪里来的臭贼？居然敢打俺宝刀的主意！"}

      master_id not in ["xuzhu zi", "wu laoda"] ->
        {:error, "我的宝刀可不是任何人都能用的，要用找你师父来拿。"}

      Stats.skill(stats, "biyan-dao") < 100 ->
        {:error, "你还是先跟我学点刀法吧。"}

      true ->
        grant_dao(asker, npc)
    end
  end

  # ---- 小流氓 / 王小二（d/village/npc/punk.c）----

  defp run(asker, npc, :punk) do
    if temp_truthy?(asker, "marks/王") do
      tell_room(npc, "流氓说道：你还有完没完? 问话不要钱啊?\n")
      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        "流氓说道：王小二啊，他不是本村的人，几个月前来才我们这儿。\n" <>
          "    跟王小二赌钱总是输，我看他有捣鬼。这小子拳脚挺厉害的。\n"
      )

      reply(
        asker,
        "流氓悄声跟你说：你要找王小二的麻烦吧? 他就住在财神庙後面，\n    他在那儿搭了个小棚子。\n"
      )

      character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "marks/王", 1)}
      {:ok, :silent, character}
    end
  end

  # ---- 王小二 / 偷鸡·鸡（d/village/npc/wang.c）----

  defp run(asker, npc, :wang) do
    if temp_truthy?(asker, "marks/王3") do
      tell_room(
        npc,
        "王小二眼露凶光，对" <>
          asker.name <>
          "喊道：杀人不过头点地，我已经\n服了软，你还不放过我，老子跟你拼了!\n"
      )

      NpcAttack.kill_ob(npc, asker)
      reply(asker, "")
    else
      tell_room(
        npc,
        "王小二看了" <>
          asker.name <>
          "一眼，满不在乎的说道：\n" <>
          "不错，鸡是我偷的，你要怎麽样！看你也是出来闯江湖的，难道\n" <>
          "不知江湖上谁的拳头大谁说话？你不服气？那好，咱俩练几招，\n" <>
          "要是你赢了，我马上按双倍价赔给老太太。而且我还另外送你点\n" <>
          "东西。你要输了，就给我爬着出去。怎麽着，敢不敢比划(bihua)几下？\n"
      )

      character = %{asker | meta: PlayerMeta.put_temp(asker.meta, "marks/王2", 1)}
      {:ok, :silent, character}
    end
  end

  # ---- 阿朱 / 易容·易容术（d/yanziwu/npc/azhu.c）----

  defp run(asker, npc, :azhu) do
    family = family_name(asker)
    age = Age.age(asker)
    gender = Map.get(asker.meta.env || %{}, "gender")

    cond do
      family != "慕容世家" ->
        tell_room(
          npc,
          @cyn <>
            "阿朱望着" <>
            asker.name <>
            "吃吃的笑，道：“侬说啥子耶？”\n" <> @nor
        )

        {:ok, :silent, asker}

      is_integer(age) and age > 25 ->
        tell_room(
          npc,
          @cyn <>
            "阿朱看了看" <>
            asker.name <>
            "，惊呼道：“现在还这么贪玩？你的年纪不要太大了。”\n" <> @nor
        )

        {:ok, :silent, asker}

      is_integer(age) and age < 18 ->
        tell_room(
          npc,
          @cyn <>
            "阿朱笑嘻嘻的对" <>
            asker.name <>
            "道：“小孩子家胡闹什么？找你的小碧姐姐要糖吃去吧。”\n" <> @nor
        )

        {:ok, :silent, asker}

      gender != "女性" ->
        reply(asker, "这公子你也想学习易容术...嘻嘻...还是好好练武吧。")

      true ->
        character = %{
          asker
          | meta: PlayerMeta.put_temp(asker.meta, "can_learn/azhu/pretending", 1)
        }

        reply(character, "好吧，你要是想学易容术(pretending)，我可以教给你一点哦。")
        {:ok, :silent, character}
    end
  end

  # ---- 乌老大 / 宝刀单例 helper（保持 run/3 子句连续）----

  defp grant_dao(asker, npc) do
    case dao_owner(asker, npc) do
      :asker ->
        {:error, "我的宝刀不就是你拿着在用吗？"}

      :object ->
        {:error, "你来晚了一步，我的宝刀已经让别人取去了。"}

      {:other, owner} ->
        name = Map.get(owner, :name) || "某人"
        owner_family = Map.get(owner, :family)

        text =
          cond do
            owner_family == "碧刀门" ->
              "我的宝刀现在是我徒弟" <> name <> "在用，你要用就去找他吧。"

            owner_family == "灵鹫宫" ->
              "我的宝刀被你们灵鹫宫的" <> name <> "取去了，你要用就去找他吧。"

            true ->
              "我的宝刀现在落到了" <> name <> "手中，你去找他吧！"
          end

        {:error, text}

      :available ->
        SingletonItems.transfer(@xianglu_dao, character_owner(asker))
        character = grant_item(asker, @xianglu_dao)

        tell_room(
          npc,
          @cyn <>
            "乌老大" <> @cyn <> "叹道：罢了，罢了！我这宝刀你就拿去用吧，可别弄丢了。\n" <> @nor
        )

        case SingletonItems.claim(@yu_ping_gate, :used) do
          :ok ->
            character = grant_item(character, @yu_ping)

            tell_room(
              npc,
              "乌老大说道：另外，这刀身涂抹的是我独门秘药，这瓶解药你也拿着，以备不时之需。\n"
            )

            Records.save(character)
            {:ok, :silent, character}

          {:error, :taken} ->
            Records.save(character)
            {:ok, :silent, character}
        end
    end
  end

  defp dao_owner(asker, npc) do
    case SingletonItems.owner(@xianglu_dao) do
      nil ->
        SingletonItems.register(@xianglu_dao, %{
          kind: :npc,
          id: npc.id,
          name: npc.name
        })

        :available

      %{kind: :character, id: id} when not is_nil(id) and id == asker.id ->
        :asker

      %{kind: :npc, id: id} when not is_nil(id) and id == npc.id ->
        :available

      %{kind: :npc} ->
        :object

      %{kind: :character} = owner ->
        {:other, owner}

      _ ->
        :object
    end
  end

  defp character_owner(character) do
    %{
      kind: :character,
      id: character.id,
      name: character.name,
      family: family_name(character),
      master_id:
        case character.meta.family do
          family when is_map(family) ->
            Map.get(family, :master_id) || Map.get(family, "master_id")

          _ ->
            nil
        end
    }
  end

  defp grant_item(character, item_id) do
    case Items.get(item_id) do
      {:ok, _item} ->
        instance = %Instance{
          id: Instance.generate_id(),
          item_id: item_id,
          created_at: DateTime.utc_now()
        }

        %{character | inventory: [instance | character.inventory]}

      _ ->
        character
    end
  end

  # ---- helpers ----

  defp reply(character, text) when is_binary(text) and byte_size(text) > 0 do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
    {:ok, :silent, character}
  end

  defp reply(character, _text), do: {:ok, :silent, character}

  defp tell_room(npc, text) do
    if room_id = Map.get(npc, :room_id) do
      Room.tell_room(%{id: room_id}, text)
    end

    :ok
  end

  defp room_characters(npc) do
    case Map.get(npc, :room_id) do
      room_id when is_binary(room_id) ->
        room = Room.snapshot(room_id)
        Map.get(room.private || %{}, :characters, []) || []

      _ ->
        []
    end
  end

  defp is_player?(char) do
    match?(%Kantele.Character.PlayerMeta{}, char.meta)
  end

  defp temp_truthy?(character, key) do
    temp = character.meta.temp || %{}
    truthy?(Map.get(temp, key) || Map.get(temp, String.to_atom(key)))
  end

  defp truthy?(value), do: not is_nil(value) and value != 0 and value != false

  defp family_name(character) do
    case character.meta.family do
      family when is_map(family) -> Family.name(family)
      _ -> nil
    end
  end

  defp title_matches?(character, markers) do
    title = character.meta.title || ""
    Enum.any?(markers, &String.contains?(title, &1))
  end

  # 赫尔苏 LPC `if (random(10) > 5) set("count", 1)`：
  # EX 无 NPC 进程级随机库存，首次问询视为有货（默认 count=1）。
  defp stock?(character) do
    env = character.meta.env || %{}
    value = Map.get(env, "heersu/count")
    is_nil(value) or truthy?(value)
  end
end
