defmodule Kantele.Character.PlayerMeta do
  @moduledoc """
  Specific metadata for a character in Kantele

  - `coins` 铜钱（A10/N2 货币；运行态在 meta，落盘 character_metadata.coins）
  - `family` 师徒/门派 `%{name: "柳溪派", master_id: ..., master_name: ...}`（A11/N5 v0）
  - `wimpy` 自动逃跑阈值（0-80，0 关闭；cmds/usr/wimpy.c）
  - `leader` 跟随对象 `%{id, name, pid}`（cmds/std/follow.c；运行态）
  - `followers` 跟随者列表 `[%{id, name, pid}]`（运行态，不落盘）
  - `carrying` 背着/抱着的**非活体角色**列表（运行态，不落盘）。对应 LPC
    `cmds/std/get.c::do_get` 的 `obj->move(me)`（角色对象进背包）与
    `cmds/std/drop.c::do_drop` 的 `obj->move(environment(me))`。
    条目结构见 `Kantele.Character.Carry`；该字段同时是 LPC
    `deep_inventory(me)` 的门派来源 —— `Kantele.World.Room` 的守卫
    （`guarder`）要靠它判断「有没有背着他派的人上门」。
  - `nickname` 昵称（cmds/usr/nick.c；落盘 metadata.nickname）
  - `title` 玩家头衔（cmds/usr/title.c 玩家展示层；落盘）
  - `character` 人格/天性（LPC `query("character")`，如 "光明磊落"/"国士无双"；poison.c valid_learn 门槛；落盘 character_metadata.personality，仅转世时由 `Reborn` 置「国士无双」）
  - `guilty` 戒律违犯计数（LPC `query("guilty")`；杀僧/食肉等破戒 +1，0=清净；落盘 character_metadata.guilty，由 `Precepts` 写入）
  - `option` 界面选项位图 `%{"brief_room" => 1, ...}`（cmds/usr/option.c；落盘）
  - `alias_commands` 自定义别名 `%{"sc" => "score", ...}`（cmds/usr/alias.c；落盘）
  - `team` 队伍 `%{id, leader_pid, members: [%{id, name, pid}]}`（cmds/std/team.c；运行态）
  - `riding` 座骑（运行态）：`%{instance_id, item_id, name}` 或缺省 nil（cmds/std/ride.c）
  - `bag` 背包内容 `[%{file,name,id,amount}]`（feature/user_storage.c；落盘 metadata.bag）
  - `spouse` 配偶（S3 engage/accede/divorce.c）：`%{id, name}` 或缺省 nil（落盘 metadata.spouse）
  - `schedule` 个人计划（S4 scheme.c）：文本串或缺省 nil（落盘 metadata.schedule）
  - `short_desc` 角色当前姿态短描述（LPC `inherit/char/char.c::set_short_desc/1`：
    如吐纳“正坐在地下吐纳炼精。”，非空时 `short()` 显示为「名字+short_desc」，
    压过含头衔/昵称的默认行）。运行态、不落盘；房间 look 渲染时经 Trim 保留
    （见下方 trim 清单）。
  - `env` 环境变量（cmds/usr/set.c 简化版）：`%{key => value}`（运行态，不落盘）
  - `tianshu_books` 天书收集（S4 tianshu.c）：`%{书名 => 1}` 已完成表或缺省 nil（落盘 metadata.tianshu_books）
  - `jifen` 积分（S4 jifen.c）：整数或缺省 nil（落盘 metadata.jifen）
  - `channels` 收听频道列表（LPC `query("channels")`，channeld.c/tune.c；
    开口说话自动 tune；落盘 metadata.channels）
  """

  defstruct [
    :reply_to,
    :vitals,
    :stats,
    :combat,
    :coins,
    :family,
    :wimpy,
    :leader,
    :nickname,
    :title,
    :character,
    :password,
    :option,
    :alias_commands,
    :team,
    :riding,
    :team_pending,
    # LPC inherit/char/char.c 的实例变量 short_desc（运行态，不落盘）。
    short_desc: nil,
    temp: %{},
    env: %{},
    followers: [],
    # 背着的非活体角色（LPC 角色对象进背包）。运行态、不落盘。
    # 必须进 `Meta.trim` 保留清单：房间侧守卫（`Room` 的 `build_guarder_opts`）
    # 要读 `mover.meta.carrying` 做 `deep_inventory` 门派检查。
    carrying: [],
    damage: %{},
    attack_killer: [],
    attack_want_kills: [],
    attack_enemy: [],
    attack_next_action: nil,
    attack_default_object: nil,
    attack_default_function: nil,
    attack_competitor: nil,
    override: %{},
    quests: nil,
    bank_coins: nil,
    bag: nil,
    league: nil,
    brothers: nil,
    stall: nil,
    shop_stock: nil,
    spouse: nil,
    schedule: nil,
    tianshu_books: nil,
    jifen: nil,
    # LPC `query("channels")`：tune 开关 + 说话自动 tune 的收听频道列表，
    # 落盘 character_metadata.channels，重登恢复。默认空表（老存档无此键时恢复为空）。
    channels: [],
    guilty: 0,
    marks: %{},
    pill_cooldowns: %{},
    # 拱猪持久统计（inherit/room/pigroom.c after_hand）：
    # pig_played：参与局数；pig_score：累计盘分；pig_head：当猪次数。
    pig_played: 0,
    pig_score: 0,
    pig_head: 0,
    # 注册问答是否完成（首登判定，决定登录落点/控制器）；从 DB setup_done 恢复
    setup_done: false
  ]

  defimpl Kalevala.Meta.Trim do
    # 保留清单说明（两处 defimpl 的字段需求不同）：
    #
    #   vitals  战斗/显示必需
    #   stats   valid_leave 条件 `me->query_skill("force") < 500` 等要读技能等级
    #   family  门派相关条件（born_family / family/family_name）
    #   temp    会话态：`query_temp`（客栈 rent_paid、战斗 marks 等）
    #   env     LPC set() 属性仓库：`query("...")`
    #   aliases LPC present/get/ask 的 id 表匹配依据（NonPlayerMeta 专用）
    #   combat  战斗状态（Kantele.Character.Combat）：room.ex `victim.meta.combat`
    #           需读取判断是否正在战斗；裁掉会 KeyError。
    #   coins   铜钱：room.ex `victim.meta.coins` 需读取判断乞讨目标是否有钱；
    #           裁掉会 KeyError。
    #   option  个人界面选项（cmds/usr/option.c）：Room.LookEvent 要读
    #           `option["map_hidden"]` 决定是否显示区域小地图。该字段很小且已落盘，
    #           不保留会让开关在房间侧恒为「未设定」。
    #   quests  任务日志（LPC `QUEST_D->hasQuest()` 的 look「！」标记依赖）。
    #   marks   剧情/任务标记（LPC `query("story/xxx")`、`query("can_learn/xxx")`）。
    #           LPC 里**任何**对象都能对玩家 `query("story/xxx")`，所以
    #           `adm/daemons/story/*.c` 的 `select_character` 才能在守护进程里筛人；
    #           ex 的 `Presence.track/1` 存的是 trim 后的角色，裁掉 marks 会让剧情
    #           守护进程读不到标记（`!$1->query("story/sanfenjian")` 恒真），
    #           从而把已获剧情的人重复选中。该字段是一个小 map，代价可接受。
    #   carrying 背着的非活体角色（`cmds/std/get.c` 角色对象进背包）。
    #           房间侧 `Room.build_guarder_opts/3` 要读 `mover.meta.carrying`
    #           复刻 LPC `deep_inventory(me)` 的门派检查（「背着他派的人上门」）；
    #           裁掉会让该检查恒为空。列表通常为空或一两项，代价可接受。
    #   spouse / brothers / league 社会关系（LPC `query("couple/id")`、
    #           `is_brother()`、`query("league/league_name")`）：房间侧
    #           `look2 <人物>` 要读**被看者**的这三项来输出「夫妻 / 结义 /
    #           同盟」关系行（`cmds/std/look2.c` L776-808）。三个字段都是
    #           小 map / 小列表，代价可接受。
    #   short_desc 姿态短描述：房间 look 渲染被看者行时读（LPC
    #           `inherit/char/char.c::short()`），裁掉则吐纳/炼药姿态
    #           永远显示不出来。单个字符串，代价可接受。
    #
    # 这些字段都会被**房间侧**读到：移动事件的 character、房间 state 的 characters
    # 都经过 `Kalevala.Character.Conn.private/1`（= Meta.trim）。裁掉它们会导致
    # valid_leave 条件恒真/恒假（例如少了 temp，`!me->query_temp('rent_paid')` 永真，
    # 玩家就永远上不了客栈二楼）。
    def trim(meta) do
      Map.take(meta, [
        :vitals,
        :stats,
        :family,
        :temp,
        :env,
        :combat,
        :coins,
        :option,
        :marks,
        # LPC `QUEST_D->hasQuest(this_player(), npc)` 在 look 中按查看者的
        # todo/solved 判断 NPC 名前是否带「！」。房间事件拿到的是 trim 后的
        # 角色快照，裁掉 quests 会让标记恒假；任务是小型纯 map，保留安全。
        :quests,
        :carrying,
        :short_desc,
        :spouse,
        :brothers,
        :league
      ])
    end
  end

  defimpl Kalevala.Meta.Access do
    def get(meta, key), do: Map.get(meta, key)

    def put(meta, key, value), do: Map.put(meta, key, value)
  end

  # ---- damage 状态（会话级，对应 LPC F_DAMAGE，不落盘、不进房间视图）----
  @doc "伤害追踪状态：last_damage_from/name, defeated_by/who, ghost, defeat_player[]"
  def damage_state(%__MODULE__{damage: dmg}), do: dmg

  def put_damage(%__MODULE__{} = meta, dmg), do: %{meta | damage: dmg}

  def update_damage(%__MODULE__{} = meta, fun) do
    %{meta | damage: fun.(meta.damage || %{})}
  end

  # ---- attack 状态（会话级，对应 LPC F_ATTACK，不落盘、不进房间视图）----
  @doc "攻击/仇恨状态：killer/want_kills/enemy/next_action/competitor"
  def attack_state(%__MODULE__{
        attack_killer: killer,
        attack_want_kills: want_kills,
        attack_enemy: enemy,
        attack_next_action: next_action,
        attack_default_object: default_object,
        attack_default_function: default_function,
        attack_competitor: competitor
      }) do
    %{
      killer: killer,
      want_kills: want_kills,
      enemy: enemy,
      next_action: next_action,
      default_object: default_object,
      default_function: default_function,
      competitor: competitor
    }
  end

  def put_attack(%__MODULE__{} = meta, attack) do
    %{
      meta
      | attack_killer: attack.killer || [],
        attack_want_kills: attack.want_kills || [],
        attack_enemy: attack.enemy || [],
        attack_next_action: attack.next_action,
        attack_default_object: attack.default_object,
        attack_default_function: attack.default_function,
        attack_competitor: attack.competitor
    }
  end

  def update_attack(%__MODULE__{} = meta, fun) do
    current = attack_state(meta)
    new_attack = fun.(current)
    put_attack(meta, new_attack)
  end

  # ---- override 钩子注册表（对应 LPC F_ACTION set_override/run_override）----
  #
  # 存放于 `meta.override`，为**会话级**运行态（不落盘、不进房间视图）。
  # 用途：玩家 unconsious/die/win/lost 等钩子被 NPC/物品临时覆盖（如张三丰
  # 的"不可击倒"）。`run_override/2` 取走并删除该钩子，返回是否执行过。
  #
  # 与原版返回 `(*fun)(this_object())` 不同，本框架以纯数据方式记录"钩子存在性"，
  # 由宿主组件决定执行内容。

  @doc "读所有 override"
  def override(%__MODULE__{override: o}), do: o

  @doc "注册一个 override 钩子（覆盖同名）"
  def set_override(%__MODULE__{} = meta, index, marker),
    do: %{meta | override: Map.put(meta.override, index, marker)}

  @doc "查询某个 override 是否存在"
  def query_override(%__MODULE__{override: o}, index), do: Map.get(o, index)

  @doc "执行并移除一个 override 钩子；返回 {是否存在, 剔除后的 meta}"
  def run_override(%__MODULE__{} = meta, index) do
    case Map.pop(meta.override, index) do
      {nil, _} -> {false, meta}
      {marker, rest} -> {marker, %{meta | override: rest}}
    end
  end

  @doc "删除一个 override 钩子"
  def delete_override(%__MODULE__{} = meta, index),
    do: %{meta | override: Map.delete(meta.override, index)}

  # ---- temp 存储（对应 LPC get_temp/put_temp/delete_temp）----
  #
  # 存放于 `meta.temp`，为**会话级**运行态：不落盘（Records.save 不写 temp）、
  # 不进房间视图（Trim 只保留 :vitals）。用途：冷却时间戳、炼制/向导进度、
  # attempt_hit 计数、rent_paid 等一次性/会话数据。

  @doc "取临时值（LPC get_temp/2）；缺省返回 nil"
  def get_temp(%__MODULE__{temp: temp}, key), do: Map.get(temp, key)

  @doc "取临时值，缺省返回给定默认值"
  def get_temp(%__MODULE__{temp: temp}, key, default), do: Map.get(temp, key, default)

  @doc "写临时值（LPC set_temp/put_temp/3）"
  def put_temp(%__MODULE__{} = meta, key, value),
    do: %{meta | temp: Map.put(meta.temp, key, value)}

  @doc "临时数值自增（LPC add_temp/3，缺省按 0 起步累加）"
  def add_temp(%__MODULE__{} = meta, key, delta \\ 1) do
    %{meta | temp: Map.update(meta.temp, key, delta, &(&1 + delta))}
  end

  @doc "删除临时值（LPC delete_temp/2）"
  def delete_temp(%__MODULE__{} = meta, key),
    do: %{meta | temp: Map.delete(meta.temp, key)}

  # #977 NPC `unconcious() { die(); }` 会走 Damage.delete_sleep_flags/1；
  # NonPlayerMeta 同样有 temp 字段，按通用 map 处理。
  def delete_temp(meta, key) when is_map(meta),
    do: %{meta | temp: Map.delete(Map.get(meta, :temp) || %{}, key)}

  # ---- quest 进度（运行态，Kantele.Quest 状态；nil 懒初始化）----
  @doc "任务进度状态（缺省按空 Kantele.Quest 兜底）"
  def quests(%__MODULE__{} = meta) do
    meta.quests || Kantele.Quest.new()
  end

  @doc "写任务进度状态"
  def put_quests(%__MODULE__{} = meta, quest_state),
    do: %{meta | quests: quest_state}

  # ---- 钱庄存款（运行态，banker.c 充裕余额；nil 懒初始化 0，暂不落盘）----
  @doc "钱庄存款（铜钱；缺省 0）"
  def bank_coins(%__MODULE__{} = meta) do
    meta.bank_coins || 0
  end

  @doc "写钱庄存款（铜钱）"
  def put_bank_coins(%__MODULE__{} = meta, value),
    do: %{meta | bank_coins: value}

  # ---- 背包（运行态，feature/user_storage.c；nil 懒初始化空表，落盘存 character_metadata）----
  @doc "背包内容（`%{file,name,id,amount}` 列表；缺省空表）"
  def bag(%__MODULE__{} = meta) do
    meta.bag || []
  end

  @doc "写背包内容"
  def put_bag(%__MODULE__{} = meta, bag),
    do: %{meta | bag: bag}

  # ---- 帮派（落盘 metadata.league；S2 league.c）----
  @doc "帮派信息（缺省 nil = 无帮派）"
  def league(%__MODULE__{league: league}), do: league

  @doc "写帮派信息"
  def put_league(%__MODULE__{} = meta, league),
    do: %{meta | league: league}

  # ---- 结义（落盘 metadata.brothers；S1 brothers.c）----
  @doc "结义列表（缺省空表）"
  def brothers(%__MODULE__{brothers: brothers}), do: brothers || []

  @doc "写结义列表"
  def put_brothers(%__MODULE__{} = meta, brothers),
    do: %{meta | brothers: brothers}

  # ---- 配偶（落盘 metadata.spouse；S3 engage/accede/divorce.c）----
  @doc "配偶信息（缺省 nil = 未婚）"
  def spouse(%__MODULE__{spouse: spouse}), do: spouse

  @doc "写配偶信息"
  def put_spouse(%__MODULE__{} = meta, spouse),
    do: %{meta | spouse: spouse}

  # ---- 计划（落盘 metadata.schedule；S4 scheme.c）----
  @doc "个人计划文本（缺省 nil = 未制订）"
  def schedule(%__MODULE__{schedule: schedule}), do: schedule

  @doc "写个人计划"
  def put_schedule(%__MODULE__{} = meta, schedule),
    do: %{meta | schedule: schedule}

  # ---- 天书收集（落盘 metadata.tianshu_books；S4 tianshu.c）----
  @doc "天书已完成表（缺省空 map）"
  def tianshu_books(%__MODULE__{tianshu_books: tianshu_books}),
    do: tianshu_books || %{}

  @doc "写天书完成表"
  def put_tianshu_books(%__MODULE__{} = meta, tianshu_books),
    do: %{meta | tianshu_books: tianshu_books}

  # ---- 积分（落盘 metadata.jifen；S4 jifen.c）----
  @doc "积分（缺省 0）"
  def jifen(%__MODULE__{jifen: jifen}), do: jifen || 0

  @doc "写积分"
  def put_jifen(%__MODULE__{} = meta, jifen),
    do: %{meta | jifen: jifen}

  # ---- 任务/剧情标记（落盘 metadata.marks；LPC `set("marks/<key>", 1)`）----
  @doc "读剧情标记（缺省 nil），如 `marks/qianlong` 对应 `mark(meta, \"qianlong\")`"
  def mark(%__MODULE__{marks: marks}, key), do: Map.get(marks || %{}, key)

  @doc "写剧情标记（持久），如 `me->set(\"marks/qianlong\", 1)`"
  def put_mark(%__MODULE__{} = meta, key, value),
    do: %{meta | marks: Map.put(meta.marks || %{}, key, value)}
