defmodule Kantele.World.Items do
  @moduledoc false

  use Kalevala.Cache

  # `Kalevala.Cache` 在 ETS 表建好后回调这里（`{:continue, :initialize}`），
  # 正好用来灌入「不在世界数据里、只存在于落盘文件」的动态模板。
  # 目前只有自定义锻造物品（`data/forge/*.json`，见 `Kantele.World.ForgeTemplates`）。
  #
  # 包一层 try/rescue：模板文件坏了、目录权限不对，都不该让整个物品缓存起不来
  # （起不来的话所有角色登录都会 `get!` 失败）。
  @impl true
  def initialize(_state) do
    # 全服单件物品登记表（#893 残阳宝剑类 singleton carry 的消费端依赖）。
    # 挂在本缓存进程的 initialize 里：进程随 Kickoff 起来且长期存活，
    # ETS 表不会因为某个 Foreman 重启而丢失；重启清空 = LPC 重启后
    # find_object 重新 load 的"回池"语义。
    Kantele.World.SingletonItems.init()

    try do
      count = Kantele.World.ForgeTemplates.load_all()

      if count > 0 do
        require Logger
        Logger.info("forge templates restored: #{count}")
      end
    rescue
      error ->
        require Logger
        Logger.warning("forge template restore skipped: #{inspect(error)}")
    end

    :ok
  end
end

