defmodule Kantele.Character.Commands do
  @moduledoc false

  use Kalevala.Character.Command.Router, scope: Kantele.Character

  module(ChannelCommand) do
    parse("general", :general, fn command ->
      command |> spaces() |> text(:text)
    end)

    # LPC channeld.c 频道动词（dbg 例外见下）。路由顺序在先的同 module 内先匹配；
    # 每个带参版用 `spaces() |> text(:text)`，要求至少一个空格（裸动词走 bare 版，
    # LPC 空 arg → "..."）。动词边界靠空格天然分隔：`chatmsg x` 不会被字面量
    # "chat" 吞掉（parse_fun 要求空格）。bare 版用 eos() 收尾精确匹配整词，
    # 防止 `chat` 吞 `chatmsg` 这类更长动词（Router.parse/3 不查 leftover）。
    #
    # dbg：LPC 表里只有 debug 频道，没有 dbg 动词（dbg 在 LPC 里是巫师命令）。
    # 这里不注册 dbg，避免与既有 debug 命令冲突。
    #
    # 注意顺序：
    # - `inter*`/`rultra*` 的表情版必须在 speak 版之后注册？speak 版用空格分隔，
    #   `inter* smile` 输入里第一段是 "inter*"，speak 的 parsep 需要空格紧跟
    #   "inter"，`*` 不满足，所以先到无妨；但为保持 LPC 分发直觉，表情版写在先。
    # - `waidi*` 不注册：WaidiCommand 是 EX 的 on/off 子命令模型（非 LPC tune），
    #   它的 `waidi* <text>` 语义与 LPC 频道表情不同，保留既有行为。

    # ---- 频道表情：verb* emote [target]（LPC do_channel 的 emote 分支）----
    parse("chat*", :chat_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("rumor*", :rumor_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("sing*", :sing_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("ic*", :ic_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("party*", :party_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("family*", :family_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("ultra*", :ultra_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("inter*", :inter_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("sys*", :sys_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("wiz*", :wiz_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("debug*", :debug_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("rultra*", :rultra_emote, fn command ->
      command |> spaces() |> text(:text)
    end)

    # ---- 频道发言：verb <text> ----
    parse("chat", :chat, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("rumor", :rumor, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("sing", :sing, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("bill", :bill, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("ic", :ic, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("party", :party, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("family", :family, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("ultra", :ultra, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("inter", :inter, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("sys", :sys, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("wiz", :wiz, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("debug", :debug, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("rultra", :rultra, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("shout", :shout, fn command ->
      command |> spaces() |> text(:text)
    end)

    # ---- 裸动词（空发言 → "..."，eos() 精确匹配防长动词吞词）----
    parse("chat", :chat_bare, fn command -> command |> eos() end)
    parse("rumor", :rumor_bare, fn command -> command |> eos() end)
    parse("sing", :sing_bare, fn command -> command |> eos() end)
    parse("bill", :bill_bare, fn command -> command |> eos() end)
    parse("ic", :ic_bare, fn command -> command |> eos() end)
    parse("party", :party_bare, fn command -> command |> eos() end)
    parse("family", :family_bare, fn command -> command |> eos() end)
    parse("ultra", :ultra_bare, fn command -> command |> eos() end)
    parse("inter", :inter_bare, fn command -> command |> eos() end)
    parse("sys", :sys_bare, fn command -> command |> eos() end)
    parse("wiz", :wiz_bare, fn command -> command |> eos() end)
    parse("debug", :debug_bare, fn command -> command |> eos() end)
    parse("rultra", :rultra_bare, fn command -> command |> eos() end)
    parse("shout", :shout_bare, fn command -> command |> eos() end)
  end

  module(WaidiCommand) do
    parse("waidi", :run, fn command ->
      command |> spaces() |> word(:action)
    end)
  end

  module(InvasionCommand) do
    parse("invasion", :run)
  end

  module(CloseCommand) do
    parse("close", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("关", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(OpenCommand) do
    parse("open", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("开", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    # 明教油布包（d/mingjiao/obj/bag.c）的三个动词同义
    parse("unpack", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("dakai", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  # LPC cmds/std/attack.c 首行即 `write("该指令暂时关闭！\n"); return 1;`，
  # 其后的驯兽攻击逻辑是死代码；EX 只保留同文案占位，维持 LPC 命令表一一对应。
  module(AttackCommand) do
    parse("attack", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("attack", :run_bare)
  end

  module(DelayedCommand) do
    parse("delay", :run, fn command ->
      command |> spaces() |> text(:parse)
    end)
  end

  module(DrinkCommand) do
    parse("drink", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("heal", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("喝药", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    # 带参中文别名靠必需空格自然分词：喝某个东西不会误触喝?
    parse("喝", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(KaoCommand) do
    parse("kao", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("烤", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(FireCommand) do
    parse("fire", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("点火", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("生火", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(FillCommand) do
    parse("fill", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("灌水", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(EatCommand) do
    parse("eat", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    # 带参中文别名靠必需空格自然分词（"吃东西"不会误触 eat）
    parse("吃", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(EmoteCommand) do
    parse("emote", :broadcast, fn command ->
      command |> spaces() |> text(:text)
    end)

    parse("emotes", :list)

    # 表情名直用（数据在 data/emotes.ucl，新增表情需在此同步注册）
    parse("smile", :smile)

    parse("wave", :wave)

    parse("frown", :frown)

    parse("haha", :haha)
  end

  module(FemoteCommand) do
    parse("femote", :run, fn command ->
      command |> spaces() |> text(:keyword)
    end)
  end

  module(EnableCommand) do
    # LPC enable.c：无参列当前映射、? 列种类表、两段式 usage+skill。
    # text(:rest) 收整串，命令层按 LPC sscanf 两段拆分（多词时 LPC
    # sscanf 仍成功取前两段，rest 截断）；裸 `enable`/`jifa` 落 run_bare。
    parse("enable", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("enable", :run_bare)

    parse("jifa", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("jifa", :run_bare)
  end

  module(FightCommand) do
    parse("kill", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("hit", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("fight", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    # 中文别名：杀掉 必须先于 杀 注册（先注册先匹配）
    parse("杀掉", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("杀", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(HaltCommand) do
    parse("halt", :run)
  end

  module(FleeCommand) do
    parse("flee", :run)
    parse("逃跑", :run)
  end

  module(HuntCommand) do
    parse("hunt", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("猎", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("打猎", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(WimpyCommand) do
    # 裸 wimpy 显示当前阈值（wimpy_command.ex show_setting/1）
    parse("wimpy", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("自动逃跑", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(SurrenderCommand) do
    parse("surrender", :run)
    parse("投降", :run)
  end

  module(GiveCommand) do
    parse("give", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("给", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(CutCommand) do
    parse("cut", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("cut", :run_bare)
  end

  module(DescribeCommand) do
    parse("describe", :run, fn command ->
      command |> spaces() |> text(:description)
    end)

    parse("描述", :run, fn command ->
      command |> spaces() |> text(:description)
    end)
  end

  module(WhistleCommand) do
    parse("whistle", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("xiao", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(SummonCommand) do
    parse("summon", :run, fn command ->
      command |> spaces() |> text(:item)
    end)
  end

  # LPC cmds/usr/findwp.c：无参列出可寻找物品，带参接整段物品 ID。
  module(FindwpCommand) do
    parse("findwp", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:item))
    end)
  end

  module(FollowCommand) do
    parse("follow", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("跟随", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(RecallCommand) do
    parse("recall", :run)
    parse("回城", :run)
  end

  module(RidetoCommand) do
    parse("rideto", :run, fn command ->
      command |> spaces() |> text(:place)
    end)
  end

  module(FeedCommand) do
    parse("feed", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("喂养", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(FingerCommand) do
    parse("finger", :run, fn command ->
      command |> spaces() |> text(:name)
    end)

    parse("finger", :list)

    parse("查找", :run, fn command ->
      command |> spaces() |> text(:name)
    end)

    parse("查找", :list)
  end

  module(HpCommand) do
    parse("hp", :run)

    parse("气", :run, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)
  end

  module(HelpCommand) do
    parse("help", :show, fn command ->
      command |> spaces() |> text(:topic)
    end)

    parse("帮助", :show, fn command ->
      command |> spaces() |> text(:topic)
    end)

    parse("help", :index)
    parse("帮助", :index)
  end

  module(CommandsCommand) do
    parse("commands", :run)
    parse("命令", :run)
  end

  module(ItemCommand) do
    parse("drop", :drop, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("get", :get, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    # 中文别名（A8/N1）：拿/捡 → get
    parse("拿", :get, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("捡", :get, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("put", :put, fn command ->
      command |> spaces() |> text(:item) |> string(" in ") |> text(:target)
    end)
  end

  module(HideCommand) do
    parse("hide", :run, fn command ->
      command |> spaces() |> text(:item)
    end)
  end

  module(JialiCommand) do
    parse("jiali", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("enforce", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(InfoCommand) do
    parse("info", :run)
  end

  module(InventoryCommand) do
    parse("i", :run, [], fn combinator ->
      combinator
      |> ignore(lookahead_not(utf8_char([?a..?z, ?A..?Z])))
    end)

    parse("inv", :run, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("inventory", :run)
  end

  module(DetailCommand) do
    # 带参版声明在前（先尝试），裸 `detail` 才落到 run_bare
    parse("detail", :run, fn command ->
      command
      |> spaces()
      |> optional(
        repeat(utf8_char([{:not, ?\s}]))
        |> reduce({List, :to_string, []})
        |> unwrap_and_tag(:rest)
      )
    end)

    parse("detail", :run_bare)
  end

  module(BackpackCommand) do
    parse("store", :store, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("store", :store_bare)

    parse("take", :take, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("take", :take_bare)

    parse("背包", :list)
  end

  module(Look2Command) do
    # 详细查看（LPC cmds/std/look2.c）。
    #
    # ⚠️ 必须注册在 LookCommand **之前**：路由按注册顺序「先到先得」，而
    # `parse("look", :run_bare)` 只匹配字面量 "look" 且**不检查词边界**，
    # 输入 "look2" 会被它吃掉（leftover "2" 被忽略）。先把 "look2" 登记上，
    # 裸 look2 才落到 Look2Command。
    #
    # 带参版用 `text(:rest)` 抓整串（要支持 "look2 剑 of me" 的 of 语法），
    # `spaces()` 要求至少一个空格，所以裸 "look2" 落到 run_bare。
    parse("look2", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("look2", :run_bare)
  end

  module(LookCommand) do
    # 带参版声明在前（先尝试），裸 look/看 才落到 run_bare。
    # 带参用 `text(:rest)` 抓整串（P0-4，LPC look.c）：要支持
    # `look 剑 of me` 的 of 语法、两字以上目标名与远望方向。
    parse("look", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("look", :run_bare)

    parse("watch", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("watch", :run_bare)

    # 单字母命令需带词边界断言，否则会前缀误吃 learn 等长命令
    # （路由按注册顺序先到先得）
    parse("l", :run_bare, [], fn combinator ->
      combinator
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z]))
    end)

    # 看：look 忽略参数，边界保证 "看书" 不误触（A8/N1）
    parse("看", :run_bare, [], fn combinator ->
      combinator
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)
  end

  module(ListCommand) do
    parse("list", :run, fn command ->
      command |> spaces() |> text(:name)
    end)

    parse("list", :bare)
  end

  # 店铺查询/巫师管理（LPC cmds/usr/shop.c）；注册在裸 `shop` 之前，
  # 保证 `shop open 扬州` 带参形式先命中。
  module(ShopAdminCommand) do
    parse("shop", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("shop", :bare)
    parse("listshop", :run)
  end

  # ---- 玩家店铺系统（S3 店主命令）----
  module(StockCommand) do
    parse("stock", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("进货", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(UnstockCommand) do
    parse("unstock", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("出货", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(ModifyCommand) do
    parse("modify", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("改价", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(JiezhangCommand) do
    parse("jiezhang", :run)
    parse("reckoning", :run)
    parse("结账", :run)
  end

  module(InviteCommand) do
    parse("invite", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    # LPC waiter.c init(): ("invite", "vip")
    parse("vip", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("请客", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(BanCommand) do
    parse("ban", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("禁止", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ShopOwnerBanCommand) do
    # LPC waiter.c init(): ("ban", "unwelcome",)
    parse("unwelcome", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(BuyCommand) do
    parse("buy", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("买", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(AbandonCommand) do
    parse("abandon", :run, fn command ->
      command |> spaces() |> word(:skill)
    end)

    parse("fangqi", :run, fn command ->
      command |> spaces() |> word(:skill)
    end)

    parse("放弃", :run, fn command ->
      command |> spaces() |> word(:skill)
    end)
  end

  module(LearnCommand) do
    parse("learn", :run, fn command ->
      command |> spaces() |> word(:skill) |> spaces() |> text(:name)
    end)

    parse("学", :run, fn command ->
      command |> spaces() |> word(:skill) |> spaces() |> text(:name)
    end)
  end

  module(PracticeCommand) do
    parse("practice", :run, fn command ->
      command |> spaces() |> word(:skill)
    end)

    parse("练", :run, fn command ->
      command |> spaces() |> word(:skill)
    end)
  end

  module(SanCommand) do
    parse("san", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("san", :run_bare)
  end

  module(ImbueCommand) do
    parse("imbue", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("imbue", :run_bare)
  end

  module(EnchaseCommand) do
    parse("enchase", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("enchase", :run_bare)
  end

  module(CombineCommand) do
    parse("combine", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("combine", :run_bare)
  end

  module(ResearchCommand) do
    parse("research", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("research", :run_bare)

    parse("yanjiu", :yanjiu_run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("yanjiu", :run_bare)
  end

  module(MapCommand) do
    parse("map", :run)
  end

  # A5：area 坐标地图命令入口（cmds/usr/area.c / cmds/arch/sa.c）
  module(AreaCommand) do
    parse("area", :run)
  end

  module(SaCommand) do
    parse("sa", :run, [], fn command ->
      # 同方向命令的词边界：防止 "say" 被 "sa" 吞掉（实测会误路由到 SaCommand）。
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
      |> spaces()
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  # 列出当前房间里能用的交互命令（房间 / NPC / 物品），无参数命令
  module(HintsCommand) do
    parse("hints", :run)
    parse("交互", :run)
    parse("提示", :run)
  end

  module(MoveCommand) do
    # LPC cmds/std/go.c：go <任意方向名> 与直接方向动词共用同一套移动引擎。
    # 带参版在前，裸 go 落到 :go_bare 以输出 LPC 的「你要往哪个方向走？」。
    parse("go", :go, fn command ->
      command |> spaces() |> word(:direction)
    end)

    parse("go", :go_bare)

    # 英文方向（A8/N1）：全词与单字母别名都加词边界，防止 "say"/"eat" 之类被吞成移动
    parse("north", :north, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("south", :south, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("east", :east, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("west", :west, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("up", :up, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("down", :down, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("n", :north, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("s", :south, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("e", :east, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("w", :west, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("u", :up, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("d", :down, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 中文方向别名（A8/N1）：单字加词边界，防止 "北上" 之类被吞成移动
    parse("北", :north, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("南", :south, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("西", :west, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("东", :east, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("上", :up, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("下", :down, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 斜向/组合方向（drive_command 复用同一套 atom）
    parse("northeast", :northeast, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("northwest", :northwest, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("southeast", :southeast, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("southwest", :southwest, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("northup", :northup, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("southup", :southup, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("eastup", :eastup, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("westup", :westup, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("northdown", :northdown, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("southdown", :southdown, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("eastdown", :eastdown, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("westdown", :westdown, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 中文斜向别名
    parse("东北", :northeast, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("西北", :northwest, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("东南", :southeast, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("西南", :southwest, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 特殊方向：enter/out/in/climb
    parse("enter", :enter, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("out", :out, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("in", :go_in, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("climb", :climb, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("爬", :climb, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("进入", :enter, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("出去", :out, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("进去", :go_in, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 自定义方向名（LPC 允许任意字符串做方向）：擂台/渡船/建房三子区/柳溪/靶场。
    # 缺了它们这些方向在房间里显示得出来、却打不出（"What?"）。
    # parse/3 是编译期宏，只能逐个展开，不能放进 for。
    parse("leitai", :leitai, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("river", :river, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("dule", :dule, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("caihong", :caihong, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("panlong", :panlong, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("yangzhou", :yangzhou, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 八卦阵的八个卦名方向
    #
    # 原 LPC（/d/shaolin/bagua*.c）直接用「乾兑坎坤巽离艮震」当出口方向名，
    # elias 的 key 只收 ASCII，早期转换时这 64 条出口被跳过、数据侧先用拼音
    # 还原（scripts/restore_bagua_exits.py）。现在出口名已改回**汉字**（LPC 原样），
    # `look` 显示的就是 `Exits: 乾 坤 震 巽 坎 离 艮 兑`。
    #
    # 指令两种写法都认（汉字与拼音各注册一条，都指向同一个 MoveCommand 函数）：
    #   * 拼音那侧必须带 lookahead_not —— `li` 与 `list`/`liuxi`、`gen` 与
    #     `general` 前缀相同，靠它消歧（与 `n` vs `north` 同一机制）
    #   * 汉字是单字，不需要消歧
    #
    # 没用 Router 的 `aliases:` 选项：它与自定义 parse_fun 组合时会生成
    # 非法的引用（invalid quoted expression），所以这里显式写两条。
    #
    # 这些不是东南西北，而是八卦阵的走法，阵法判定在 check_dirs 里，
    # 所以**不**映射成 nw/ne 之类，免得把「阵法走法」误导成「方位」。
    parse("乾", :qian)

    parse("qian", :qian, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("兑", :dui)

    parse("dui", :dui, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("坎", :kan)

    parse("kan", :kan, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("坤", :kun)

    parse("kun", :kun, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("巽", :xun)

    parse("xun", :xun, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("离", :li)

    parse("li", :li, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("艮", :gen)

    parse("gen", :gen, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("震", :zhen)

    parse("zhen", :zhen, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    # 华山石门六洞（原 LPC 用 hole1..hole6，方向名带数字过不了 elias 的 key 语法，
    # 数据侧改名为 hole_a..hole_f，见 scripts/restore_hole_exits.py）
    parse("hole_a", :hole_a, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("hole_b", :hole_b, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("hole_c", :hole_c, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("hole_d", :hole_d, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("hole_e", :hole_e, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)

    parse("hole_f", :hole_f, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)
  end

  module(PerformCommand) do
    parse("perform", :run, fn command ->
      command |> spaces() |> text(:action)
    end)
  end

  module(ExertCommand) do
    parse("exert", :run, fn command ->
      command |> spaces() |> word(:function)
    end)
  end

  module(ExerciseCommand) do
    parse("exercise", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("dazuo", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("打坐", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(QuitCommand) do
    parse("quit", :run)
  end

  module(ReloadCommand) do
    parse("recompile", :recompile)
    parse("reload", :reload)
  end

  module(ReplyCommand) do
    parse("reply", :run, fn command ->
      command |> spaces() |> text(:text)
    end)
  end

  module(ScoreCommand) do
    parse("score", :run, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)
  end

  module(WieldCommand) do
    parse("wield", :wield, fn command ->
      command |> spaces() |> word(:item_name)
    end)

    parse("wear", :wear, fn command ->
      command |> spaces() |> word(:item_name)
    end)

    parse("unwield", :unwield, fn command ->
      command |> spaces() |> word(:item_name)
    end)

    # 中文别名（A8/N1）：穿 → wear
    #
    # `remove` / `脱` 不在这里注册：LPC cmds/std/remove.c 是独立命令（带
    # `remove all` 与 present()/worn 双重门控），统一交给 RemoveCommand。
    # WieldCommand.remove/2 仍保留为共享的单件脱卸实现。
    parse("穿", :wear, fn command ->
      command |> spaces() |> word(:item_name)
    end)
  end

  module(SayCommand) do
    parse("say", :run, fn command ->
      command
      |> spaces()
      |> optional(
        repeat(
          choice([
            symbol("@") |> word(:at) |> spaces(),
            symbol(">") |> word(:adverb) |> spaces()
          ])
        )
      )
      |> text(:text)
    end)
  end

  module(TellCommand) do
    parse("tell", :run, fn command ->
      command
      |> spaces()
      |> word(:name)
      |> spaces()
      |> text(:text)
    end)
  end

  module(VersionCommand) do
    parse("version", :run)
  end

  module(UptimeCommand) do
    parse("uptime", :run)
  end

  module(MudinfoCommand) do
    parse("mudinfo", :run)
  end

  module(WhisperCommand) do
    parse("whisper", :run, fn command ->
      command
      |> spaces()
      |> word(:name)
      |> spaces()
      |> text(:text)
    end)
  end

  module(WhoCommand) do
    parse("who", :run, [], fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
    end)
  end

  module(WizlistCommand) do
    parse("wizlist", :run)
  end

  module(AskCommand) do
    parse("ask", :run, fn command ->
      command |> spaces() |> word(:name) |> spaces() |> text(:keyword)
    end)

    parse("问", :run, fn command ->
      command |> spaces() |> word(:name) |> spaces() |> text(:keyword)
    end)
  end

  module(ApprenticeCommand) do
    parse("apprentice", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("拜师", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(MakeloveCommand) do
    parse("makelove", :run, fn command ->
      command |> spaces() |> word(:arg)
    end)
  end

  module(DetachCommand) do
    parse("detach", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("detach", :run_bare)

    parse("tuoli", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("tuoli", :run_bare)

    parse("叛师", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("叛师", :run_bare)
  end

  module(ExpellCommand) do
    parse("expell", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("kaichu", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  # LPC cmds/wiz/{chblk,unchblk}.c：巫师直接封锁/开放某玩家频道（含离线）。
  module(ChblkCommand) do
    parse("chblk", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(UnchblkCommand) do
    parse("unchblk", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(PaiCommand) do
    parse("pai", :run)

    # 门派 单字"门"易误触，用全词
    parse("门派", :run)
  end

  module(WorldStatusCommand) do
    parse("world_status", :run)
  end

  module(LoadallCommand) do
    parse("loadall", :run)
  end

  # ---- 技能进阶（Batch 1: LPC cmds/skill/） ----

  module(SkillsCommand) do
    parse("skills", :run)
    parse("myskill", :run)
    parse("技能", :run)
    parse("我的技能", :run)
  end

  module(SkillCommand) do
    parse("skill", :run, fn command ->
      command |> spaces() |> text(:skill_name)
    end)
  end

  module(CheckskillCommand) do
    parse("checkskill", :run, fn command ->
      command |> spaces() |> text(:skill)
    end)

    parse("查技能", :run, fn command ->
      command |> spaces() |> text(:skill)
    end)
  end

  module(PrepareCommand) do
    parse("prepare", :run, fn command ->
      command |> spaces() |> text(:action)
    end)

    parse("备招", :run, fn command ->
      command |> spaces() |> text(:action)
    end)

    parse("bei", :run, fn command ->
      command |> spaces() |> text(:action)
    end)
  end

  # ---- 精力养成（Batch 2: LPC cmds/skill/） ----

  module(RespirateCommand) do
    parse("respirate", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("tuna", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("吐纳", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("炼精", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(JingzuoCommand) do
    parse("jingzuo", :run)
    parse("静坐", :run)
  end

  module(ClosedCommand) do
    parse("closed", :run, fn command ->
      command
      |> spaces()
      |> text(:rest)
    end)

    parse("closed", :run_bare)

    parse("闭关", :run, fn command ->
      command
      |> spaces()
      |> text(:rest)
    end)

    parse("闭关", :run_bare)
  end

  module(StudyCommand) do
    parse("study", :run, fn command ->
      command |> spaces() |> text(:parse)
    end)

    parse("yanjiu", :run, fn command ->
      command |> spaces() |> text(:parse)
    end)

    parse("研习", :run, fn command ->
      command |> spaces() |> text(:parse)
    end)

    parse("读书", :run, fn command ->
      command |> spaces() |> text(:parse)
    end)
  end

  # ---- 个性化/组队/坐骑（Batch 6）----

  module(SaveCommand) do
    parse("save", :run)
    parse("存档", :run)
  end

  # 裸命令要能命中（有 run/2 的 _params 兜底），参数一律用 optional。
  module(NickCommand) do
    parse("nick", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("昵称", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(ColorCommand) do
    parse("color", :run)
    parse("颜色", :run)
  end

  # 裸 `option` / `选项` 用于列出当前设定，参数必须可选；
  # 若写成必需的 spaces()+text(:rest)，裸命令会 parse 失败 → "What?"。
  module(OptionCommand) do
    parse("option", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("选项", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(TitleCommand) do
    parse("title", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("头衔", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(AliasCommand) do
    parse("alias", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("别名", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(NoteCommand) do
    parse("note", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("便笺", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("笔记", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(Quest2Command) do
    parse("quest2", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("quest2", :run_bare)

    parse("任务日志", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("任务日志", :run_bare)
  end

  module(QuestCommand) do
    # LPC cmds/usr/quest.c：裸 quest 显示任务状态，quest <NPC> 领师门任务，quest cancel 取消
    parse("quest", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("myquest", :run)
    parse("任务", :run)
    parse("我的任务", :run)
  end

  module(AskQuestCommand) do
    parse("ask_quest", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("cancel_quest", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("问任务", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("取消任务", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  # 钱庄存取：带参形式先注册，裸 "bank" 才落到 :show 查余额
  module(BankCommand) do
    parse("bank", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("银行", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("银行", :show)
    parse("bank", :show)

    # LPC 的银行 NPC 把子命令注册成**独立顶层动词**
    # （`add_action("do_deposit","cun")` 等），玩家直接输 `cun 10 银`。
    # 这里补上这批动词，全部转调上面的既有实现（见 BankCommand 的别名段）。
    # 只补全局命令表里**没有**的：`check`/`score`/`hp` 已是全局命令，不动。
    parse("cun", :cun, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("deposit", :deposit_cmd, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("qu", :qu, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("withdraw", :withdraw_cmd, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("convert", :convert_cmd, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("duihuan", :duihuan, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("transfer", :transfer_cmd, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("zhuan", :zhuan, fn command ->
      command |> spaces() |> text(:rest)
    end)

    # 裸动词：text/2 要求 min: 1，无参时落到这里，打 LPC 的用法提示。
    #
    # 两个必须注意的点：
    # 1. 函数名要与带参形式不同 —— parse 宏按 `parsep_<verb>_<fun>` 生成函数，
    #    同 verb 同 fun 注册两次会因默认参数重复定义而编译失败。
    # 2. **必须加 `eos()`** —— Router.parse_text/4 不要求 leftover 为空，所以
    #    只写字面量的裸注册会前缀匹配掉更长的动词：`qu` 会抢走 `quanjia`（劝架）
    #    和 `quest`。eos() 要求输入到词尾，才等价于「只匹配这一个词」。
    parse("cun", :cun_bare, fn command -> command |> eos() end)
    parse("deposit", :deposit_bare, fn command -> command |> eos() end)
    parse("qu", :qu_bare, fn command -> command |> eos() end)
    parse("withdraw", :withdraw_bare, fn command -> command |> eos() end)
    parse("convert", :convert_bare, fn command -> command |> eos() end)
    parse("duihuan", :duihuan_bare, fn command -> command |> eos() end)
    parse("transfer", :transfer_bare, fn command -> command |> eos() end)
    parse("zhuan", :zhuan_bare, fn command -> command |> eos() end)

    # 查帐：LPC do_check 不收参数
    parse("chazhang", :chazhang, fn command -> command |> eos() end)
  end

  # 变卖/估价：接 Kantele.Npc.Dealer（do_value/do_sell）
  module(SellCommand) do
    parse("sell", :sell, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("卖", :sell, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("变卖", :sell, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("value", :value, fn command ->
      command |> spaces() |> text(:item_name)
    end)

    parse("估价", :value, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(RideCommand) do
    parse("ride", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("qi", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("骑马", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(UnrideCommand) do
    parse("unride", :run)
    parse("xia", :run)
    parse("下马", :run)
  end

  module(SuicideCommand) do
    parse("suicide", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("自杀", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(TuneCommand) do
    parse("tune", :run, fn command ->
      command |> spaces() |> word(:channel)
    end)

    parse("tune", :run_bare, fn command ->
      command
    end)
  end

  module(TeamCommand) do
    parse("team", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("组队", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    # tt 是队伍会话，必须带发言内容，保持必需参数
    parse("tt", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(BeepCommand) do
    parse("beep", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(TouxiCommand) do
    parse("touxi", :run, fn command ->
      command |> spaces() |> word(:name)
    end)

    parse("偷袭", :run, fn command ->
      command |> spaces() |> word(:name)
    end)
  end

  module(BrothersCommand) do
    parse("brothers", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("兄弟", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(SwearCommand) do
    parse("swear", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(RightCommand) do
    parse("right", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(RefuseCommand) do
    parse("refuse", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(EngageCommand) do
    parse("engage", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(AccedeCommand) do
    parse("accede", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(DivorceCommand) do
    parse("divorce", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(JifenCommand) do
    parse("jifen", :run)
    parse("积分", :run)
  end

  module(HatredCommand) do
    parse("hatred", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("hatred", :run_bare)

    parse("仇人", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("仇人", :run_bare)
  end

  module(NewsCommand) do
    parse("news", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(PkdCommand) do
    parse("pkd", :run)
  end

  module(SchemeCommand) do
    parse("scheme", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("scheme", :run_bare)

    parse("计划", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("计划", :run_bare)
  end

  # W2 运营/活动命令（Task #8）。immortal/admin 门在命令模块内按 LPC 校验。
  module(WizardOperationsCommand) do
    # 词边界：recover 后紧跟字母数字时让位给 recovermud（LPC cmds/arch/recovermud.c）
    parse("recover", :recover, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("flyto", :flyto, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("cpemote", :cpemote, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("edemote", :edemote, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("rnemote", :rnemote, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("giftall", :giftall, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("giveall", :giveall, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("msg", :msg, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("profile", :profile, fn command ->
      command |> optional(word(NimbleParsec.empty(), :arg))
    end)

    parse("query", :query, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  # W3 安全管理命令（Task #8）。`ban` 已由更早注册的 BanCommand 承担，
  # 由该模块按 arch 权限分流到 SecurityCommand.ban/2，保留店铺黑户别名。
  module(SecurityCommand) do
    parse("kickout", :kickout, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  # W1 巫师日常排查命令（Task #8）。LPC 权限门：
  # - arch: examine / find / findusr
  # - wizard: status1 / ilist / ulist / whohave / cost / weight / ff / qload
  # findusr 必须注册在 find 之前，避免同前缀吞词。
  module(WizardDiagnosticsCommand) do
    parse("examine", :examine, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("findusr", :findusr, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:name))
    end)

    parse("find", :find, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("status1", :status1, fn command ->
      command |> optional(word(NimbleParsec.empty(), :arg))
    end)

    parse("ilist", :ilist, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse("ulist", :ulist)
    parse("qload", :qload)

    parse("whohave", :whohave, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:id))
    end)

    parse("cost", :cost, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:cmd))
    end)

    parse("weight", :weight, fn command ->
      command |> optional(word(NimbleParsec.empty(), :action))
    end)

    parse("ff", :ff, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(SystemCommand) do
    parse("system", :run)
  end

  module(TianshuCommand) do
    parse("tianshu", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("tianshu", :run_bare)

    parse("天书", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)

    parse("天书", :run_bare)
  end

  module(Score2Command) do
    parse("score2", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(TopCommand) do
    parse("top", :run, fn command ->
      command |> spaces() |> word(:category)
    end)
  end

  # LPC top2.c / topp.c 的 arg 是「命令之后的整段文字」（family | league）。
  # 用 optional + text 让裸命令与带参共用一条规则；text 而非 word，是为了让
  # `top2 league 多余` 整体落入无效参数分支（Router 会忽略 leftover，用 word
  # 会被误判成合法的 league 榜）。
  module(Top2Command) do
    parse("top2", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:category))
    end)
  end

  module(ToppCommand) do
    parse("topp", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:category))
    end)
  end

  module(LeagueCommand) do
    parse("league", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("帮派", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(TimeCommand) do
    parse("time", :run)
    parse("时间", :run)
  end

  # 游戏记录（LPC cmds/usr/record.c）：无参看自己，带参为巫师看他人。
  module(RecordCommand) do
    parse("record", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:name))
    end)

    parse("记录", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:name))
    end)
  end

  module(ClsCommand) do
    parse("cls", :run)
  end

  module(MissCommand) do
    parse("miss", :run, fn command ->
      command |> spaces() |> word(:item)
    end)
  end

  module(BjtimeCommand) do
    parse("bjtime", :run)
  end

  module(AssistCommand) do
    parse("assist", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(BegCommand) do
    parse("beg", :run, fn command ->
      command
      |> spaces()
      |> word(:coin)
      |> spaces()
      |> string("from")
      |> spaces()
      |> text(:target)
    end)
  end

  module(CheckCommand) do
    parse("check", :run, fn command ->
      command |> spaces() |> word(:target)
    end)

    parse("dating", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(AnswerCommand) do
    parse("answer", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(AcceptCommand) do
    parse("accept", :run)
  end

  module(VoteCommand) do
    parse("vote", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(DrugCommand) do
    parse("drug", :run, fn command ->
      command
      |> spaces()
      |> word(:poison)
      |> spaces()
      |> string("in")
      |> spaces()
      |> word(:target)
    end)
  end

  # 这些命令的 run/2 需要 %{"rest" | "target"}。裸 parse/2 只产出
  # %{"command" => ...}，参数永远到不了实现（此前 push/hand/talk/ansuan 的
  # 带参分支全是死代码）。统一改成 optional(spaces + text(...))：
  # 裸命令仍能命中、带参则把命令之后的整段文字交下去。
  module(PushCommand) do
    parse("push", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(HandCommand) do
    parse("hand", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(TalkCommand) do
    parse("talk", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(AnsuanCommand) do
    parse("ansuan", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(StayCommand) do
    parse("stay", :run)
  end

  module(ReleaseCommand) do
    parse("release", :run)
  end

  module(ComeCommand) do
    parse("come", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:target))
    end)
  end

  module(TrainCommand) do
    parse("train", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:target))
    end)
  end

  module(StopCommand) do
    parse("stop", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:target))
    end)
  end

  module(WashCommand) do
    parse("wash", :run, fn command ->
      command |> spaces() |> text(:target)
    end)
  end

  module(SearchCommand) do
    parse("search", :run)
  end

  module(RemoveCommand) do
    # LPC remove.c 的 arg 是「命令之后的整段文字」；用 optional + text 让
    # 裸 `remove` 与 `remove <物品>` 共用一条规则（同名 parse 函数不可重复注册）。
    # 裸命令落到 run/2 的「你要脱掉什么？」，带参走 remove all / 单件脱卸。
    parse("remove", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:item_name))
    end)

    # 中文别名（A8/N1）：脱 → remove
    parse("脱", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:item_name))
    end)
  end

  module(StealCommand) do
    parse("steal", :run, fn command ->
      command
      |> spaces()
      |> word(:item)
      |> spaces()
      |> string("from")
      |> spaces()
      |> word(:target)
    end)
  end

  module(GuardCommand) do
    parse("guard", :run, fn command ->
      command |> spaces() |> text(:target)
    end)
  end

  # LPC special.c 的参数是整段文字（特技名 + 可选参数，或巫师查看的玩家 ID）。
  module(SpecialCommand) do
    parse("special", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(PourCommand) do
    parse("pour", :run, fn command ->
      command
      |> spaces()
      |> word(:poison)
      |> spaces()
      |> string("in")
      |> spaces()
      |> word(:target)
    end)
  end

  # A8 词边界：`to` 必须接空白或行尾，否则 "touch"/"top" 会被 `string("to")` 前缀吞掉
  # （Router.parse_text 忽略 leftover）。沿用 ScoreCommand 的 lookahead_not 约定。
  module(ToCommand) do
    parse("to", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9, 0x4E00..0x9FFF]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  # LPC stab.c / touch.c 的 arg 是命令之后的整段物品名（含空格的中文名也要接到）。
  # 裸 parse/2 只产出 %{"command" => ...}，带参分支会成死代码，故统一 optional + text。
  module(TouchCommand) do
    parse("touch", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(StabCommand) do
    parse("stab", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  # LPC apply.c 的 arg 是整段物品名（含空格），与 stab/touch 同形。
  module(ApplyCommand) do
    parse("apply", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  # LPC skip.c：skip / skip all / . 读取接收方 temp["tell_list"] 缓冲。
  module(SkipCommand) do
    parse("skip", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)

    parse(".", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  # LPC cmds/usr/idle.c：发呆神功，让目标玩家无法说话一段时间。
  module(IdleCommand) do
    parse("idle", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(LiuxiCommand) do
    parse("liuxi", :run)
    parse("柳溪", :run)
  end

  # 擂台开关（LPC d/city/leitai.c 的 do_lclose / do_lopen，都要求 wiz_level >= 3）
  # module 名字由 Router 按 @scope=Kantele.Character 自动补全，不需要 alias。
  module(ArenaCommand) do
    # 参数用 optional 而不是 word：LPC 里 `lclose`（不带 here）是被接受的，
    # 然后由 do_lclose 自己回「如果你要关闭擂台，请输入(lclose here)。」
    # 而 word/2 要求 min: 1，裸 `lclose` 会直接解析失败 -> 玩家看到的是
    # 「What?」而不是那句提示。
    # 参数的取法照抄 detail 命令那套 optional + unwrap_and_tag
    # （word/2 是靠管道传 parser 的，不能写成 optional(word(:arg))）
    parse("lclose", :run, fn command ->
      command
      |> spaces()
      |> optional(
        repeat(utf8_char([{:not, ?\s}]))
        |> reduce({List, :to_string, []})
        |> unwrap_and_tag(:arg)
      )
    end)

    # 光有 optional 还不够：`spaces()` 本身要求至少一个空白，所以裸 `lclose`
    # 会在 optional 之前就失败。`detail` 命令也是这么处理的 ——
    # 另加一条 run_bare 作为兜底（见上面 detail 的两行 parse）。
    parse("lclose", :run_bare)

    parse("lopen", :lopen, fn command ->
      command
      |> spaces()
      |> optional(
        repeat(utf8_char([{:not, ?\s}]))
        |> reduce({List, :to_string, []})
        |> unwrap_and_tag(:arg)
      )
    end)

    parse("lopen", :lopen_bare)
  end

  module(SecularizeCommand) do
    parse("secularize", :run)
    parse("huansu", :run)
    parse("还俗", :run)
  end

  module(SemoteCommand) do
    parse("semote", :run)
  end

  module(WenxuanCommand) do
    parse("wenxuan", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(PurchaseCommand) do
    parse("purchase", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(PayCommand) do
    parse("pay", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("付", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(DaubCommand) do
    parse("daub", :run, fn command ->
      command
      |> spaces()
      |> word(:poison)
      |> spaces()
      |> string("on")
      |> spaces()
      |> text(:target)
    end)
  end

  module(SetCommand) do
    # 注意：关键字 "set" 是 "setsk" 的前缀。Kalevala 路由器按关键字前缀匹配且忽略
    # 残留输入，故裸 "setsk" 会被 "set" 抢解析。此处加 `lookahead_not` 词边界：
    # "set" 之后必须是空格或行尾，否则该命令不匹配，让 "setsk" 有机会被解析。
    parse("set", :run, fn command ->
      command
      |> lookahead_not(utf8_string([not: ?\s], min: 1))
      |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(UnsetCommand) do
    parse("unset", :run, fn command ->
      command |> spaces() |> text(:key)
    end)
  end

  module(PasswdCommand) do
    parse("passwd", :run)
  end

  module(IdCommand) do
    parse("id", :run)
  end

  module(CookCommand) do
    parse("cook", :run, fn command ->
      command |> spaces() |> text(:dish_name)
    end)
  end

  module(DriveCommand) do
    parse("drive", :run, fn command ->
      command |> spaces() |> word(:vehicle) |> spaces() |> word(:direction)
    end)

    parse("赶车", :run, fn command ->
      command |> spaces() |> word(:vehicle) |> spaces() |> word(:direction)
    end)
  end

  module(MakeCommand) do
    parse("make", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(SleepCommand) do
    parse("sleep", :run)
    parse("睡觉", :run)
  end

  module(AuctionCommand) do
    parse("auction", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  module(BaitanCommand) do
    parse("baitan", :run, fn command ->
      command |> spaces() |> text(:rest)
    end)
  end

  # K2 - 战斗辅助
  module(BerserkCommand) do
    parse("berserk", :run)
    parse("baofa", :run)
  end

  module(JingxiuCommand) do
    parse("jingxiu", :run)
  end

  module(PiqueCommand) do
    parse("pique", :run)
    parse("jianu", :run)
  end

  module(PersuadeCommand) do
    parse("persuade", :run)
    parse("quanjia", :run)
  end

  module(RecruitCommand) do
    parse("recruit", :run)
    parse("shou", :run)
  end

  module(CrattackCommand) do
    parse("crattack", :run)
  end

  module(SpattackCommand) do
    parse("spattack", :run)
  end

  module(AnimaoutCommand) do
    parse("animaout", :run)
  end

  module(DeathCommand) do
    parse("death", :run)
  end

  # K3 - 造物/修炼
  module(BurningCommand) do
    parse("burning", :run)
    parse("fenu", :run)
  end

  module(BreakupCommand) do
    parse("breakup", :run)
  end

  module(FuseCommand) do
    parse("fuse", :run, fn command ->
      command
      |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(ShowCommand) do
    parse("show", :run, fn command ->
      command
      |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(DeriveCommand) do
    parse("derive", :run)
  end

  module(SynCommand) do
    parse("syn", :run)
  end

  module(YanlianCommand) do
    parse("yanlian", :run)
  end

  module(ZhuneiliCommand) do
    parse("注内力", :run)
  end

  module(ForgeCustomizeCommand) do
    parse("name", :run_name, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("desc", :run_desc, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("wieldmsg", :run_wieldmsg, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("unwieldmsg", :run_unwieldmsg, fn command ->
      command |> spaces() |> text(:rest)
    end)

    parse("finish", :run_finish)
    parse("完成", :run_finish)
  end

  module(DiscardCommand) do
    parse("discard", :run, fn command ->
      command |> spaces() |> text(:item_name)
    end)
  end

  module(GotoCommand) do
    parse("goto", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(WhoamiCommand) do
    parse("whoami", :run)
  end

  module(NodieCommand) do
    parse("nodie", :run)
  end

  module(MemCommand) do
    parse("mem", :run)
  end

  module(LogCommand) do
    parse("log", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(LocalcmdsCommand) do
    parse("localcmds", :run)
  end

  module(HomeCommand) do
    parse("home", :run)
  end

  module(WhorideCommand) do
    parse("whoride", :run)
  end

  module(PromoteCommand) do
    parse("promote", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(CopyskillCommand) do
    parse("copyskill", :run, fn command ->
      command |> spaces() |> text(:arg)
    end)
  end

  module(WhereCommand) do
    parse("where", :run)
  end

  module(Who1Command) do
    parse("who1", :run)
  end

  module(Who2Command) do
    parse("who2", :run)
  end

  module(Who3Command) do
    parse("who3", :run)
  end

  module(CloneCommand) do
    parse("clone", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(DestCommand) do
    parse("dest", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  module(UpdateCommand) do
    parse("update", :run, fn command ->
      command |> spaces() |> word(:target)
    end)
  end

  # W3 arch重度命令 (14个stubs - 需对象系统)
  module(BuildCommand) do
    parse("build", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(CallCommand) do
    # `call` 是 `callouts` 的前缀：加词边界，"callouts" 不被 "call" 吞掉。
    # 同 SetCommand/setsk 的处理（commands.ex `set` 段）。
    parse("call", :run, fn command ->
      command
      |> lookahead_not(utf8_string([not: ?\s], min: 1))
      |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(SmashCommand) do
    parse("smash", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(PossessCommand) do
    parse("possess", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(ThrowCommand) do
    parse("throw", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(VarCommand) do
    parse("var", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(SetskCommand) do
    parse("setsk", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(PurgeCommand) do
    parse("purge", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(RestoreCommand) do
    parse("restore", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(RegisterCommand) do
    parse("register", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(RebootCommand) do
    parse("reboot", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(ShutdownCommand) do
    parse("shutdown", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(GrantCommand) do
    parse("grant", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(ChangeuserCommand) do
    parse("changeuser", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(DuelCommand) do
    parse("duel", :run, fn command -> command |> spaces() |> word(:name) end)
    parse("决斗", :run, fn command -> command |> spaces() |> word(:name) end)
  end

  module(HorseCommand) do
    parse("horse", :run, fn command ->
      command |> spaces() |> word(:name) |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("买马", :run, fn command ->
      command |> spaces() |> word(:name) |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)

    parse("buy_mount", :run, fn command ->
      command |> spaces() |> word(:name) |> optional(spaces(NimbleParsec.empty()) |> text(:rest))
    end)
  end

  module(PwdCommand) do
    parse("pwd", :run)
  end

  module(CdCommand) do
    parse("cd", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(LsCommand) do
    parse("ls", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CatCommand) do
    parse("cat", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(MoreCommand) do
    parse("more", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(MkdirCommand) do
    parse("mkdir", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(RmCommand) do
    parse("rm", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(MvCommand) do
    parse("mv", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(StatusCommand) do
    parse("status", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CpCommand) do
    parse("cp", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EvalCommand) do
    parse("eval", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ClearCommand) do
    # `clear` 是 `cleartemp` 的前缀：加词边界，"cleartemp" 不被 "clear" 吞掉。
    parse("clear", :run, fn command ->
      command
      |> lookahead_not(utf8_string([not: ?\s], min: 1))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(FcryptCommand) do
    parse("fcrypt", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(FCommand) do
    # 词边界：f 后紧跟字母数字时让位给 free（LPC cmds/arch/free.c）
    parse("f", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(SpCommand) do
    # 词边界：sp 后紧跟字母数字时让位给 spy（LPC cmds/arch/spy.c）
    parse("sp", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(TongjiCommand) do
    parse("tongji", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(AuthCommand) do
    parse("auth", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CacheCommand) do
    parse("cache", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CheckuserCommand) do
    parse("checkuser", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ChklogCommand) do
    parse("chklog", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(DumpCommand) do
    parse("dump", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(GuileiCommand) do
    parse("guilei", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(LinuxCommand) do
    parse("linux", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ReclaimCommand) do
    parse("reclaim", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(RinemoteCommand) do
    parse("rinemote", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(TelnetCommand) do
    parse("telnet", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(UpdateallCommand) do
    parse("updateall", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(UpdateiCommand) do
    parse("updatei", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EditCommand) do
    parse("edit", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(WizardCommand) do
    parse("wizard", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CommandCommand) do
    parse("command", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EnterworldCommand) do
    parse("enterworld", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(GetenvCommand) do
    parse("getenv", :run)
  end

  module(InputCommand) do
    parse("input", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(SetenvCommand) do
    parse("setenv", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(MobileCommand) do
    parse("mobile", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(MudlistCommand) do
    # 词边界：mudlist 后紧跟字母数字时让位给 mudlist2（LPC cmds/usr/mudlist2.c）
    parse("mudlist", :run, fn command ->
      command
      |> lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))
      |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(Mudlist2Command) do
    parse("mudlist2", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CostCommand) do
    parse("cost", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CpemoteCommand) do
    parse("cpemote", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EdemoteCommand) do
    parse("edemote", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(BlockadeCommand) do
    parse("blockade", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(BoardCommand) do
    parse("board", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CalloutsCommand) do
    parse("callouts", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ChangenameCommand) do
    parse("changename", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ChildCommand) do
    parse("child", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ChineseCommand) do
    parse("chinese", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CleanupCommand) do
    parse("cleanup", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CleartempCommand) do
    parse("cleartemp", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(CmdCommand) do
    parse("cmd", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ConfigCommand) do
    parse("config", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(DataCommand) do
    parse("data", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(DualCommand) do
    parse("dual", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EndlogCommand) do
    parse("endlog", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(ExamineCommand) do
    parse("examine", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(FindCommand) do
    parse("find", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(FindusrCommand) do
    parse("findusr", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(FreeCommand) do
    parse("free", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(GetidCommand) do
    parse("getid", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(KickoutCommand) do
    parse("kickout", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(OverviewCommand) do
    parse("overview", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(P2Command) do
    parse("p2", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(QdelCommand) do
    parse("qdel", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(QinfoCommand) do
    parse("qinfo", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(RecovermudCommand) do
    parse("recovermud", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(RehashCommand) do
    parse("rehash", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(SpyCommand) do
    parse("spy", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(Status1Command) do
    parse("status1", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(WhichCommand) do
    parse("which", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(WizlockCommand) do
    parse("wizlock", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(EfunCommand) do
    parse("efun", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end

  module(TestCommand) do
    parse("test", :run, fn command ->
      command |> optional(spaces(NimbleParsec.empty()) |> text(:arg))
    end)
  end
end