end

defmodule Kantele.Character.NonPlayerMeta do
  @moduledoc """
  Specific metadata for a world character in Kantele

  - `goods` 出售商品 item id 列表（A10/N2 商店；nil = 非商人）
  - `inquiries` 问答表 `%{关键词 => 回答}`（A10/N4；nil = 无问答）
  - `reset_interval`/`reset_inquiry_state` LPC `reset()` 定时恢复库存（#967）
  - `inquiry_state` 问询可消耗库存 `%{"huju_count" => 20, ...}`（LPC
  `set("huju_count", N)`；问询发放时由 NPC 进程自减，重载/重生恢复初值）
  - `teach` 教学配置（A11/D4）：`%{family: 门派名, teach_skills: %{技能 => %{max: 上限,
  gongxian: 价目}}, no_teach: [...]}`；本期只解析落位供展示，消费端等 b 期 learn 重构
  - `turn_in` 任务交付（A11/N6 v0）：`%{quest: id, item: item_id, prompt: 引导文案,
  rumor: 播报文案, rewards: %{exp:, potential:, score:, weiwang:, coins:}}`
  - `loot` 击杀掉落 item id 列表（A11/N6：黑虎掉玉牌）
  - `quest` 任务发布规格（A11/N6 v1）：`%{file:, kill:[], item:[]}`
  - `coagents` 帮手列表（coagent.c）：`[coagent_id]`，受击时通知这些帮手前来助战
  - `parts` 可切割部位表（cutable.c）：`%{part_id => [level, unit, name, name_left,
  id_left, ass_part, verb, clone]}`（8 字段数组对齐 cutable.c；nil = 不可切割）
  - `no_cut` 不可切割部位 `%{part_id => 提示串 | true}`（cutable.c no_cut）
  - `default_clone` 部位无独立 clone 时的默认产物 item id（cutable.c default_clone）
  - `been_cut` 已被割走的部位 id 列表（cutable.c been_cut；风纪运行时，重登还原）
  - `defeated_by` 放倒这具尸体的角色 id（cut.c defeated_by：他人尸体不可动）
  - `greetings` 欢迎台词池 `[String.t]`（玩家进入房间触发；nil = 无）
  - `init` 入场配置 `%{greet_delay:, add_actions:, heartbeat:}`（nil = 无）
  - `look_reaction` 玩家 `look <id>` 命中 NPC 时的专属反应（#1002）：
    `%{kind: "hostile_look", ids: [...], gender: "女性", message: "..."}`
  - `accept` 收受规则表（accept_object）`[%{kind: "money"|"item_id"|"item_name"|"any",
  min:, id:, name:, accept:}]`（nil = 无规则）
  - `guarder` 守卫配置 `%{family: 门派名, msgs: %{refuse_other: 拒绝文案}}`（nil = 非守卫）
  - `engage` 开战接受规则（accept_fight/hit/kill）`%{fight: %{accept:, msg:,
  retaliate:, spawn:}, hit: ..., kill: ...}`（nil = 无规则；accept=true 接受开战/
  接受被杀，retaliate=true 反杀，spawn 被 kill 时召唤的帮手 id 列表）
  - `ask_handler` AskHandler 模块名字符串（如 "Kantele.NPC.Dizangwang"）；有此字段的 NPC
    收到 `ask <npc> <关键词>` 时会由 `AskCommand` 优先分发到对应 AskHandler 模块，
    执行 `check`/`execute`/`effects`（对应 LPC `ask/1` 四前置链等复杂交互）
  """

  defstruct [
    :initial_events,
    :vitals,
    :zone_id,
    :stats,
    :combat_config,
    :combat,
    # #898/#974：LPC `set("shen_type", N)`：1=侠义 0=中立 -1=阴毒；
    # 全库 1,079 条。消费端：绝招 is_good()/is_bad() 判定
    # （`shen > 500 || shen_type == 1`，如灵蛇杖法万世、六阳掌）、
    # 历练问询（quest_lilian）——此前这些判定只看 shen 数值（NPC 恒 0），
    # shen_type 未建模导致全体 NPC 走中立分支。
    {:shen_type, 0},
    # LPC `set("gender"/"age"/"title"/"nickname", ...)`（顶层 UCL 键；
    # gender 1,875 / age 2,774 / title 582 / nickname 443 条）。
    # 数据层先落位（P7 约定），展示类消费端（say/look 文案插槽）后续接入。
    :gender,
    :age,
    :title,
    :nickname,
    # LPC `create()` 交叉随机属性（age/combat_exp/money 互相关联）：UCL
    # 顶层 `random_attrs = {...}` 提供 base/span/per_age 规格，loader
    # 逐实例掷骰后回填（见 Loader.apply_random_attrs/1）。缺省 nil = 不随机。
    :random_attrs,
    # LPC `determine_data()` 类「随机兵器 + 对应技能」配装（如 changan/fujiang.c）：
    # UCL 顶层 `random_loadout = { options = [ { skill, level, weapon } ] }`，
    # loader 逐实例掷一次，把选中兵器解引用后追加进 carry、技能写进 stats.skills。
    # 缺省 nil = 不随机。
    :random_loadout,
    # LPC `set("nation", ...)`（摆擂挑战者的日本/天竺/西洋分支所需）。
    # 只放在 NPC meta：玩家国籍不在本移植范围，避免无谓 payload。
    :nation,
    # `temp` 会话态（如 guarded 列表）：room.ex `guard/cancel` 遍历
    # context.characters 时读 `meta.temp["guarded"]`，NPC 也可能是守护目标，
    # 故 NonPlayerMeta 也需此字段（默认 %{}，避免 KeyError）。
    {:temp, %{}},
    # #1045/#1492 NPC 也能 `follow <玩家>`：FollowEvent.set_leader/1 会写
    # `character.meta.leader`；NonPlayerMeta 此前无此键，事件落地会 KeyError。
    # followers 对称保留，供 NPC 作为被跟随者时使用。
    {:leader, nil},
    {:followers, []},
    :goods,
    :inquiries,
    # 问询关键词的精简快照（仅键名，不含回答正文）。房间侧的交互提示
    # (`Kantele.World.InteractionHints`) 要据此给出 `ask <NPC> <关键词>`；
    # 不把整份 inquiries 带进每个房间事件，避免事件负载膨胀。
    {:ask_topics, []},
    {:inquiry_state, %{}},
    # #967 LPC `reset()`：仅显式配置的 NPC 启用。`reset_interval` 秒后把
    # `reset_inquiry_state` 合并回 `inquiry_state`（恢复 music_book/shenshe_count）。
    :reset_interval,
    {:reset_inquiry_state, %{}},
    # #999 LPC `reset()` 里 `set("x", 4 + random(2))`：装载时掷一次给初值，
    # 每次 reset 再掷一次；只保存 raw {base, sides}，老 NPC 恒为空 map。
    {:reset_inquiry_rolls, %{}},
    :teach,
    :apprentice,
    :turn_in,
    :loot,
    :quest,
    :coagents,
    :parts,
    :no_cut,
    :default_clone,
    :been_cut,
    :defeated_by,
    # GAP #1027 LPC `set_temp("my_killer", ob)`：NPC 被 kill 开战时记录凶手 id，
    # 供 die/死亡文案读取；玩家侧仍走 PlayerMeta.attack_killer。
    :my_killer,
    :greetings,
    :init,
    # #1002 LPC `add_action("do_look", "look")` 的专属 reaction；只给带
    # `meta.init.add_actions` 的 NPC 配置，未配置的 NPC 恒为 nil。
    {:look_reaction, nil},

    # `coins` 铜钱：room.ex `victim_meta.coins` 在乞讨时读取受访者身上钱数。
    # 受访者可能是 NPC（NonPlayerMeta），默认 nil 即可（|| 0 降级）。
    {:coins, nil},

    # #929 LPC `add_money("silver"/"gold"/"coin", N)` 的面额枚数
    # （`Money.normalize/1` 三键）；`coins` 是折算后的总铜钱值，
    # 保留 money 供后续 bank/shop 按面额消费，避免面额信息丢失。
    :money,

    # LPC `set_name(<名>, ({ "id1", ... }))` 的 id 表：present/ask/get 的匹配依据。
    # 转换早期整组丢失，由 scripts/migrate_aliases.py 从源 .c 回填。
    {:aliases, []},
    :accept,
    :guarder,
    :engage,
    # LPC wenwanfu.c::kill_ob 群体助战配置 `%{npc_ids:, types:, vision:}`：
    # room.ex `maybe_rescue_allies` 读它召唤同房间同门弟子。见 loader.parse_rescue/1。
    :rescue,
    # LPC `carry_object(...)` 的 item_id 列表（转换器的 `carry = [...]`）。
    # 装备动作在 SpawnController 出生时做 —— 加载期 Items cache 还没就绪。
    {:carry, []},

    # LPC `set("chat_chance_combat", N)` / `set("chat_msg_combat", {...})`：
    # NPC 战斗中的闲聊台词与触发概率。对应 NonPlayerMeta 字段，
    # 由 scripts/backfill_npc_combat_chat.py 从源 .c 回填。
    # 转换器 build_chat/1 只处理 chat_chance/chat_msg（闲聊），不处理
    # *_combat 变体 → 全库 456 处战斗聊天被静默丢弃，本批回填。
    {:chat_msg_combat, []},
    {:chat_chance_combat, 0},
    # LPC `chat_msg` 中的闭包动作（`(: this_object(), "my_move" :)` 等）：
    # UCL 顶层 `chat_actions = [ { kind = "..." } ]`，与 `chats` 文本同池随机，
    # 由 `Kantele.World.ChatActions` 在 NPC 进程执行（发言 + 移动/动作命令）。
    {:chat_actions, []},
    # LPC `int is_ghost() { return 1; }`（如 d/shaolin/npc/da-shou.c）：
    # UCL 顶层 `ghost = true`，落位供 `CombatEvent.ghost?/1` 等消费。
    {:ghost, false},
    {:ask_handler, nil},
    # quest_gift：NPC 向玩家提供的物品交换（%{obj: item_id, gongxian: cost}）。
    # 由 ask <npc> quest 触发，设置玩家 temp[:quest_gift] 以便后续 answer Y|N。
    {:quest_gift, nil},
    # LPC QUARRY 继承：`set("power", N)` 狩猎难度；
    # `set("item1"/"item2"/"item3", ...)` 击杀掉落（转换器输出为 drop_a/drop_b/drop_c）。
    # 由 loader.parse_character/4 解析，Feature.Damage.make_corpse_item/1 消费。
    # drop_c 对应 LPC item3（quarry.c die/1 里 `random(skill) > 60` 的稀有掉落，
    # 如灰熊的熊胆）；端口简化为固定掉落，与 drop_a/drop_b 一致。
    {:power, 0},
    {:drop_a, nil},
    {:drop_b, nil},
    {:drop_c, nil},
    # LPC `create_family(<门派>, <代>, <称号>)`：无 teach/apprentice 块的 NPC
    # （李白·侠客盟、上官银票·金钱帮）也需保住门派归属。
    {:family, nil},
    # LPC `set()` 属性仓库中 UCL 键无法直写的斜杠键（如 `dugu-jiujian/nothing`）。
    {:env, %{}},
    # LPC `set_temp("handing", carry_object(...))`：李白手持天乙神酒。
    {:handing, nil},
    # ultra 大宗师评价配置（类别 / 技能表 / 逐字文案），AskHandler + accept 消费。
    {:ultra, nil},
    # LPC `startroom`：NPC 的初始/固定房间（如刘正风的 /d/hengyang/furongfeng）。
    # NPC init() 会据此决定是否执行 startroom 专属反应（如吹曲、叹息）。
    {:startroom, nil},
    # LPC 自定义 `die(object killer)` 的配置（#913 枯荣 `kurong.c::die`）：
    # `%{item:, chance:, rumor:, chat:, open_exit:}`。由 `loader.parse_death/1`
    # 解析，`Kantele.Character.Events.CombatEvent` 在 NPC 死亡分支消费。
    {:death, nil},
    # #977 LPC `unconcious()` 覆写：当前仅 `"die"`（马钰/王重阳
    # `unconcious() { die(); }`）。`Feature.Damage.unconcious/1` 命中时
    # 直接转 `die/2`，不进昏迷/自动复活路径。
    {:unconcious, nil},
    # LPC 自定义 `die()` 的死亡广播文案覆写（如 d/suzhou/npc/wang.c
    # `message_vision("\n$N死了。\n", this_object())`）；nil = 用 Messages.death_msg/0。
    {:death_msg, nil},
    # LPC `void receive_damage(...) { return; }` / `receive_wound(...) { return; }`
    # 覆写（d/tulong/tulong/npc/yin.c、zhang.c、yitian/npc/zhao.c、beijing/npc/matong.c、
    # death/npc/ghost.c）：这类 NPC 对直接伤害/创伤免疫，血量不因攻击变化。
    # UCL 顶层 `damage_immune = true`，loader 落位，combat_event/Feature.Damage 消费。
    {:damage_immune, false},
    # LPC `int accept_ansuan(object who) { return notify_fail("..."); }` 覆写
    # （全库 13 个 NPC：tulong 7、yitian 5、item/zhang）：暗算该 NPC 时的拒绝文案。
    # UCL 顶层 `ansuan_msg = "..."`，loader 落位，`AnsuanCommand` 在拒绝分支优先采用。
    {:ansuan_msg, nil}
  ]

  defimpl Kalevala.Meta.Trim do
    # 保留清单说明（两处 defimpl 的字段需求不同）：
    #
    #   vitals  战斗/显示必需
    #   stats   valid_leave 条件 `me->query_skill("force") < 500` 等要读技能等级
    #   family  门派相关条件（born_family / family/family_name）
    #   temp    会话态：`query_temp`（客栈 rent_paid、战斗 marks 等）：room.ex
    #           `guard/cancel` 遍历 context.characters 时读 `meta.temp["guarded"]`；
    #           NPC 也可能是守护目标，故需保留。默认 `%{}`。
    #   env     LPC set() 属性仓库：`query("...")`
    #   aliases LPC present/get/ask 的 id 表匹配依据
    #   init    NPC 入场配置 `%{greet_delay, add_actions, heartbeat}`：房间侧的
    #           NPC 私有动词分发（`NpcActionDispatcher`）要读 `init.add_actions`
    #           才能判断某 verb 是否属于本房间的 NPC；裁掉它 NPC add_action 通道
    #           恒为空，等同于整套 `do_*` 私有动词静默失效。字段很小（3 个子键），
    #           代价可忽略。
    #   ask_handler NPC AskHandler 模块名（如 "Kantele.NPC.Wuchang"）：房间侧的
    #           ask 命令要读 meta.ask_handler 才能分发到 NPC 专属问询处理器。
    #           裁掉它会导致 ask <NPC> <关键词> 落回 inquiries 静态文案，不执行
    #           AskHandler 的实际逻辑（如白无常 ask 还阳 不会真的传送武庙）。
    #   ask_topics 问询关键词快照：交互提示据此列出 `ask <NPC> <关键词>`；
    #           只含键名，不含回答正文，比把整份 inquiries 带过来轻得多。
    #   combat  战斗状态（Kantele.Character.Combat）：room.ex `victim.meta.combat`
    #           需读取判断是否正在战斗；裁掉会 KeyError。
    #   combat_config NPC 战斗配置 `%{spawn_room_id, ...}`：room.ex
    #           `guarder.meta.combat_config` 需读取守卫复活点；裁掉会 KeyError。
    #
    # 这些字段都会被**房间侧**读到：移动事件的 character、房间 state 的 characters
    # 都经过 `Kalevala.Character.Conn.private/1`（= Meta.trim）。裁掉它们会导致
    # valid_leave 条件恒真/恒假（例如少了 temp，`!me->query_temp('rent_paid')` 永真，
    # 玩家就永远上不了客栈二楼）。
    #
    #   goods    商品列表：Xiaoer.is_xiaoer?/1 读它识别商人小二（line 47）；
    #            裁掉会导致所有有 goods 的 NPC 无法被识别为店小二。
    #   accept   收受规则表：Xiaoer.is_xiaoer?/1 读它识别只收钱不卖物的小二
    #            （如榕城 rongcheng 的店小二，只有 accept 包含 kind="money"）；
    #            裁掉会导致这类小二无法被 pay/give 命令识别。
    def trim(meta) do
      Map.take(meta, [
        :vitals,
        :stats,
        :guarder,
        :aliases,
        :init,
        :look_reaction,
        :ask_handler,
        :ask_topics,
        :temp,
        :leader,
        :followers,
        :combat,
        :combat_config,
        :coins,
        :drop_a,
        :drop_b,
        :drop_c,
        :power,
        :goods,
        :accept,
        :family,
        :env,
        :handing,
        :ultra,
        :damage_immune,
        :ansuan_msg
      ])
    end
  end

  defimpl Kalevala.Meta.Access do
    def get(meta, key), do: Map.get(meta, key)

    def put(meta, key, value), do: Map.put(meta, key, value)
  end
end

defmodule Kantele.Character.NPCConfig do
  @moduledoc """
  NPC 战斗相关的静态配置，由世界数据 `.ucl` 的 `combat` 块解析而来
  """

  @derive Jason.Encoder
  defstruct [
    :attitude,
    :spawn_room_id,
    :respawn_delay,
    no_kill: false,
    apply: %{}
  ]

  def new(),
    do: %__MODULE__{
      apply: %{},
      attitude: nil,
      no_kill: false,
      spawn_room_id: nil,
      respawn_delay: nil
    }
end

defmodule Kantele.Character.InitialEvent do
  @moduledoc """
  初始事件（对应 LPC initial_event）
  """
  defstruct [:data, :delay, :topic]
end
