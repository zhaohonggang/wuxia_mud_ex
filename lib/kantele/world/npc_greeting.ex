defmodule Kantele.World.NpcGreeting do
  @moduledoc """
  逐 NPC 条件问候派发（LPC `greeting()` 忠实移植）。

  运行时 `move_event.greet/2` 先查本注册表：命中则调用对应 handler，
  handler 可读玩家状态、返回 `{:say, [line, ...]}`（按序广播，对应 LPC 多次
  `command("say ...")`）或 `:skip`（不问候，对应 LPC `return`）。
  未注册的 NPC 返回 `:fallback`，回退到 `meta.greetings` 静态池（随机取一句）。

  约定：NPC id 形如 `"zone:name"`（如 `"wuguan:zhuziliu"`，见 loader.ex:2250）。
  注册表 `handler/1` 返回 `fun/2`（`(npc, player) -> result`）；新增时加一条子句。

  # #758：clone_lib.ucl 的角色块经 loader 生成的是 hash id（如何足道 = "90740dc0"），
  # 不是 "zone:name"，故 id 注册表无法命中。补一条**别名**注册表 `alias_handler/1`，
  # 用 UCL 块 id 别名（如 "kunlun_hezudao"、"xiakedao_long"）派发，与 id 注册表
  # 并存、后者优先。
  """

  @doc "按 NPC id / 块 id 别名派发问候，返回 `{:say, lines}` | `:skip` | `:fallback`。"
  def greet(%{id: id} = npc, player) do
    case handler(id) || alias_handler(npc) do
      nil -> :fallback
      fun when is_function(fun, 2) -> fun.(npc, player)
    end
  end

  def greet(_npc, _player), do: :fallback

  # ---- 注册表：UCL 块 id 别名 => fun/2（hash id 的 clone_lib 角色专用）----
  defp alias_handler(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.find_value(aliases, fn
      "kunlun_hezudao" -> &__MODULE__.KunlunHezudao.greet/2
      "xiakedao_long" -> &__MODULE__.XiakedaoLong.greet/2
      "xiakedao_mu" -> &__MODULE__.XiakedaoMu.greet/2
      "ouyang_ouyangke" -> &__MODULE__.OuyangKe.greet/2
      "quanzhen_qiu" -> &Kantele.NPC.QiuChuji.greet/2
      "gongzi ge" -> &__MODULE__.SuzhouGongzi.greet/2
      # 昆明吴三桂：区域块经 loader 生成 hash id，按别名派发（见 KunmingWusangui）
      "wu sangui" -> &__MODULE__.KunmingWusangui.greet/2
      # 福州小贩：`d/fuzhou/npc/xiaofan.c` greeting() 女性不吆喝
      "fuzhou xiaofan" -> &__MODULE__.FuzhouXiaofan.greet/2
      # #59 kaifeng 烧香老太 / 知客僧 条件问候
      "kaifeng_oldwomen" -> &__MODULE__.KaifengOldWomen.greet/2
      "kaifeng_zhike" -> &__MODULE__.KaifengZhike.greet/2
      _ -> nil
    end)
  end

  defp alias_handler(_), do: nil

  # ---- 注册表：NPC id => fun/2 ----
  defp handler("wuguan:zhuziliu"), do: &__MODULE__.WuguanZhuziliu.greet/2
  defp handler("wuguan:wusantong"), do: &__MODULE__.WuguanWusantong.greet/2

  # 武馆各库房管事：job_name 匹配才问候；无对应工具则提示去领。
  defp handler("wuguan:guanjia1"),
    do: guanjia("劈柴", "wuguan:items.chaidao", "劈柴(pi chai)")

  defp handler("wuguan:guanjia2"),
    do: guanjia("锯木头", "wuguan:items.juzi", "锯木(ju mutou)")

  defp handler("wuguan:guanjia3"),
    do: guanjia("打扫马房", "wuguan:items.saozhou", "打扫(sao mafang)")

  defp handler("wuguan:guanjia5"),
    do: guanjia("锄草", "wuguan:items.chutou", "锄草(chu cao)")

  defp handler("wuguan:guanjia6"),
    do: guanjia("浇菜地", "wuguan:items.piao", "浇水(jiao shui)")

  defp handler("wuguan:wuxiuwen"), do: &__MODULE__.WuguanWuxiuwen.greet/2

  # 文本分支问候（按 gender / class / family 选台词）
  # 福州小贩（`d/fuzhou/npc/xiaofan.c` `greeting()`）：仅对非女性吆喝大力丸。
  defp handler("fuzhou:xiaofan"), do: &__MODULE__.FuzhouXiaofan.greet/2

  defp handler("changan:shuchi"), do: &__MODULE__.ChanganShuchi.greet/2
  defp handler("changan:lingfeixue"), do: &__MODULE__.ChanganLingfeixue.greet/2
  defp handler("gaochang:liwenxiu"), do: &__MODULE__.GaochangLiwenxiu.greet/2
  defp handler("xiyu:caihua"), do: &__MODULE__.XiyuCaihua.greet/2
  defp handler("suzhou:gongzi"), do: &__MODULE__.SuzhouGongzi.greet/2
  defp handler("kunming:wusangui"), do: &__MODULE__.KunmingWusangui.greet/2
  # #52 白驼山门卫（d/baituo/npc/menwei.c::greeting）：按门派/正义值条件问候，
  # 不再从静态池随机抽两句。
  defp handler("baituo:menwei"), do: &__MODULE__.BaituoMenwei.greet/2

  # 妓院老鸨（三家同构：太监被踢出门，和尚/女性另有台词）
  defp handler("luoyang:laobao"),
    do:
      brothel(
        house: "春月楼",
        room_id: "luoyang:sroad5",
        kicker: "老鸨婆",
        landing: "栽倒在地上，磕掉两颗门牙。",
        insult: "你当我们春月楼是什么地方？我的姑娘满汉蒙藏回都接，就是不伺候太监！",
        female_line: "哎呀，这年月大姑娘也逛窑子，成何体统。",
        son_line: "可惜我儿子不在，不然让他伺候你。"
      )

  defp handler("beijing:laobaopo"),
    do:
      brothel(
        house: "怡红院",
        room_id: "beijing:wang_8",
        kicker: "老鸨婆",
        landing: "栽倒在地上，磕掉两颗门牙。",
        insult: "你当老娘是烂婊子吗？辣块妈妈，老娘满汉蒙藏回都接，就是不伺候太监！",
        female_line: "哎呀，这年月大姑娘也逛窑子，成何体统。",
        son_line: "可惜我儿子不在，不然让他伺候你。"
      )

  defp handler("city:wei"),
    do:
      brothel(
        house: "丽春院",
        room_id: "city:nandajie2",
        kicker: "韦春芳",
        landing: "栽倒在地上。",
        insult: "你当老娘是烂婊子吗？辣块妈妈，老娘满汉蒙藏回都接，就是不伺太监！",
        female_line: "哎呀，这年月大姑娘也逛窑子，成何体统？",
        son_line: "可惜我家小宝不在，不然让他伺候你。"
      )

  # 见人就杀 / 见物就杀的门卫
  defp handler("gaochang:waer"), do: &__MODULE__.GaochangWaer.greet/2
  defp handler("mingjiao:miaozuwushi"), do: &__MODULE__.MingjiaoMiaozuwushi.greet/2
  defp handler("wudang:mengmian"), do: &__MODULE__.WudangMengmian.greet/2
  defp handler("wudang:baibian"), do: &__MODULE__.WudangBaibian.greet/2

  # 入房即抓人的官差（`init()` 里 call_out kill_ob，见下）
  defp handler("city:shisong"), do: &__MODULE__.CityShisong.greet/2

  # 黄河马贼（d/huanghe/npc/mazei.c init() + greeting()）：未交钱设 mazei 标记，
  # 带标记再进房则大吼并 kill_ob。
  defp handler("huanghe:mazei"), do: &__MODULE__.HuangheMazei.greet/2

  # 赤嵌城 红毛鬼（d/quanzhou/npc/hongmao.c greeting）：startroom 命中则开枪致伤
  defp handler("quanzhou:hongmao"), do: &__MODULE__.QuanzhouHongmao.greet/2

  # 按属性分支问候
  defp handler("city:yanruyu"), do: &__MODULE__.CityYanruyu.greet/2

  # 青城 贾人达：按玩家性别分叉台词（女性→暧昧，男性→骂人）
  defp handler("qingcheng:jia"), do: &__MODULE__.QingchengJia.greet/2

  # #62 侠客岛弟子/店小二的条件问候（startroom 门 + 固定房间门）
  defp handler("xiakedao:dizi1"), do: &__MODULE__.XiakedaoDizi1.greet/2
  defp handler("xiakedao:dizi2"), do: &__MODULE__.XiakedaoDizi2.greet/2
  defp handler("xiakedao:dizi3"), do: &__MODULE__.XiakedaoDizi3.greet/2
  defp handler("xiakedao:xiaoer2"), do: &__MODULE__.XiakedaoXiaoer2.greet/2
  # #64 华山任盈盈 `init()` + `greeting()` + `goway()`（d/huashan/npc/ren-yingying.c）
  defp handler("huashan:ren_yingying"), do: &__MODULE__.HuashanRenYingying.greet/2
  defp handler(_), do: nil

  defp guanjia(job, tool_id, action) do
    fn npc, player -> __MODULE__.WuguanGuanjia.greet(npc, player, job, tool_id, action) end
  end

  defp brothel(opts) do
    fn npc, player -> __MODULE__.Brothel.greet(npc, player, opts) end
  end

  # ===================================================================
  # handlers
  # ===================================================================

  defmodule OuyangKe do
    @moduledoc """
    欧阳克 `greeting()`（`kungfu/class/ouyang/ouyangke.c:103-135`）：

    - 同门 → `command("nod <id>")`；
    - 女性：`per < 22` 直接 return；已有 `sex/欧阳克` → kiss + say；
      否则 random(3) → kiss / kiss6 / smile；
    - 男性 → `say("欧阳克叹了一口气说：这位<respect>，你要是能给我弄一个女人来就好了。")`。

    LPC 的 kiss/kiss6/smile/nod 为 emote；本文件沿用 NpcGreeting 既有约定，
    以逐字 emote 文案落为房间广播（不新增表情通道）。
    """

    alias Kantele.Character.Family
    alias Kantele.World.NpcActions.Helpers

    def greet(_npc, player) do
      cond do
        family_name(player) == "欧阳世家" ->
          {:say, ["{npc}对着{name}点了点头。"]}

        gender_of(player) == "女性" ->
          female_greeting(player)

        true ->
          {:say,
           [
             "欧阳克叹了一口气说：这位#{Helpers.respect(player)}，你要是能给我弄一个女人来就好了。"
           ]}
      end
    end

    defp female_greeting(player) do
      if per(player) < 22 do
        :skip
      else
        if sex_with_ouyangke(player) > 0 do
          {:say,
           [
             "{npc}轻轻地捧起{name}的脸，给了{name}一个无限温柔的吻。",
             "欧阳克说道：怎么样，要不要再来几次？"
           ]}
        else
          case :rand.uniform(3) do
            1 -> {:say, ["{npc}轻轻地捧起{name}的脸，给了{name}一个无限温柔的吻。"]}
            2 -> {:say, ["{npc}将{name}的手一拉，温柔地纳入怀抱，在{name}的脸上轻轻的印上一吻。"]}
            _ -> {:say, ["{npc}朝{name}愉快地微笑着。"]}
          end
        end
      end
    end

    defp family_name(player) do
      case Map.get(player.meta || %{}, :family) do
        family when is_map(family) -> Family.name(family)
        _ -> nil
      end
    end

    defp per(player) do
      stats = Map.get(player.meta || %{}, :stats) || %{}
      Map.get(stats, :per) || 0
    end

    defp gender_of(player) do
      env = Map.get(player.meta || %{}, :env) || %{}
      Map.get(env, "gender") || Map.get(env, :gender) || Map.get(player.meta || %{}, :gender)
    end

    defp sex_with_ouyangke(player) do
      env = Map.get(player.meta || %{}, :env) || %{}

      case Map.get(env, "sex/欧阳克") || Map.get(env, :"sex/欧阳克") do
        count when is_integer(count) ->
          count

        _ ->
          case Map.get(env, "sex") || Map.get(env, :sex) do
            sex when is_map(sex) ->
              Map.get(sex, "欧阳克") || Map.get(sex, :欧阳克) || 0

            _ ->
              0
          end
      end
    end
  end

  defmodule WuguanZhuziliu do
    @moduledoc """
    武馆 朱子柳（`d/wuguan/npc/zhuziliu.c` `greeting()`）：
    `literate > 99` 则 `return`；否则劝学一句。LPC 另有 `command("pat")` 表情，本移植只保留台词。
    """
    alias Kantele.Character.Stats

    def greet(_npc, player) do
      if Stats.skill(player.meta.stats, "literate") > 99 do
        :skip
      else
        {:say, ["朱子柳说道：这位{respect}，过来跟我学些知识(xue zhu ziliu literate)吧。"]}
      end
    end
  end

  defmodule WuguanWusantong do
    @moduledoc """
    武馆 武三通（`d/wuguan/npc/wusantong.c` `greeting()`）：
    force/dodge/parry 三者均 > 99 则 `return`；否则劝学两句。
    """
    alias Kantele.Character.Stats

    def greet(_npc, player) do
      s = player.meta.stats

      if Stats.skill(s, "force") > 99 and Stats.skill(s, "dodge") > 99 and
           Stats.skill(s, "parry") > 99 do
        :skip
      else
        {:say,
         [
           "武三通说道：这位{respect}，我正在传授基本武功。",
           "武三通说道：有空就过来学学(xue wu santong skills)吧。"
         ]}
      end
    end
  end

  defmodule WuguanGuanjia do
    @moduledoc """
    武馆各库房管事（`d/wuguan/npc/guanjia*.c` `greeting()`）：
    仅当 `query_temp("job_name")` 等于本管事职责时才问候；若玩家背包里没有对应工具
    （`present("<tool>")`），提示去东物品房找武爷领；否则告知就在此处作业。
    LPC 的 `command("hmm"/"nod")` 表情略去，仅保留 `say` 台词。
    """
    def greet(npc, player, job, tool_id, action) do
      temp = player.meta.temp || %{}

      cond do
        temp["job_name"] != job ->
          :skip

        has_tool?(player, tool_id) ->
          {:say, ["#{npc.name}说道：是耶律大爷吩咐你来的吧？那你就在这#{action}好了。"]}

        true ->
          {:say, ["#{npc.name}说道：你还没领工具吧，去东物品房找武爷要了再来。"]}
      end
    end

    defp has_tool?(player, tool_id) do
      Enum.any?(player.inventory || [], fn inst -> Map.get(inst, :item_id) == tool_id end)
    end
  end

  defmodule WuguanWuxiuwen do
    @moduledoc """
    武馆 武修文（`d/wuguan/npc/wuxiuwen.c` `greeting()`）：
    1. 任一活计完成 mark（劈/浇/锄/锯/扫 完了）→「你的工作做完了？那现在把工具还给我吧。」
    2. 已发过工具（`mark/工具`）→ 不问候（`return 0`）
    3. `job_name` 属五种活计 →「你是来我这里领工具(ask wu xiuwen about 工具)的吧。」
    4. 其余不问候。
    """
    @done_marks ~w(mark/劈完了 mark/浇完了 mark/锄完了 mark/锯完了 mark/扫完了)
    @jobs ~w(锯木头 锄草 浇菜地 劈柴 打扫马房)

    def greet(npc, player) do
      temp = player.meta.temp || %{}

      cond do
        Enum.any?(@done_marks, fn k -> temp[k] not in [nil, false] end) ->
          {:say, ["#{npc.name}说道：你的工作做完了？那现在把工具还给我吧。"]}

        temp["mark/工具"] not in [nil, false] ->
          :skip

        temp["job_name"] in @jobs ->
          {:say, ["#{npc.name}说道：你是来我这里领工具(ask wu xiuwen about 工具)的吧。"]}

        true ->
          :skip
      end
    end
  end

  defmodule PlayerState do
    @moduledoc false
    # 玩家态访问器：LPC `query("gender")` / `query("class")` / `query("family")`。
    # gender 落 meta.env（Records.apply_to_character）；class / family_name 落 meta.family。
    def gender(player) do
      env = (player.meta && player.meta.env) || %{}
      env[:gender] || env["gender"]
    end

    def class(player) do
      family = player.meta && player.meta.family
      if is_map(family), do: Map.get(family, :class), else: nil
    end

    def family_name(player) do
      family = player.meta && player.meta.family
      if is_map(family), do: Map.get(family, :family_name) || Map.get(family, :name), else: nil
    end
  end

  defmodule FuzhouXiaofan do
    @moduledoc """
    福州 小贩（`d/fuzhou/npc/xiaofan.c` `greeting()`）：

        if (ob->query("gender") != "女性")
                say("小贩吆喝道：大力丸，大力丸，一夜管睡百姑娘！\\n");

    女性进屋不吆喝（`:skip`）。
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(_npc, player) do
      if PlayerState.gender(player) == "女性" do
        :skip
      else
        {:say, ["小贩吆喝道：大力丸，大力丸，一夜管睡百姑娘！"]}
      end
    end
  end

  defmodule ChanganShuchi do
    @moduledoc "长安 书痴（`d/changan/npc/shuchi.c` `greeting()`）：恒说「这位<respect>快请进，快请进。」"
    def greet(npc, _player), do: {:say, ["#{npc.name}说道：这位{respect}快请进，快请进。"]}
  end

  defmodule ChanganLingfeixue do
    @moduledoc """
    长安 凌飞雪（`d/changan/npc/lingfeixue.c` `greeting()`）：
    `class=="bonze"` → 两句；`gender=="女性"` → 一句；最后恒有一句「有客人来了」。
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(npc, player) do
      bonze = PlayerState.class(player) == "bonze"
      female = PlayerState.gender(player) == "女性"

      lines =
        if bonze do
          [
            "#{npc.name}说道：呵！{respect}也来光顾我们群玉楼啊。",
            "#{npc.name}说道：快请上楼吧！"
          ]
        else
          []
        end ++
          if female do
            ["#{npc.name}说道：哎呀，这位{respect}也来逛窑子，成何体同。"]
          else
            []
          end ++
          ["#{npc.name}说道：楼上的姑娘们，有客人来了！"]

      {:say, lines}
    end
  end

  defmodule GaochangLiwenxiu do
    @moduledoc """
    高昌 李文秀（`d/gaochang/npc/liwenxiu.c` `greeting()`）：
    男性 → `command("sigh")`（叹气）；其余 → `command("look")`（打量）。
    LPC 无 say，此处以 emote 风格台词近似（无对话）。
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(npc, player) do
      if PlayerState.gender(player) == "男性" do
        {:say, ["#{npc.name}叹了口气。"]}
      else
        {:say, ["#{npc.name}打量了你一眼。"]}
      end
    end
  end

  defmodule XiyuCaihua do
    @moduledoc """
    西域 采花贼（`d/xiyu/npc/caihua.c` `greeting()`）：
    仅当玩家门派为「星宿派」时 `say` 一句；否则不问候。
    LPC 另 `set_temp("marks/花",0)`（会话态重置）从略——跨进程写玩家 temp 成本高且影响极小。
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(npc, player) do
      if PlayerState.family_name(player) == "星宿派" do
        {:say, ["#{npc.name}说道：我昨天从山下捉了个小妞来，水灵极了，就关在逍遥洞里。"]}
      else
        :skip
      end
    end
  end

  defmodule CityShisong do
    @moduledoc """
    扬州 茅十八的仇家「石松」（`d/city/npc/shisong.c` `init()`）：
    LPC 在 `init()`（玩家进入）里判两档，命中就 `call_out("kill_ob", 1, ob)`：

    1. 进来的是 `mao shiba`（茅十八本人）→「茅十八你这个反贼，今天终于逮到你了！」
    2. 玩家 `combat_exp > 150000` 且门派为「天地会」，且所在房间无 `no_fight`
       →「你这个天地会反贼，纳命来吧！」

    `set_leader(ob)`（跟随目标）未移植：跟随是玩家主动 `follow` 的行为，
    NPC 强行 set_leader 只会让它在玩家离开时到处乱走，与「原地开打」等效。
    `call_out` 的 1 秒延迟也略去 —— 立即开战，玩家感知一致。
    """
    alias Kantele.World.NpcActions.NpcAttack
    alias Kantele.World.NpcGreeting.PlayerState
    alias Kantele.World.Room

    def greet(npc, player) do
      cond do
        player.id in ["mao shiba", "player:mao_shiba"] or player.name == "茅十八" ->
          NpcAttack.kill_ob(npc, player)
          {:say, ["#{npc.name}说道：茅十八你这个反贼，今天终于逮到你了！"]}

        wanted?(player) ->
          NpcAttack.kill_ob(npc, player)
          {:say, ["#{npc.name}说道：你这个天地会反贼，纳命来吧！"]}

        true ->
          :skip
      end
    end

    defp wanted?(player) do
      stats = player.meta.stats

      (stats.combat_exp || 0) > 150_000 and PlayerState.family_name(player) == "天地会" and
        not no_fight?(player.room_id)
    end

    defp no_fight?(room_id) do
      case Room.get_state_by_id(room_id, "no_fight") do
        nil -> false
        false -> false
        0 -> false
        _ -> true
      end
    end
  end

  defmodule CityYanruyu do
    @moduledoc """
    扬州 颜如玉（`d/city/npc/yanruyu.c` `greeting()`）：
    玩家 `per < 20` 时招揽美容养颜的生意；否则不问候。

    ⚠️ **数据模型缺口**：本引擎没有建模 LPC 的 `per`（容貌）基础属性 ——
    `Kantele.Character.Stats` 只有 str/dex/con/int，`per` 仅存在于
    `Kantele.Character.Attributes.per/2` 的派生公式里（入参由调用方给）。
    因此这里读 `character.attributes` 的 `:per`/`"per"`，**缺省按 20 处理**
    （成年中性值）—— 宁可不问候，也不要对每个玩家无条件刷这句台词。
    等 `per` 落盘后本分支自动生效。
    """
    @default_per 20

    def greet(npc, player) do
      if per(player) < 20 do
        {:say, ["#{npc.name}说道：嘻嘻，这位{respect}要学美容养颜吗？学费很便宜哦。"]}
      else
        :skip
      end
    end

    defp per(player) do
      attrs = player.attributes || %{}
      Map.get(attrs, :per) || Map.get(attrs, "per") || @default_per
    end
  end

  defmodule Brothel do
    @moduledoc """
    妓院老鸨问候（`d/luoyang/npc/laobao.c`、`d/beijing/npc/laobaopo.c`、
    `d/city/npc/wei.c` 三家 `greeting()` 同构，仅房名/台词/踢人目标不同）。

    - `gender == "无性"`（太监）：辱骂一句 → `command("kick")` → 房间视讯
      「被<kicker>一脚踢出门外」→ `me->move(<门外>)` → 门外视讯
      「被人从<house>里踢了出来…」。位移由 `{:say, lines, {:teleport, room_id}}`
      的收尾动作触发（NPC 进程没有玩家 conn，见 `Kantele.Character.TeleportEvent`）。
    - 否则：和尚（`class == "bonze"`）两句（含西藏喇嘛典故）；女性三句
      （`say` + `sigh` + 儿子一句）；最后恒有一句「楼上楼下的姑娘们，客人来了！」。

    `command("sigh")` 按本项目惯例落成一句 emote 文本（同 `GaochangLiwenxiu`）。
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(npc, player, opts) do
      if PlayerState.gender(player) == "无性" do
        kick(npc, player, opts)
      else
        {:say, welcome(npc, player, opts)}
      end
    end

    defp kick(npc, player, opts) do
      house = opts[:house]

      lines = [
        "#{npc.name}说道：#{opts[:insult]}",
        {:vision, "#{player.name}被#{opts[:kicker]}一脚踢出门外。", nil, player.pid},
        {:vision, "#{player.name}被人从#{house}里踢了出来，#{opts[:landing]}", opts[:room_id], player.pid}
      ]

      {:say, lines, {:teleport, opts[:room_id]}}
    end

    defp welcome(npc, player, opts) do
      bonze = PlayerState.class(player) == "bonze"
      female = PlayerState.gender(player) == "女性"
      house = opts[:house]

      if bonze do
        [
          "#{npc.name}说道：呦，{respect}也来光顾我们#{house}啊。",
          "#{npc.name}说道：想当年我接过一个西藏喇嘛，他上床前一定要念经，一面念经，眼珠子就骨溜溜的瞧着我。"
        ]
      else
        []
      end ++
        if female do
          [
            "#{npc.name}说道：#{opts[:female_line]}",
            "#{npc.name}叹了口气。",
            "#{npc.name}说道：#{opts[:son_line]}"
          ]
        else
          []
        end ++
        ["#{npc.name}说道：楼上楼下的姑娘们，客人来了！"]
    end
  end

  defmodule GaochangWaer do
    @moduledoc """
    高昌 瓦耳拉齐（`d/gaochang/npc/waer.c` `greeting()`）：
    玩家身上有 `map`（`present("map", me)`）→ 喝道一句 + `kill_ob(me)`；
    否则 `command("sneer")`（嗤笑）。
    """
    alias Kantele.World.NpcActions.NpcAttack
    alias Kantele.World.RoomActions.Helpers

    def greet(npc, player) do
      if Helpers.carries?(player, "map") do
        NpcAttack.kill_ob(npc, player)
        {:say, [{:vision, "瓦耳拉齐喝道：居然敢到这里来撒野，给我受死吧！"}]}
      else
        {:say, ["#{npc.name}对你嗤笑了一声。"]}
      end
    end
  end

  defmodule MingjiaoMiaozuwushi do
    @moduledoc """
    明教 苗人巫士（`d/mingjiao/npc/miaozuwushi.c` `greeting()`）：
    见人就 `command("kill " + id)`（即 `kill_ob`），无台词。
    """
    alias Kantele.World.NpcActions.NpcAttack

    def greet(npc, player) do
      NpcAttack.kill_ob(npc, player)
      :skip
    end
  end

  defmodule WudangMengmian do
    @moduledoc """
    武当 蒙面人（`d/wudang/npc/mengmian.c` `greeting()`）：
    `all_inventory(environment())` 里所有活物逐个 `kill_ob`，再 `command("kill zhike")`。
    「所有活物」用房间角色快照实现（`Room.npc_characters_by_id/1`）；
    多杀的那记 `kill zhike` 已被前一步覆盖，不再单独发。
    """
    alias Kantele.World.NpcActions.NpcAttack
    alias Kantele.World.Room

    def greet(npc, _player) do
      npc.room_id
      |> Room.npc_characters_by_id()
      |> Enum.reject(fn occupant -> Map.get(occupant, :id) == npc.id end)
      |> Enum.filter(fn occupant -> is_pid(Map.get(occupant, :pid)) end)
      |> Enum.each(fn occupant -> NpcAttack.kill_ob(npc, occupant) end)

      :skip
    end
  end

  defmodule KunlunHezudao do
    @moduledoc """
    昆仑 何足道（`kungfu/class/kunlun/hezudao.c` `init()` + `greeting()`，GAP #758）：

        if (interactive(ob = this_player()) && ! is_fighting() && random(10) < 3) {
                remove_call_out("greeting");
                call_out("greeting", 1, ob);
        }
        void greeting(object ob) {
                if (! ob || environment(ob) != environment()) return;
                command("play jian-jia");
        }

    三个门：① 只对 interactive 玩家（本引擎此钩子本就只在玩家进屋触发）；
    ② NPC 不在战斗（fight）；③ `random(10) < 3`（30%）。满足则
    `command("play jian-jia")`。

    `play jian-jia` 走 `tanqin-jifa.c:play()`：何足道 jian-jia=320 +
    tanqin-jifa/2=160 → lvl=480 ≥ 300，命中最高档文案
    「摆好$n弹了一首蒹葭，宛若清溪流上心头，令人无酒自醉，却又似身至仙境，心灵空明。」
    `$N`=NPC，`$n`=手中所抱的琴（jwqin 焦尾琴）。以 `{:vision, ...}` 广播，
    `{npc}`/`{name}` 由 MoveEvent.render_greeting 渲染（这里是 NPC 弹琴，用 `{npc}`）。

    近似说明：LPC 的 `remove_call_out` + `call_out("greeting", 1, ob)` 是 1 拍
    （约 1 秒）的纯展示延迟 + 到期复查「玩家仍在 NPC 同房」。本引擎 greeting
    在玩家进屋当拍同步广播，无观测点依赖这 1 秒间隔；入住即时广播等价于
    「到期且仍在同房」。仅当玩家进屋后 1 秒内又离开这一竞态有差异，属可接受近似
    （与 #756 的持有者遍历近似同类，已显式记录，不冒充完全等价）。
    """

    alias Kantele.Character.Combat

    @play_text "{npc}摆好焦尾琴弹了一首蒹葭，宛若清溪流上心头，令人无酒自醉，却又似身至仙境，心灵空明。"

    def greet(npc, _player) do
      cond do
        fighting?(npc) -> :skip
        :rand.uniform(10) > 3 -> :skip
        true -> {:say, [{:vision, @play_text}]}
      end
    end

    # LPC !is_fighting()：NPC meta.combat.enemies 非空即战斗中。
    defp fighting?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.fighting?(combat)
    defp fighting?(_), do: false
  end

  defmodule XiakedaoLong do
    @moduledoc """
    侠客岛 龙岛主（`kungfu/class/xiakedao/long.c:69-93` GAP #802）：
    `init()` 满足 1/3 概率且 NPC 未在战斗时，才按进屋玩家 `combat_exp`
    选择一句打量台词。原文逐个标点照抄（低经验一句用 LPC 原文的 `”`）。
    """
    alias Kantele.World.NpcGreeting.XiakedaoDaozhu

    @low "龙岛主抬头望了你一眼，说道：”经验尚浅。”"
    @high "龙岛主瞟了你一眼，说道：“未到火候。”"

    def greet(npc, player), do: XiakedaoDaozhu.greet(npc, player, @low, @high)
  end

  defmodule XiakedaoMu do
    @moduledoc """
    侠客岛 木岛主（`kungfu/class/xiakedao/mu.c:73-97` GAP #802）：
    门控与龙岛主完全同构，仅说话人与台词中姓名不同。
    """
    alias Kantele.World.NpcGreeting.XiakedaoDaozhu

    @low "木岛主抬头望了你一眼，说道：”经验尚浅。”"
    @high "木岛主瞟了你一眼，说道：“未到火候。”"

    def greet(npc, player), do: XiakedaoDaozhu.greet(npc, player, @low, @high)
  end

  defmodule XiakedaoDaozhu do
    @moduledoc """
    两位岛主共用的 greeting 门序（LPC `long.c:69-93` / `mu.c:73-97`）：

        if (interactive(ob = this_player()) && ! is_fighting() && random(3) == 1)
                call_out("greeting", 1, ob);
        void greeting(object ob) {
                if (! ob || environment(ob) != environment()) return;
                if (ob->query("combat_exp") < 10000) say("<低经验文案>");
                else if (ob->query("combat_exp") < 100000) say("<中经验文案>");
        }

    逐条落地：① 本钩子只在玩家进屋时触发，等价 `interactive(this_player())`；
    ② `random(3) == 1` 即 1/3；③ `!is_fighting()` 读 `meta.combat`；
    ④ 10,000 / 100,000 两个阈值严格照抄，等于 10000 走「未到火候」、
    等于 100000 完全沉默。

    近似说明：LPC 的 `remove_call_out` + `call_out("greeting", 1, ob)` 提供
    1 拍延迟并在到期时复查玩家仍与 NPC 同房。本引擎在进屋当拍同步广播，
    入住即视为「到期且仍在同房」；这与 #758 何足道 greeting 的既有近似同类。
    """

    alias Kantele.Character.Combat

    @doc "按 LPC 门序返回 `{:say, [line]}` 或 `:skip`。"
    def greet(npc, player, low, high) do
      exp = combat_exp(player)

      cond do
        :rand.uniform(3) != 1 -> :skip
        fighting?(npc) -> :skip
        exp < 10_000 -> {:say, [low]}
        exp < 100_000 -> {:say, [high]}
        true -> :skip
      end
    end

    # LPC !is_fighting()：NPC meta.combat.enemies 非空即战斗中。
    defp fighting?(%{meta: %{combat: %Combat{} = combat}}), do: Combat.fighting?(combat)
    defp fighting?(_), do: false

    defp combat_exp(%{meta: %{stats: stats}}) when is_map(stats) do
      Map.get(stats, :combat_exp) || Map.get(stats, "combat_exp") || 0
    end

    defp combat_exp(_), do: 0
  end

  defmodule HuangheMazei do
    @moduledoc """
    黄河 马贼（`d/huanghe/npc/mazei.c` `init()` + `greeting()`）：

    LPC 原文：

        void init() {
            ::init();
            if (interactive(ob = this_player()) && (int)ob->query_temp("mazei")) {
                say("马贼对着你大吼：你竟敢不交！老子宰了你！\\n");
                remove_call_out("kill_ob");
                call_out("kill_ob", 1, ob);
            }
            if (interactive(ob) && !is_fighting() && !(int)ob->query_temp("mazei")) {
                remove_call_out("greeting");
                call_out("greeting", 1, ob);
            }
        }
        void greeting(object ob) {
            if (!ob || environment(ob) != environment()) return;
            say("马贼横刀当道，一声大喊：此山是我开，此树是我栽，若要从此过，留下买路财 !\\n");
            say("马贼说道：识相点儿，宝贝儿留下来就让你小子走！\\n");
            ob->set_temp("mazei", 1);
        }

    ex 侧把 `init()` 与 `greeting()` 合并到进屋问候派发：
    未持 `mazei` 标记 → 依次广播两句并给玩家设 `mazei=1`；
    已持标记 → 大吼并 kill_ob（交钱后由 `Kantele.World.HuangheMazeiAccept` 清标记）。
    LPC 原文 `accept_object` 误写成 `ob->delete_temp("mazei")`（ob 是钱币对象），
    本端口按意图在 `who`（玩家）身上清除，避免交钱后重进房仍被追杀。
    """

    alias Kantele.World.NpcActions.NpcAttack

    @temp_key "mazei"
    @kill_line "马贼对着你大吼：你竟敢不交！老子宰了你！"
    @greet_lines [
      "马贼横刀当道，一声大喊：此山是我开，此树是我栽，若要 从此过，留下买路财 !",
      "马贼说道：识相点儿，宝贝儿留下来就让你小子走！"
    ]

    def greet(npc, player) do
      if marked?(player) do
        NpcAttack.kill_ob(npc, player)
        {:say, [@kill_line]}
      else
        {:say, @greet_lines, {:trap_effects, [{:set_temp, @temp_key, 1}]}}
      end
    end

    defp marked?(%{meta: %{temp: temp}}) when is_map(temp) do
      Map.get(temp, @temp_key) not in [nil, 0, false]
    end

    defp marked?(_), do: false
  end

  defmodule QuanzhouHongmao do
    @moduledoc """
    赤嵌城 红毛鬼（`d/quanzhou/npc/hongmao.c` `greeting()`）：

    ```c
    if (stringp(startroom = query("startroom")) &&
        find_object(startroom) == environment())
    {
        say("红毛鬼抬手就是一枪，“砰”的一团火焰从枪口窜出。\\n");
        tell_object(ob, HIR "你躲避不及，只觉得伤口一痛。\\n" NOR);
        ob->receive_wound("qi", 90);
    } else
        say("红毛鬼瞪着你，看了半天。\\n");
    ```

    LPC 原文件并未给红毛鬼 `set("startroom")`，故默认恒走「瞪着看」分支；
    本 handler 保留条件分支，供 UCL 填入 `startroom` 后自动生效。
    """

    def greet(npc, _player) do
      meta = npc.meta || %{}
      startroom = Map.get(meta, :startroom) || Map.get(meta, "startroom")
      room_id = Map.get(npc, :room_id)

      if is_binary(startroom) and startroom != "" and startroom == room_id do
        {:say, ["红毛鬼抬手就是一枪，“砰”的一团火焰从枪口窜出。"],
         {:trap_effects, [{:text, "你躲避不及，只觉得伤口一痛。\n"}, {:wound, :qi, 90}]}}
      else
        {:say, ["红毛鬼瞪着你，看了半天。"]}
      end
    end
  end

  defmodule QingchengJia do
    @moduledoc """
    青城 贾人达（`d/qingcheng/npc/jia.c` `greeting()`）：
    按玩家性别分叉台词：女性 → 暧昧调戏；男性/其他 → 白眼骂人。

    LPC：
        void greeting(object ob) {
            if (ob->query("gender")=="女性")
                say("贾人达嬉皮笑脸道：这位花姑娘身材硬是要得。一张脸蛋嘛，
                却是钉鞋踏烂泥，翻转石榴皮，格老子好一张大麻皮！\n");
            else say("贾人达白了白眼：格老子的，你这兔儿爷骂谁？\n");
                return;
        }
    """
    alias Kantele.World.NpcGreeting.PlayerState

    def greet(npc, player) do
      if PlayerState.gender(player) == "女性" do
        {:say, ["#{npc.name}嬉皮笑脸道：这位花姑娘身材硬是要得。一张脸蛋嘛，却是钉鞋踏烂泥，翻转石榴皮，格老子好一张大麻皮！"]}
      else
        {:say, ["#{npc.name}白了白眼：格老子的，你这兔儿爷骂谁？"]}
      end
    end
  end

  defmodule SuzhouGongzi do
    @moduledoc """
    苏州 公子哥（`d/suzhou/npc/gongzi.c` `greeting()`）：
    只对女性玩家问候，两句随机调戏台词，男性玩家静默跳过。

    ```c
    if (!ob || environment(ob) != environment()) return;
    if (ob->query("gender") == "女性") {
        if (random(2) == 1)
            say(" 公子哥拧了一下" + ob->query("name") + "的脸蛋，一脸坏笑道：" +
                RANK_D->query_respect(ob) + "长得好象还很不赖嘛，陪我玩玩可好？\n");
        else
            say(" 公子哥一眼看到" + ob->query("name") + "顿时大乐：这位" +
                RANK_D->query_respect(ob) + "来得正好，走，乐乐去？\n");
    }
    ```
    """

    alias Kantele.World.NpcGreeting.PlayerState

    @lines [
      " 公子哥拧了一下{name}的脸蛋，一脸坏笑道：{respect}长得好象还很不赖嘛，陪我玩玩可好？\n",
      " 公子哥一眼看到{name}顿时大乐：这位{respect}来得正好，走，乐乐去？\n"
    ]

    def greet(_npc, player) do
      if PlayerState.gender(player) == "女性" do
        {:say, [Enum.random(@lines)]}
      else
        :skip
      end
    end
  end

  defmodule KunmingWusangui do
    @moduledoc """
    昆明 吴三桂（`d/kunming/npc/wusangui.c:43-64` `greeting()`）：

    ```c
    if (stringp(startroom = query("startroom")) && find_object(startroom) == environment())
    {
        say(CYN "吴三桂喝道：“什么人！居然敢擅闯本王府！”\\n\\n" NOR +
            HIR "只见吴三桂举手一抬，听得“轰”的一声，一团火焰从枪口窜出。\\n" NOR);
        tell_object(ob, HIR "你躲避不及，只觉胸口一阵剧疼，鲜血狂涌而出！\\n" NOR);
        ob->receive_wound("qi", 90);
    } else
        say(CYN "吴三桂瞪着你，磨了磨牙。\\n" NOR);
    ```

    LPC 原文件并未给吴三桂 `set("startroom")`，故实际恒走「瞪着你，磨了磨牙」；
    本 handler 保留 `startroom` 开枪分支（经 `{:trap_effects, ...}` 下发
    `{:text, ...}` + `{:wound, :qi, 90}`），供 UCL 填入 `startroom` 后自动生效。
    """

    def greet(npc, _player) do
      meta = npc.meta || %{}
      startroom = Map.get(meta, :startroom) || Map.get(meta, "startroom")
      room_id = Map.get(npc, :room_id)

      if is_binary(startroom) and startroom != "" and startroom == room_id do
        {:say,
         [
           "吴三桂喝道：“什么人！居然敢擅闯本王府！”\n\n",
           "只见吴三桂举手一抬，听得“轰”的一声，一团火焰从枪口窜出。"
         ],
         {:trap_effects,
          [
            {:text, "你躲避不及，只觉胸口一阵剧疼，鲜血狂涌而出！\n"},
            {:wound, :qi, 90}
          ]}}
      else
        {:say, ["吴三桂瞪着你，磨了磨牙。"]}
      end
    end
  end

  defmodule WudangBaibian do
    @moduledoc """
    武当 百变道人（`d/wudang/npc/baibian.c` `init()` / `pretending()`）：

    见玩家则随机选择三种行为之一：
      0: grin + pretend + exert recover
      1: hi + exert heal + exert recover
      2: stare + 互相 fight_ob

    LPC 门控：目标必须是 userp 且在同房；NPC 不在战斗；目标非巫师；目标有
    技能映射。本 handler 仅落为房间广播台词（命令执行层 `grin/pretend/exert`
    暂不建模），随机池逐字保留。
    """
    def greet(_npc, player) do
      cond do
        not userp?(player) ->
          :skip

        wizard?(player) ->
          :skip

        true ->
          case :rand.uniform(3) do
            1 ->
              {:say,
               [
                 "{npc}对着{name}咧嘴一笑，装模作样地模仿起{name}的样子来。",
                 "{npc}深深地吸了口气，运功调息，恢复了些许精力。"
               ]}

            2 ->
              {:say,
               [
                 "{npc}冲{name}打了个招呼。",
                 "{npc}运功疗伤，又调息片刻，精神看起来好多了。"
               ]}

            _ ->
              {:say,
               [
                 "{npc}瞪着{name}，目光如电。",
                 "{npc}大喝一声：今日便领教领教你的高招！"
               ]}
          end
      end
    end

    defp userp?(%{meta: %{combat: combat}}) when is_map(combat) do
      Map.get(combat, :player, false)
    end

    defp userp?(_), do: false

    defp wizard?(%{meta: %{wizard: true}}), do: true
    defp wizard?(_), do: false
  end

  defmodule BaituoMenwei do
    @moduledoc """
    白驼山门卫（`d/baituo/npc/menwei.c::greeting`）：

        if (check_family(ob, "欧阳世家")) {
                say(CYN "门卫笑吟吟地道：这位" + RANK_D->query_respect(ob) +
                    CYN "您辛苦了，快请进吧。\\n" NOR);
                return;
        }
        if ((int)ob->query("shen") > 200) {
                say(CYN "门卫两眼一瞪道：这位" + RANK_D->query_respect(ob) +
                    CYN "你是来找麻烦的吧？\\n");
        }
    """

    @family_line "门卫笑吟吟地道：这位{respect}您辛苦了，快请进吧。"
    @shen_line "门卫两眼一瞪道：这位{respect}你是来找麻烦的吧？"

    def greet(_npc, player) do
      cond do
        check_family?(player, "欧阳世家") ->
          {:say, [@family_line]}

        shen(player) > 200 ->
          {:say, [@shen_line]}

        true ->
          :skip
      end
    end

    # LPC inherit/char/npc.c::check_family：family_name == fam 或
    # （无 family_name 且 born_name == fam）。
    defp check_family?(player, fam) do
      family = player_meta(player, :family)
      family_name = if is_map(family), do: Map.get(family, :family_name) || Map.get(family, :name)
      born_name = player_meta(player, :born_name) || player_meta(player, :born_family)

      cond do
        family_name == fam -> true
        is_nil(family_name) and born_name == fam -> true
        true -> false
      end
    end

    defp shen(player) do
      stats = player_meta(player, :stats)
      value = if is_map(stats), do: Map.get(stats, :shen) || Map.get(stats, "shen")
      value || 0
    end

    defp player_meta(%{meta: meta}, key) when is_map(meta),
      do: Map.get(meta, key) || Map.get(meta, Atom.to_string(key))

    defp player_meta(_, _), do: nil
  end

  # #59 kaifeng 烧香老太（`d/kaifeng/npc/oldwomen.c::greeting`）：
  # 房间内有「香」时跪拜念词；否则对玩家叮嘱恭敬菩萨。
  defmodule KaifengOldWomen do
    @moduledoc """
    开封 烧香老太（`d/kaifeng/npc/oldwomen.c::greeting`）：

    房间内有「香」物品时，恭敬地向香跪倒，嘴里念念有词；
    否则对玩家道：对菩萨要恭敬，要敬重鬼神。
    """
    alias Kantele.World.Room

    def greet(npc, _player) do
      case npc.room_id do
        nil ->
          :skip

        rid when is_binary(rid) ->
          case has_incense?(rid) do
            true ->
              {:say, ["#{npc.name}恭敬地向香跪倒，嘴里念念有词。"]}

            false ->
              {:say, ["#{npc.name}对你道：对菩萨要恭敬，要敬重鬼神。"]}
          end

        _ ->
          :skip
      end
    rescue
      _ -> :skip
    end

    defp has_incense?(room_id) do
      case Room.snapshot(room_id) do
        %{items: items} when is_list(items) ->
          Enum.any?(items, fn item ->
            id = Map.get(item, :item_id) || Map.get(item, :id) || ""
            name = Map.get(item, :name) || ""
            String.contains?(id, "xiang") or String.contains?(name, "香")
          end)

        _ ->
          false
      end
    rescue
      _ -> false
    end
  end

  # #59 kaifeng 知客僧（`d/kaifeng/npc/zhike.c::greeting`）：
  # 玩家是乞丐时挥袖驱逐；否则请去大殿上香。
  defmodule KaifengZhike do
    @moduledoc """
    开封 知客僧（`d/kaifeng/npc/zhike.c::greeting`）：

    玩家 id 为「qi gai」（乞丐）时，对着挥袖喝其离开；
    否则请施主到大殿上香。
    """
    def greet(npc, player) do
      cond do
        player.id in ["qi gai", "player:qi gai"] or player.name == "乞丐" ->
          {:say, ["#{npc.name}对着你连连挥袖：去，去去，一边去！"]}

        true ->
          {:say, ["#{npc.name}说道：施主请到大殿上香。"]}
      end
    rescue
      _ -> :skip
    end
  end

  # #62 侠客岛弟子一/二（`d/xiakedao/npc/dizi1.c`、`dizi2.c`）：
  #     if (!stringp(query("startroom"))) return;
  #     room = find_object(query("startroom"));
  #     if (!ob || environment(ob) != environment() || environment() != room) return;
  #     switch (random(2)) { ... }
  #
  # LPC 的 startroom 由 npcd.c 的 place() 写入；dongmen/shanmen 通过 room
  # objects 克隆弟子时并未设置 startroom，故原版这两句在正常情况下不会触发。
  # 本 handler 保留 startroom 条件分支，UCL 填入 startroom 后自动生效。
  defmodule XiakedaoDizi do
    def greet(npc, _player, [first, second]) do
      meta = Map.get(npc, :meta) || %{}
      startroom = Map.get(meta, :startroom) || Map.get(meta, "startroom")

      if is_binary(startroom) and startroom != "" and startroom == npc.room_id do
        {:say, [Enum.random([first, second])]}
      else
        :skip
      end
    end
  end

  defmodule XiakedaoDizi1 do
    @moduledoc "`d/xiakedao/npc/dizi1.c::greeting`（迎宾馆弟子）。"
    alias Kantele.World.NpcGreeting.XiakedaoDizi

    def greet(npc, player) do
      XiakedaoDizi.greet(npc, player, [
        "侠客岛弟子说道：这位{respect}，快请到迎宾馆中歇歇脚吧。",
        "侠客岛弟子恭手说道：这位{respect}，岛主正在等你呢。"
      ])
    end
  end

  defmodule XiakedaoDizi2 do
    @moduledoc "`d/xiakedao/npc/dizi2.c::greeting`（山门弟子）。"
    alias Kantele.World.NpcGreeting.XiakedaoDizi

    def greet(npc, player) do
      XiakedaoDizi.greet(npc, player, [
        "侠客岛弟子说道：这位{respect}，欢迎欢迎。",
        "侠客岛弟子恭手说道：这位{respect}，小弟这厢有礼了。"
      ])
    end
  end

  defmodule XiakedaoDizi3 do
    @moduledoc """
    `d/xiakedao/npc/dizi3.c::greeting`（石门弟子）：

    `room = find_object("/d/xiakedao/shimen"); if (!ob || environment(ob) != environment()
    || environment() != room) return; message_vision("侠客岛弟子说道：洞内有...", this_object());`
    """
    @text "侠客岛弟子说道：洞内有二十四座石室，各位可请随意来去取用，看得\n厌了，可到洞外散心，一应饮食，石室内均有置备，各位随意取用，不\n必客气。\n"

    def greet(npc, _player) do
      if npc.room_id == "xiakedao:shimen" do
        {:say, [{:vision, @text}]}
      else
        :skip
      end
    end
  end

  defmodule XiakedaoXiaoer2 do
    @moduledoc "`d/xiakedao/npc/xiaoer2.c::greeting`（小店店小二，随机两句）。"

    def greet(_npc, _player) do
      {:say,
       [
         Enum.random([
           "店小二笑咪咪地说道：这位{respect}，进来喝杯茶，歇歇腿吧。",
           "店小二用脖子上的毛巾抹了抹手，说道：这位{respect}，请进请进。"
         ])
       ]}
    end
  end

  defmodule HuashanRenYingying do
    @moduledoc """
    #64 华山任盈盈（`d/huashan/npc/ren-yingying.c:59-85` `init()`/`greeting()`/`goway()`）：

    ```c
    void init() {
        ::init();
        if (interactive(ob = this_player()) && !is_fighting()) {
            remove_call_out("greeting");
            call_out("greeting", 2, ob);
        }
    }
    void greeting(object ob) {
        say("任盈盈微微叹了口气：“不知道我的令狐大哥在何方?\\n");
        if (((int)ob->query_dex()>=25) && ((int)ob->query_int()>=25))
        {
            tell_object(ob,"任盈盈说道：请你务必找到我令狐大哥.\\n");
            ob->set("marks/feng-qingyang",1);
        }
        tell_object(ob,"任盈盈所完这句话，飘然隐去.\\n");
        call_out("goway",10);
    }
    void goway(){ destruct(this_object()); }
    ```

    房间广播 + `dex >= 25 && int >= 25` 时私发托付并设置持久标记
    `marks/feng-qingyang`；最后 10 秒后结束 NPC 进程对应 LPC `goway()`。
    延迟 2 秒的 `call_out("greeting", 2, ob)` 在交互体验上等价立即问候。
    """

    alias Kantele.Character.Stats

    @say "任盈盈微微叹了口气：“不知道我的令狐大哥在何方?\n"
    @ask "任盈盈说道：请你务必找到我令狐大哥.\n"
    @vanish "任盈盈所完这句话，飘然隐去.\n"
    @mark "marks/feng-qingyang"

    def greet(npc, player) do
      stats = (player.meta && player.meta.stats) || %{}

      dex =
        Stats.query_dex(%Stats{
          dex: Map.get(stats, :dex) || 0,
          skills: Map.get(stats, :skills) || %{}
        })

      effects =
        if dex >= 25 and Stats.int(stats) >= 25 do
          [{:set_mark, @mark, 1}, {:text, @ask}]
        else
          []
        end

      schedule_goway(npc)

      {:say, [@say], {:trap_effects, effects ++ [{:text, @vanish}]}}
    end

    # LPC `call_out("goway", 10)` → `destruct(this_object())`：
    # 用一次性 Task 延时结束 NPC 进程，避免玩家进程收到无法处理的裸消息。
    defp schedule_goway(%{pid: pid}) when is_pid(pid) do
      Task.start(fn ->
        Process.sleep(10_000)
        if Process.alive?(pid), do: Process.exit(pid, :shutdown)
      end)
    end

    defp schedule_goway(_), do: :ok
  end
end