defmodule Kantele.World.Item do
  @moduledoc """
  Local callbacks for `Kalevala.World.Item`
  """

  use Kalevala.World.Item

  @doc """
  取物品定义；**缺失时不抛异常**，返回一个占位物品。

  `Kalevala.Cache` 的 `get!/1` 在 key 不存在时 `raise`，而物品实例是**持久化在
  数据库里**的 —— 只要世界数据里少了一个定义（转换器漏了某个区、某个区被删掉、
  物品 id 改名），登录时 `inventory/list` 就会把整个 Foreman  GenServer 带走：

      ** (RuntimeError) Could not find key global:potion in cache Elixir.Kantele.World.Items
          (ex_venture 0.1.0) lib/kantele/character/events/inventory_event.ex:10
          (kalevala 0.1.0) lib/kalevala/character/foreman.ex:105

  玩家的背包里有一件"查不到定义"的物品，不该导致角色无法登录。
  占位物品带原 id，界面上显示为「未知物品」，问题依然可见但不再致命。
  """
  # 注意必须写全名 `Kantele.World.Items`：本文件里 `Kantele.World.Item` 与
  # `Kantele.World.Items` 是兄弟模块，写裸 `Items` 在这个模块里被解析成
  # `Elixir.Items`，运行时报 "module Items is not available"。
  def fetch(item_id) do
    case Kantele.World.Items.get(item_id) do
      {:ok, item} -> item
      {:error, :not_found} -> missing_item(item_id)
    end
  end

  @doc """
  填好 `item_instance.item`；定义缺失时填占位物品而不是崩掉。

  实例已经挂了真实定义（wuji 类书册在 `materialize_book/1` 里挂的随机标题副本）
  时不覆盖 —— 否则拾取/查看后随机标题就被抹回共享定义了。
  """
  def resolve(%{item: %Kalevala.World.Item{} = item} = item_instance) when not is_nil(item.id) do
    item_instance
  end

  def resolve(%{item_id: item_id} = item_instance) do
    %{item_instance | item: fetch(item_id)}
  end

  @doc """
  取实例的展示/匹配用物品定义：实例已挂真实定义则用它，否则退回世界定义。

  拾取时 `pickup_commit` 会填 `instance.item`；wuji 类书册在 `materialize_book/1`
  把随机标题/描述挂在这里。这样 `get` / `study` / `detail` / 房间 look 按标题
  匹配与展示都一致（LPC present/get 同时认书名与 id 别名，见 `matches?/2`）。
  """
  def instance_item(%{item: %Kalevala.World.Item{} = item} = _instance)
      when not is_nil(item.id) do
    item
  end

  def instance_item(%{item_id: item_id}), do: fetch(item_id)

  @doc """
  让物品实例带上可研习的书本信息（对应 LPC 秘籍 `create()` 里的掷骰）。

  `clone/book/wuji{1..4}.c` 每本在 `create()` 随机取一个标题+技能
  （`int i = random(sizeof(titles))`），对象随驱动启动创建一次、掷一次骰。
  接口按**每个实例**掷一次（房间启动、背包恢复各掷一次 = LPC 重启即重掷）：

  - 定义带 `book.skills` 候选列表（wuji 新形态）→ 随机定一支，把选中的技能挂到
    `instance.meta.book`，把标题/描述挂到 `instance.item`（覆盖共享定义的名字）；
  - 定义只有 `book`（普通秘籍）→ 把共享 book 元数据拷进 `instance.meta` ——
    这是研习命令（`study_command.ex:85` 读 `book_item.meta.book`）能读到的唯一去处，
    此前从未填充，**所有书都读不了**；
  - 其余物品（或定义缺失）→ 原样返回，不抛异常。
  """
  def materialize_book(%Kalevala.World.Item.Instance{} = instance) do
    materialize_book(instance, fetch(instance.item_id))
  end

  def materialize_book(%Kalevala.World.Item.Instance{} = instance, %Kalevala.World.Item{} = item) do
    # 注意：Meta.Book 是本文件后半部的顶层模块，这里只能用运行期 struct 判断，
    # 不能写 `%Kantele.World.Item.Meta.Book{}` 编译期展开。
    case Map.get(item.meta || %{}, :book) do
      %{__struct__: Kantele.World.Item.Meta.Book, skills: [_ | _] = skills} = book ->
        pick = Enum.random(skills)
        title = Map.get(pick, :name) || Map.get(pick, :skill)

        rolled =
          struct(Kantele.World.Item.Meta.Book,
            skill: Map.get(pick, :skill),
            min_skill: book.min_skill,
            max_skill: book.max_skill,
            exp_required: book.exp_required,
            jing_cost: book.jing_cost,
            difficulty: book.difficulty
          )

        %{
          instance
          | item: %{item | name: title, description: "这是一册" <> title <> "。"},
            meta: %{book: rolled}
        }

      %{__struct__: Kantele.World.Item.Meta.Book} = book ->
        %{instance | meta: %{book: book}}

      _ ->
        instance
    end
  end

  def missing_item(item_id) do
    %Kalevala.World.Item{
      id: item_id,
      name: "未知物品（#{item_id}）",
      description: "这件物品的定义不在世界数据里。",
      # callback_module 必须非 nil：大量命令走 `item.callback_module.matches?(item, name)`
      # （backpack/eat/drop/drink/drug/daub/combine…），nil 会让未知物品在
      # get/eat/drop 时抛 UndefinedFunctionError —— 正是占位要防的崩溃。
      # Kantele.World.Item 自身实现了 matches?/2，安全兜底。
      callback_module: Kantele.World.Item,
      meta: %{}
    }
  end

  @doc """
  物品名匹配：全名精确或按第一个词前缀匹配

  双语名（如 "长剑 Changjian"）允许玩家只输入中文名 "长剑"。`meta.aliases`
  （LPC `set_name(<名>, ({ "id1", "id2" }))` 的 id 表）也计入 —— 对应 LPC
  `present()` 同时认别名，`get wuji` / `study wuji` 这类拼音 id 才找得到
  （wuji 书册每实例的名字是随机标题，别名 `shaolin wuji`/`wuji` 反而是稳定标识）。
  """
  def matches?(item, keyword) do
    keyword = String.downcase(String.trim(keyword))
    name = String.downcase(item.name)

    aliases =
      Map.get(item, :meta, %{})
      |> Map.get(:aliases, [])
      |> Enum.map(&String.downcase/1)

    keyword in aliases or name == keyword or String.starts_with?(name, "#{keyword} ")
  end

  @doc """
  创建坐骑模板（供 horseboss 调用）
  """
  def create_mount(attrs) do
    %Kalevala.World.Item{
      id: attrs.id,
      name: attrs.name,
      description: attrs.description,
      meta: %{
        "type" => "mount",
        "species" => attrs.species,
        "gender" => attrs.gender,
        "unit" => attrs.unit,
        "stats" => attrs.stats,
        "owner" => attrs.owner,
        "owner_name" => attrs.owner_name,
        "summon_id" => attrs.summon_id,
        "rideable" => true,
        "trained" => true
      }
    }
  end

  @doc "给予玩家坐骑实例"
  def give_mount(player, mount_template) do
    instance = %Kalevala.World.Item.Instance{
      id: Instance.generate_id(),
      item_id: mount_template.id,
      created_at: DateTime.utc_now(),
      item: mount_template
    }

    %{player | inventory: [instance | player.inventory]}
  end

  @doc "检查物品模板 ID 是否已存在"
  def item_exists?(id) do
    case Kantele.World.Items.get(id) do
      {:ok, _item} -> true
      _ -> false
    end
  end
end

defmodule Kantele.World.Item.Meta.Book do
  @moduledoc """
  秘籍类物品的可研习信息（对应 LPC 秘籍的 skill mapping，裁剪自 study 流程）

  - `skill` 可研习的技能 id（如 "literate"）；为 nil 时若 `skills` 非空，
    则由实例化掷骰决定（见下）
  - `skills` 候选列表（`clone/book/wuji{1..4}.c` 的 `random(sizeof(titles))`，
    每本 `create()` 随机取一个标题+技能），形如 `[%{name: "罗汉拳法", skill: "luohan-quan"}]`；
    接口在实例创建时按每个实例掷一次，见 docs/lpc-port-gaps.zh-CN.md §十二之一
  - `min_skill` / `max_skill` 有效研习区间，低于/超出均无收获（study.c）
  - `exp_required` 实战经验门槛（combat_exp）
  - `jing_cost` 每次研习的精力消耗
  - `difficulty` 难度基准（LPC 用于消耗公式 `(jing_cost*20 + difficulty - int)/20`）

  本期只解析存储；消费端（研习命令/耗精公式）由 b 期 learn 重构接入。
  """

  defstruct [:skill, :min_skill, :max_skill, :exp_required, :jing_cost, :difficulty, :skills]
end

defmodule Kantele.World.Item.Meta do
  @moduledoc """
  Item metadata, implements `Kalevala.Meta`

  战斗相关扩展字段（由世界数据 `meta = {}` 块解析）：

  - `damage` 武器伤害值（对应 LPC init_sword/1）
  - `skill_type` 武器技能类型，如 "sword"（对应 query skill_type）
  - `armor` 护甲值（对应 LPC armor_prop/armor）
  - `value` 价值

  装备多槽位扩展（b6/D3+B4，对应 LPC equip.c armor_type 与 weapon_prop/armor_prop）：

  - `armor_type` 槽位名（cloth/head/feet/waist/hands/neck/cloak/finger；body 归一化为 cloth）
  - `weapon_prop` 多键武器加成（仅 @applies_keys 白名单键，如 `%{attack: 3}`）
  - `armor_prop` 多键护甲加成（同上，如 `%{defense: 4, dodge: 2}`）

  通用/消耗品类扩展字段（A4/D1，对应 LPC set_weight/unit/material 等）：

  - `weight` 重量（整数，LPC 单位为克）
  - `unit` 量词（如 "个"、"本"，用于文案展示）
  - `material` 材质（如 "silk"、"bone"）
  - `food` 饱食度供给（对应 LPC food_supply；饥饿系统消费端属 O4）
  - `liquid` 容器液体初始状态 map（`%{type: "alcohol", name: "米酒", remaining: 15, drunk_apply: 3}`）；
    运行时余量在**实例** `meta["liquid_remaining"]`，消费端是 `drink_command.ex`
  - `max_liquid` 容器容量上限（整数，LPC `set("max_liquid", N)`）
  - `can_draw` 可作画标记（LPC `set("can_draw", 1)`，如 `d/room/obj/paper.c` 的宣纸；
    消费端是古墓后厅 `tang coffin` 的拓字门槛）
  - `medicine` 药效 map（原样透传，如 `%{qi: 50, stats: %{str: 1}}`；消费端见 A7）
  - `book` 秘籍五元组 `%Meta.Book{}`（消费端研习命令属 b 期）
  - `flag` 武器类型位掩码（LPC weapon.h：ONE_HANDED=0x1, SECONDARY=0x2, TWO_HANDED=0x4；缺省 0x1 单手）

  装备文案（B5a：激活转换器早已输出、却被 loader 丢弃的 `messages` 块）：

  - `messages` `%{wield: "...", unwield: "..."}` 或 `nil`（占位符 `{npc}`/`{name}` 已归一化）

  背包扩展字段（Backpack 宿主接线，对应 `feature/user_storage.c`）：

  - `storage_bag` 存储扩展格数（整数；为 nil 表示非背包容器）

  物品 `add_action` 动词表（第十二批，对应 LPC `add_action(<handler_fn>, <verb>)`）：

  - `actions` `[%{verb: "play", handler: "play_qin"}]`（`verb` 是玩家输入的词，
    `handler` 是 LPC handler 函数名；消费端见 `ItemActionDispatcher`）。
    琴/箫/筝类乐器与可读书册由 `scripts/backfill_item_actions.py` 从源 .c 回填
    （转换器只给 NPC 侧 `characters` 块输出过 `init.add_actions`，物品块从未输出）
  - `read_text` 书册类 `do_read` 的长文案（`read` 动词的输出，同批回填）

  任务物品扩展字段（Q5 宝镜任务，对应 LPC set_task 物品 meta）：

  - `no_sell` 不可出售（Seller/Dealer 拒绝语；非空即拦截）
  - `no_put` 不可存入容器（backpack/item 命令展示拒绝语）
  - `owner` 物主姓名（触发上交的 NPC 匹配名前缀，如 "清法比丘"）
  - `owner_id` 物主 id（上交匹配优先键，如 "qingfa biqiu"）
  """

  defstruct [
    :damage,
    :skill_type,
    :armor,
    :value,
    :weight,
    :unit,
    :material,
    :food,

    # LPC consume 类物品字段（eat.c / drink.c / F_FOOD / F_LIQUID）：
    # - food_remaining 每份食物的可咬次数（初值，运行时余量在实例 meta）
    # - only_do_effect 跳过普通食物/液体判定，直接走 do_effect
    # - can_drink only_do_effect 物品能否被 drink 消费
    # - remaining / drink_supply 茶水类 only_do_effect 的余量与补水量
    # - mi_count 玉蜂蜜 only_do_effect 的余量
    :food_remaining,
    :only_do_effect,
    :can_drink,
    :remaining,
    :drink_supply,
    :mi_count,

    # LPC 食物任务扩展（#992 洪七公 accept_object，hong.c）：
    #   `set("food_supply", 1)` 标记「可食用物品」；
    #   `set("level", N)` 烹饪品质（<100 拒、<120 欠火候、>=200 触发情侣链）；
    #   `set("by", "<id>")` 制作者 id（`who->id(by)` 判定）。
    # 三者原先在 parse_item_meta 被静默丢弃（Item.Meta 无字段）→ 洪七公恒在
    # Gate 1 拒收。此处只加字段 + loader 读取，无其它消费端（P7 安全）。
    :food_supply,
    :level,
    :by,
    # LPC `finish_eat()`（如 d/zhongzhou/npc/obj/jitui.c 吃尽鸡腿后原地变为骨头）
    # 与武器 `set("rigidity", 100)`（kusang/lingpai/zhaohun）原样落地，免信息丢失。
    :finish_eat_to,
    :rigidity,
    # #57 LPC `call_out("dest", 1800)`（如 d/quanzhen/npc/obj/tie-ling.c::init()）：
    # 物品落入房间后按秒定时销毁实例，由 Room.add_item/2 调度。
    :despawn_after,
    # #61 LPC `int is_arrow() { return 1; }`（弓箭/连珠箭判定，如 d/mingjiao/yuan/obj/arrow.c）。
    :is_arrow,
    # #61 LPC `set("book_count", 1)`（油布包内经书册数，如 d/mingjiao/obj/bag.c）。
    :book_count,
    # LPC 飞刀/投掷物 `set("base_weight", N)`（单件基础重量，如 guiyun/npc/obj/shortblade.c）。
    :base_weight,
    :medicine,
    :effect,
    :book,
    :armor_type,
    :weapon_prop,
    :armor_prop,
    :flag,
    :storage_bag,

    # 装备文案（`wield`/`unwield`）：转换器 `lpc_converter.ex` L3253 早已把 LPC 的
    # `set("wield_msg" ...)` / `set("unwield_msg" ...)` 输出成物品块**顶层**的
    # `messages = { wield = "…" unwield = "…" }`（占位符已归一化为 {npc}/{name}），
    # 但 loader 一直没有读取 → 全库 220 块 / 373 条文案被静默丢弃。
    # 这里只是把它装进来（P7：只加字段 + Map.get，无消费端 = 行为不变）。
    :messages,

    # LPC `set_name(<名>, ({ "id1", "id2" }))` 的 id 表（对应 present/get 的匹配依据）。
    # 转换早期整组丢失，导致 `present('mian')` 这类拼音 id 匹配不上，
    # 由 scripts/migrate_aliases.py 从源 .c 回填。
    {:aliases, []},

    # 任务物品扩展（Q5 宝镜任务，对应 LPC set_task 物品的 meta 字段）
    # P0-5 补 :no_drop（此前无字段 → drop/give 的 Map.get 恒 nil，UCL 里 3 处
    # `no_drop = 1` 是死数据）：drop.c / give.c / dealer.c 的拒绝门源头。
    # 值形态与 LPC 一致：整数 1 或自定义拒绝语字符串。
    :no_sell,
    :no_put,
    :no_drop,
    :owner,
    :owner_id,

    # 性别限定的可穿/可持（LPC `set("female_only", 1)`，全库 74 处取值恒为 1）。
    # 消费端是 `cmds/std/wear.c` L75 的穿戴限制（**不是**上面的 `flag` ——
    # 那个是武器类型位掩码，见 wield_command.ex L101 的默认 ONE_HANDED）。
    # 由 scripts/backfill_item_female_only.py 从源 .c 回填。
    {:female_only, false},

    # #29 `d/room/obj/{advance,card,super,ultracard}.c` 的 `set("fee free", N)`：
    # 免费建房额度（住房购买消费端尚未移植，先留字段免信息丢失）。
    :fee_free,

    # LPC `set("max_liquid", N)`：容器/酒水的最大容量（整数）。源 .c 有 77 处
    # 取值，皆为整数（如 bowl 6、jiudai 15、hdjiudai 20）。elias 可表达。
    # 暂无消费端（Q3 ❌），字段先加（默认 nil）、loader 只读取，不产生行为变化（P7）。
    # 待消费端（倒/喝命令）接线后再生效；由 scripts/backfill_item_max_liquid.py 回填。
    {:max_liquid, nil},

    # LPC `set("can_draw", 1)`：可作画标记（宣纸等）。全库源 .c 仅
    # `d/room/obj/paper.c` 一处；消费端是 gumu:houting `do_tang` 的
    # `paper->query("can_draw") >= 1`（Task #1415）。缺省 false。
    {:can_draw, false},

    # LPC `set("liquid", ([ "type": "alcohol", "name": "米酒",
    #                       "remaining": 15, "drunk_apply": 3 ]))`：
    # 容器内液体的**初始**状态。`remaining` 是当前存量（创建时恒等于
    # `max_liquid`），`type` 决定饮用副作用（"alcohol" → 醉度），
    # `name` 是液体显示名（「米酒」「茶水」）。
    #
    # 转换器从未输出该 mapping（源 82 处 / UCL 0 处），由
    # `scripts/backfill_item_liquid.py` 回填。**运行时剩余量不写在这里** ——
    # 物品定义是全局共享的，喝一口不能改到所有玩家；实际余量记在
    # `%Kalevala.World.Item.Instance{}.meta["liquid_remaining"]`（每实例独立）。
    # 消费端：`drink_command.ex` 的容器路径（对应 LPC `cmds/std/drink.c`）。
    :liquid,
    # LPC `set("liquid_type", "water")`（inherit F_LIQUID）：液体类别。
    :liquid_type,
    # LPC `set("count", N)`：布阵箱等可消耗道具的初始次数（每实例独立递减）。
    :count,

    # LPC 打造系统字段（转换器未输出，全库丢失）：
    # - can_make / not_make：可/不可打造的装备类型，字符串列表（"all"/"甲" 或列表）
    # - power_point：打造所需点数（整数，源中有 // 注释行，回填脚本需跳过）
    # - item_origin：物品来源标记（整数，恒为 1）
    # 暂无消费端（打造系统是 P3 子系统，Q3 ❌），字段先加、loader 只读取，
    # 不产生行为变化（P7）。由 scripts/backfill_item_craft_keys.py 回填。
    {:can_make, nil},
    {:not_make, nil},
    {:power_point, nil},
    {:item_origin, nil},

    # LPC 锻造原料字段（S0 新增，配合打造子系统消费端）：
    # - material_attrib：原料品类（"stone"/"steel"/"silk"/"iron"/"magic stone" 等），
    #   干将/莫邪 `do_show`/`accept_object` 用它判定「这是不是锻造原料」。
    #   源 .c 的 `set("material_attrib", "...")`；转换器从未输出，全库丢失，
    #   由 scripts/backfill_forge_materials.py 从源 .c 回填。
    # - material_name：原料展示名（"神铁"/"上古寒铁" 等，已去色码），
    #   `create_file` 把 "这是由{material_name}炼制而成" 写进生成物描述。
    # - item_make：生成物标记（"这是玩家自炼的"），仅 S3 生成物品时置 true，
    #   用于 `discard` 退款判定；数据层不回填，默认 false。
    # 暂无消费端时不产生行为变化（P7）；loader 仅读取。
    {:material_attrib, nil},
    {:material_name, nil},
    {:item_make, false},

    # 物品侧 `add_action` 动词表（第十二批）。形如
    # `[%{verb: "play", handler: "play_qin"}]` —— verb 为玩家输入词，handler 为
    # LPC handler 函数名（`add_action` 的第一个参数）。分发/消费见
    # `Kantele.World.ItemActionDispatcher` 与 `ItemActionHandlers`。
    # 默认 `[]`（无动作），只有回填过 `actions` 的物品才带。
    {:actions, []},

    # 书册 `do_read` 的长文案（`read` 动词的直接输出；nil = 非可读书册）。
    {:read_text, nil},

    # LPC `cmds/std/apply.c` 的全局 apply 通道：`query("can_be_applied")`
    # 决定是否允许 `ob->do_apply(me)`；`apply_text` 是 do_apply 的 write 文案。
    # 另一路 `add_action("do_apply","apply")`（烟雾弹/麝香粉）走 actions 表，
    # 不依赖这两个字段。
    {:can_be_applied, false},
    {:apply_text, nil},
    {:can_apply_for_wimpy, false},

    # ---- 尸体 / 篝火 / 生肉闭环（严格对齐 LPC clone/misc/corpse.c、
    # clone/misc/needfire.c、clone/quarry/item/meat.h、d/xiyu/obj/fire.c） ----
    #
    # - raw_meat   LPC `set("only_do_effect", 1)`：生肉只能 `do_effect()` 提示，
    #              不能直接吃；`eat` 消费端据此拦截。
    # - broil_to   LPC meat.h::broil() 里 `new("/clone/food/meat")` 的目标缓存 key。
    # - fire_to    LPC wood.c/ganchai.c/shuzhi.c::fire() 里
    #              `new("/clone/misc/needfire")` 的目标缓存 key（燃料→篝火）。
    # - fire_source 火折（可点燃别的物品）；fire_count 是 LPC fire.c 的
    #              `set_temp("count", 10)` 初始次数（每实例独立扣减）。
    # - no_get / no_fire / no_light：LPC 拒绝文案（非空即拦截）。
    # - is_corpse / contents：尸体容器标记与每实例内容（contents 由运行期写入
    #              嵌入的 item.meta，不从 UCL 解析）。
    {:raw_meat, false},
    {:broil_to, nil},
    {:fire_to, nil},
    {:fire_source, false},
    {:fire_count, nil},
    {:no_get, nil},
    {:no_fire, nil},
    {:no_light, nil},
    {:is_corpse, false},
    {:contents, []},

    # #978 LPC `clone/lonely/sheying.c` 的 `set("zhen", 10)`：含沙射影铁盒里
    # 剩余的毒针数。发射时 `add("zhen", -1)`、何铁手 `do_show` 补满时
    # `set("zhen", 10)`。
    #
    # 与 `liquid` 同一套两层设计：**定义侧**（本字段）是 `create()` 给的初值，
    # **运行时**余量记在 `%Kalevala.World.Item.Instance{}.meta["zhen"]`
    # （每实例独立，见 `Kantele.World.Item.Needle`）。定义侧缺省 nil 表示
    # 该物品没有毒针概念。
    {:zhen, nil},

    # 留言板物品（LPC `inherit/misc/bboard.c`）：由 `Kantele.World.Boards`
    # 注入的 `board:<key>` 定义携带，形如
    # `%{key, board_id, capacity, name, location, aliases}`；消费端见
    # `Kantele.World.BoardService` / `ItemActions.Board`。
    {:board, nil},

    # ---- §60 backpack（LPC `inherit/item/combined.c` / `feature/user_storage.c`）----
    # - base_unit：LPC `query("base_unit")`（合并物品的基准量词，如钱币「枚」）；
    #   取出文案优先用它、缺失再回落 `unit`。由 scripts/backfill_item_backpack.py 回填。
    # - combined：LPC inherit COMBINED_ITEM 标记（query_amount/set_amount/can_combine_to
    #   只在 combined.c 上存在）。EX 一期只借它做 take ≥100 的 `can_combine_to` 门槛与
    #   随机忙的跳过条件；单实例 amount 模型（二期）不在此落地。回填脚本同上。
    # - no_clone / no_store：LPC `is_no_clone()` / `query("no_store")`（与已有的
    #   `no_put` 并列同走 loader）。此前 struct 无这两个字段 → backpack 的
    #   `Map.get(item.meta, :no_clone)` 是死分支。
    # - money_id：LPC `inherit/item/money.c` 的 `query("money_id")`（如金子 "gold"），
    #   store 钱币拒绝文案的判定源。已回填的 clone_lib 金块带 `money_id = "gold"`，
    #   但转换器从未把该键送进本 struct，此前 backpack 的 money?/1 恒 false。
    {:base_unit, nil},
    {:combined, false},
    {:no_clone, false},
    {:no_store, false},
    {:money_id, nil},

    # ---- §66 cut（LPC `inherit/misc/cutable.c` 物品侧 parts）----
    # 定义侧 parts 表（`%{part_id => [LEVEL, UNIT, NAME, NAME_LEFT, ID_LEFT,
    # ASS_PART, VERB, CLONE]}`，由 loader.parse_parts 归一化）与不可割标记；
    # 运行时 been_cut / set_from 保存在实例嵌入 item.meta（每实例独立，
    # 见 Kantele.World.Corpse.cut_source/1 与 CutEvent.grounded_instance/2）。
    {:parts, nil},
    {:no_cut, nil},
    {:default_clone, nil},

    # ---- P0-1 put/get 容器（LPC cmds/std/put.c / get.c / feature/move.c）----
    # - is_container：LPC `int is_container() { return 1; }` 标记（put.c 的
    #   `dest->is_container()` 守卫）。尸体走 :is_corpse 双路兼容
    #   （corpse.c 自带 is_container()=1），此处只标普通容器。
    # - max_encumbrance：LPC `set_max_encumbrance(N)` —— move.c 的重量容量闸
    #   （目标在祖先环境链上豁免；背包内容器不可达敌人不查此闸）。
    #   nil = 未设（非房间环境物品恒 nil，命不中此闸）。
    # - no_get_from：LPC `query("no_get_from")`（put 侧「还是不要打扰人家了。」/
    #   get from 侧的搜身守卫）。NPC/睡眠角色的同名值走运行态 tmp，不在此落地。
    # - is_depot：LPC put.c 的 `is_depot_ob()` 快捷方式守卫；全库无对象定义
    #   该谓词（仅 ganjiang/zhang 的 NPC 分支判定），预留字段待专案回填。
    {:is_container, false},
    {:max_encumbrance, nil},
    {:no_get_from, nil},
    {:is_depot, false},
    {:is_arrow, false},
    {:book_count, nil},
    # 慈善箱/功德箱 `set("amount", 30)`（LPC d/city/obj/box.c / d/suzhou/obj/box.c）
    {:amount, nil},

    # #40 梅庄：`cloth_count`（红绸可撕次数）、`no_shown`（灌木不列入 look 列表）、
    # `prep`（无忧红花 `set("prep", "on")` 介词）。
    {:cloth_count, nil},
    {:no_shown, false},
    {:prep, nil},

    # #52 白驼山竹篓（`d/baituo/obj/zhulou.c`）：
    # - reject：LPC `int reject(object ob)` 容器侧拒收回调（放东西进容器时
    #   按被放对象是否「蛇类」给不同 notify_fail）。UCL 写作
    #   `reject = { snake_msg = "..." other_msg = "..." }`；消费端 item_command。
    # - no_limit_amount：LPC `int no_limit_amount() { return 1; }`，
    #   仅影响 inherit/item/container.c 的 long()「限 制 : 否」展示。
    {:reject, nil},
    {:no_limit_amount, false},

    # #54 西域毒药（`d/xiyu/obj/sanxiaosan.c` 等）：
    # - poison_type：LPC `set("poison_type", "sanxiao_poison")`，毒药类别。
    # - can_pour / can_daub / can_drug：LPC `set("can_pour"/"can_daub"/"can_drug", 1)`，
    #   倒/涂/下毒通道的允许标记。无独立消费端时只读取免信息丢失。
    {:poison_type, nil},
    {:can_pour, false},
    {:can_daub, false},
    {:can_drug, false},

    # #55 `owner_is_killed()`（LPC adm/daemons/chard.c::make_corpse 与
    # clone/misc/corpse.c::make_corpse 在物主死亡时遍历 all_inventory 调用）：
    # 27 件 npc/obj/* 装备与丹药实现 `destruct(this_object())`，物主一死即销毁，
    # 不进尸体也不落地面。Kantele.World.Corpse.inventory_of/1 据此过滤。
    {:destruct_on_owner_death, false}
  ]

  @doc """
  归一化 armor_type：body→cloth 别名；白名单外/非字符串返回 nil
  """
  def normalize_armor_type(nil), do: nil

  def normalize_armor_type(type) when is_binary(type) do
    type = type |> String.downcase() |> String.trim()
    type = if type == "body", do: "cloth", else: type

    if type in Kantele.Character.Combat.armor_slots(), do: type
  end

  def normalize_armor_type(_), do: nil

  @doc """
  prop 白名单过滤：仅保留 applies_keys 内且值为整数的键；空表返回 nil

  LPC prop 表可含技能类加成（sword+5 等），需 Fighter.skills 通道，
  v0 不支持——白名单外的键丢弃。
  """
  def sanitize_prop(nil), do: nil

  def sanitize_prop(prop) when is_map(prop) do
    allowed = Kantele.Character.Combat.applies_keys()

    filtered =
      Enum.reduce(prop, %{}, fn {key, value}, acc ->
        atom_key =
          cond do
            is_atom(key) -> key
            is_binary(key) -> String.to_atom(key)
            true -> nil
          end

        if atom_key in allowed and is_integer(value) do
          Map.put(acc, atom_key, value)
        else
          acc
        end
      end)

    if filtered == %{}, do: nil, else: filtered
  end

  def sanitize_prop(_), do: nil

  defimpl Kalevala.Meta.Trim do
    def trim(meta) do
      Map.take(meta, [:damage, :armor])
    end
  end

  defimpl Kalevala.Meta.Access do
    def get(meta, key), do: Map.get(meta, key)

    def put(meta, key, value), do: Map.put(meta, key, value)
  end
end
