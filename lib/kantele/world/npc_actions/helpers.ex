defmodule Kantele.World.NpcActions.Helpers do
  @moduledoc """
  NPC 私有动作（`NpcAction` handler）共享 helper。

  与 `Kantele.World.RoomActions.Helpers` 同构（广播/私发桥接），另补充 NPC 私有
  动作常需的**发物**与**存在性判断**：

  - `give_item/2,3`、`give_items/3,4` —— 把物品定义实例化后放进玩家背包并落盘
    （对应 LPC `ob = new(...); ob->move(me)`）。**实现已下移到
    `Kantele.World.RoomActions.Helpers`**（房间动作也要发物），本模块只留委托。
  - `carries?/2`、`take_item/2` —— LPC `present(<name>, me)` / `destruct(ob)`：
    背包内是否有匹配该 id/别名的物品、移除第一件。**实现已下移到
    `Kantele.World.RoomActions.Helpers`**（房间动作也要用），本模块只留委托。
  - `room_has_item?/2` —— LPC `present(<name>, environment())`：房间地上是否有。
  - `family_name/1` —— 玩家门派名（`meta.family`）。
  - `flag?/2` —— 玩家 LPC `query("<flag>")`（读 `attributes` / `meta.env`）。
  - `temp/2`、`add_mark/3` —— LPC `query_temp` / `add_temp`（会话级，落 `meta.temp`）。
  - `food_full?/1` —— LPC `query("food") >= max_food_capacity()*90/100`。
  """
  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Family
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @doc "`write(msg)`：只推给当前玩家（不广播）"
  def render(conn, text), do: RoomHelpers.render_to_player(conn, text)

  @doc "`message_vision(msg, me)`：向房间广播（`$N` → `{npc}` 归一化）"
  def broadcast(conn, room_id, template, opts \\ []),
    do: RoomHelpers.broadcast_vision(conn, room_id, template, opts)

  @doc "NPC `command(\"say <text>\")`：以 NPC 名广播一句"
  def say(conn, room_id, npc_name, text),
    do: RoomHelpers.broadcast_vision(conn, room_id, "#{npc_name}说道：#{text}\n")

  @doc """
  `ob = new(<item_id>); ob->move(me)`：把 `item_id` 的一件实例放进玩家背包。

  `opts[:meta]`（map）非空时合并进实例的 `meta`（对应 LPC 发放时对副本
  `obj->set("no_sell", ...)` / `obj->set("value", ...)` 的按件改写）。
  定义缺失（`{:error, :not_found}`）时不动 `conn`。

  实现已下移到 `Kantele.World.RoomActions.Helpers.give_item/3` —— 房间动作
  （少林菩提院 `get book from hole`）也要发物，发物不该只挂在 NPC 侧。本函数
  保留为薄委托，历史调用点无需改动。
  """
  def give_item(conn, item_id, opts \\ []), do: RoomHelpers.give_item(conn, item_id, opts)

  @doc "同 `give_item/3`，发 `count` 件（LPC 田嫂发两个包子）。"
  def give_items(conn, item_id, count, opts \\ []),
    do: RoomHelpers.give_items(conn, item_id, count, opts)

  @doc """
  `present(<name>, me)`：背包内是否有 id/别名匹配 `name` 的物品

  实现自 P5-4ae 起下移到 `Kantele.World.RoomActions.Helpers.carries?/2`
  （房间动作也要用，同 `give_item/3` 的处理方式）。本函数保留为薄委托。
  """
  def carries?(character, name), do: RoomHelpers.carries?(character, name)

  @doc "`present(<name>, environment())`：房间地上是否有匹配 `name` 的物品"
  def room_has_item?(room_id, name) when is_binary(room_id) do
    Enum.any?(Room.item_instances_by_id(room_id), fn inst ->
      Kantele.World.Item.matches?(Kantele.World.Item.instance_item(inst), name)
    end)
  end

  def room_has_item?(_room_id, _name), do: false

  @doc "玩家门派名（`me->query(\"family/family_name\")`）"
  def family_name(%{meta: %{family: family}}) when is_map(family), do: Family.name(family)
  def family_name(_character), do: nil

  @doc """
  玩家 LPC `query(\"<flag>\")`：依次读 `character.attributes[flag]`、
  `character.meta.env[flag]`，缺省 `false`。
  （vendor 系统的 `is_vendor` / `bad_vendor` 用此读取；系统未建模时恒 false。）
  """
  def flag?(%{attributes: attrs} = character, flag) do
    case Map.get(attrs || %{}, flag) do
      nil -> env_flag?(character, flag)
      value -> truthy?(value)
    end
  end

  def flag?(character, flag), do: env_flag?(character, flag)

  defp env_flag?(%{meta: %{env: env}}, flag), do: truthy?(Map.get(env || %{}, flag))
  defp env_flag?(_character, _flag), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true

  @doc "`query_temp(key)`：读 `meta.temp[key]`（会话级）"
  def temp(conn, key), do: PlayerMeta.get_temp(current(conn).meta, key)

  @doc """
  `add_temp(\"mark/...\", 1)`：把 `meta.temp[key]` 自增后写回 `conn`。

  对应钱正伦的 `mark/zhenyuan_armor` / `mark/zhenyuan_weapon` 计数（会话级，
  不落盘 —— 与 LPC `add_temp` 一致）。
  """
  def add_mark(conn, key, delta \\ 1) do
    character = current(conn)
    meta = PlayerMeta.add_temp(character.meta, key, delta)
    put_character(conn, %{character | meta: meta})
  end

  @doc "`set_temp(key, value)`：写 `meta.temp[key]`（会话级）"
  def put_temp(conn, key, value) do
    character = current(conn)
    meta = PlayerMeta.put_temp(character.meta, key, value)
    put_character(conn, %{character | meta: meta})
  end

  @doc "`delete_temp(key)`：删 `meta.temp[key]`（会话级）"
  def delete_temp(conn, key) do
    character = current(conn)
    meta = PlayerMeta.delete_temp(character.meta, key)
    put_character(conn, %{character | meta: meta})
  end

  @doc "`set(\"<key>\", value)` 等价：写 `meta.env[key]`（LPC `set()` 属性仓库）"
  def put_env(conn, key, value) do
    character = current(conn)
    env = character.meta |> Map.get(:env, %{}) |> Map.put(key, value)
    put_character(conn, %{character | meta: Map.put(character.meta, :env, env)})
  end

  @doc "`delete(\"<key>\")` 等价：删 `meta.env[key]`"
  def delete_env(conn, key) do
    character = current(conn)
    env = character.meta |> Map.get(:env, %{}) |> Map.delete(key)
    put_character(conn, %{character | meta: Map.put(character.meta, :env, env)})
  end

  @doc """
  `ob = present(<name>, me); destruct(ob)` 等价：从背包移除第一件匹配 `name` 的实例。

  返回 `{removed?, conn}`。`removed?` 供 handler 决定是否播报「注销」之类文案
  （LPC `present(...)` 命中与否）。

  实现自 P5-4ae 起下移到 `Kantele.World.RoomActions.Helpers.take_item/2`
  （长安巡捕房 `open door` 要 `destruct(key)`，房间动作也要用）。本函数保留为
  薄委托。
  """
  def take_item(conn, name), do: RoomHelpers.take_item(conn, name)

  @doc """
  `RANK_D->query_respect(me)` 等价：对玩家的敬称。

  对照 LPC `adm/daemons/rankd.c:748-831`：按 gender + class + age 返回称谓。
  女性：bonze（小师太/师太）、taoist（小仙姑/仙姑）、默认（小姑娘/姑娘/大婶/婆婆）；
  男性：bonze（小师父/大师）、taoist（道兄/道长）、scholar（小相公/相公/老先生）、
  fighter/swordsman（小老弟/壮士/老前辈）、默认（小兄弟/壮士/老爷子）。
  缺省年龄按 20 岁处理，缺省性别「男性」，缺省 class 走默认分支。

  GAP #758：此前尊称系统未建模，统一返回「大侠」；现按 LPC 原文逐条复刻。
  """
  # `BornFamilyReply.render_text/3` 在只做占位符替换、拿不到提问者结构时传 nil，
  # 保持旧「统一大侠」的兜底（否则 nil.meta 直接崩）。
  def respect(nil), do: "大侠"

  def respect(character) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    family = Map.get(meta, :family) || %{}

    # gender/age 为 UCL 顶层键（meta.gender / meta.age），也可能落在 env 内：兼顾两处
    gender =
      Map.get(meta, :gender) || Map.get(meta, "gender") ||
        Map.get(env, :gender) || Map.get(env, "gender") || "男性"

    char_class =
      Map.get(meta, :class) || Map.get(meta, "class") ||
        Map.get(family, :class) || Map.get(family, "class")

    age =
      Map.get(meta, :age) || Map.get(meta, "age") ||
        Map.get(env, :age) || Map.get(env, "age") || 20

    cond do
      gender == "女性" -> respect_female(char_class, age)
      true -> respect_male(char_class, age)
    end
  end

  defp respect_female("bonze", age) when is_integer(age) and age < 18, do: "小师太"
  defp respect_female("bonze", _age), do: "师太"

  defp respect_female("taoist", age) when is_integer(age) and age < 18, do: "小仙姑"
  defp respect_female("taoist", _age), do: "仙姑"

  defp respect_female(nil, age) when is_integer(age) and age < 18, do: "小姑娘"
  defp respect_female(nil, age) when is_integer(age) and age < 30, do: "姑娘"
  defp respect_female(nil, age) when is_integer(age) and age < 40, do: "大婶"
  defp respect_female(nil, _age), do: "婆婆"

  defp respect_female(_class, age) when is_integer(age) and age < 18, do: "小姑娘"
  defp respect_female(_class, age) when is_integer(age) and age < 30, do: "姑娘"
  defp respect_female(_class, age) when is_integer(age) and age < 40, do: "大婶"
  defp respect_female(_class, _age), do: "婆婆"

  defp respect_male("bonze", age) when is_integer(age) and age < 18, do: "小师父"
  defp respect_male("bonze", _age), do: "大师"

  defp respect_male("taoist", age) when is_integer(age) and age < 18, do: "道兄"
  defp respect_male("taoist", _age), do: "道长"

  defp respect_male("scholar", age) when is_integer(age) and age < 18, do: "小相公"
  defp respect_male("scholar", age) when is_integer(age) and age < 50, do: "相公"
  defp respect_male("scholar", _age), do: "老先生"

  defp respect_male("fighter", age) when is_integer(age) and age < 18, do: "小老弟"
  defp respect_male("fighter", age) when is_integer(age) and age < 50, do: "壮士"
  defp respect_male("fighter", _age), do: "老前辈"

  defp respect_male("swordsman", age) when is_integer(age) and age < 18, do: "小老弟"
  defp respect_male("swordsman", age) when is_integer(age) and age < 50, do: "壮士"
  defp respect_male("swordsman", _age), do: "老前辈"

  defp respect_male(nil, age) when is_integer(age) and age < 20, do: "小兄弟"
  defp respect_male(nil, age) when is_integer(age) and age < 50, do: "壮士"
  defp respect_male(nil, _age), do: "老爷子"

  defp respect_male(_class, age) when is_integer(age) and age < 20, do: "小兄弟"
  defp respect_male(_class, age) when is_integer(age) and age < 50, do: "壮士"
  defp respect_male(_class, _age), do: "老爷子"

  @doc """
  `gender_pronoun(sex)` 等价：按性别返回第三人称代词（LPC `adm/single/simul_efun/gender.c:8`）。

  男性 / 中性神 / 无性 → 「他」；女性 → 「她」；雄性 / 雌性 / 其它 → 「它」。
  供战斗文案 `$p`/`$P` 与问询文案 `$p` 渲染时使用，避免把名字硬编码为代词位。
  """
  def gender_pronoun("女性"), do: "她"
  def gender_pronoun("男性"), do: "他"
  def gender_pronoun("中性神"), do: "他"
  def gender_pronoun("无性"), do: "他"
  def gender_pronoun("雄性"), do: "它"
  def gender_pronoun("雌性"), do: "它"
  def gender_pronoun(_), do: "它"

  @doc """
  `gender_self(sex)` 等价：恒返回「你」（LPC `adm/simul_efun/gender.c:3`）。
  """
  def gender_self(_), do: "你"

  @doc """
  `RANK_D->query_self(me)` 等价：按 gender + class + age 返回自称（LPC `adm/daemons/rankd.c:923-992`）。

  女性：bonze（贫尼/老尼）、taoist（贫道）、默认（小女子/妾身/老身）；
  男性：bonze（小衲/贫僧/老衲）、taoist（小道/贫道/老道）、scholar（晚生/不才）、
  fighter/swordsman/默认（在下/老头子）。缺省年龄按 20 岁、性别「男性」、
  缺省 class 走默认分支。
  """
  def self(nil), do: "老头子"

  def self(%{meta: meta} = character) do
    env = Map.get(meta || %{}, :env) || %{}
    family = Map.get(meta || %{}, :family) || %{}

    # gender/age 为 UCL 顶层键（meta.gender / meta.age），也可能落在 env 内：兼顾两处
    gender =
      Map.get(meta, :gender) || Map.get(meta, "gender") ||
        Map.get(env, :gender) || Map.get(env, "gender") || "男性"

    char_class =
      Map.get(meta, :class) || Map.get(meta, "class") ||
        Map.get(family, :class) || Map.get(family, "class")

    age =
      Map.get(meta, :age) || Map.get(meta, "age") ||
        Map.get(env, :age) || Map.get(env, "age") || 20

    cond do
      gender == "女性" -> self_female(char_class, age)
      true -> self_male(char_class, age)
    end
  end

  def self(character) when is_map(character) do
    gender = Map.get(character, :gender) || Map.get(character, "gender") || "男性"
    char_class = Map.get(character, :class) || Map.get(character, "class")
    age = Map.get(character, :age) || Map.get(character, "age") || 20

    cond do
      gender == "女性" -> self_female(char_class, age)
      true -> self_male(char_class, age)
    end
  end

  defp self_female("bonze", age) when is_integer(age) and age < 50, do: "贫尼"
  defp self_female("bonze", _age), do: "老尼"

  defp self_female("taoist", _age), do: "贫道"

  defp self_female(nil, age) when is_integer(age) and age < 20, do: "小女子"
  defp self_female(nil, age) when is_integer(age) and age > 50, do: "老身"
  defp self_female(nil, _age), do: "妾身"

  defp self_female(_class, age) when is_integer(age) and age < 50, do: "贫尼"
  defp self_female(_class, _age), do: "老尼"

  defp self_male("bonze", age) when is_integer(age) and age < 18, do: "小衲"
  defp self_male("bonze", age) when is_integer(age) and age < 40, do: "贫僧"
  defp self_male("bonze", _age), do: "老衲"

  defp self_male("taoist", age) when is_integer(age) and age < 18, do: "小道"
  defp self_male("taoist", age) when is_integer(age) and age < 30, do: "贫道"
  defp self_male("taoist", _age), do: "老道"

  defp self_male("scholar", age) when is_integer(age) and age < 30, do: "晚生"
  defp self_male("scholar", _age), do: "不才"

  defp self_male(nil, age) when is_integer(age) and age < 50, do: "在下"
  defp self_male(nil, _age), do: "老头子"

  defp self_male(_class, age) when is_integer(age) and age < 50, do: "在下"
  defp self_male(_class, _age), do: "老头子"

  @doc """
  `RANK_D->query_self_rude(me)` 等价：粗鲁自称（LPC `adm/daemons/rankd.c:994-1050+`）。

  女性：bonze（贫尼/老尼）、taoist（本仙姑）、默认（本姑娘/本姑奶奶/老娘）；
  男性：bonze（大和尚我/老和尚我）、taoist（本山人/老道我）、scholar（本相公/老夫子我）、
  fighter/swordsman/默认（本少爷我/本老公我/老不死）。缺省同上。
  """
  def self_rude(nil), do: "老不死"

  def self_rude(%{meta: meta} = character) do
    env = Map.get(meta || %{}, :env) || %{}
    family = Map.get(meta || %{}, :family) || %{}

    gender =
      Map.get(meta, :gender) || Map.get(meta, "gender") ||
        Map.get(env, :gender) || Map.get(env, "gender") || "男性"

    char_class =
      Map.get(meta, :class) || Map.get(meta, "class") ||
        Map.get(family, :class) || Map.get(family, "class")

    age =
      Map.get(meta, :age) || Map.get(meta, "age") ||
        Map.get(env, :age) || Map.get(env, "age") || 20

    cond do
      gender == "女性" -> self_rude_female(char_class, age)
      true -> self_rude_male(char_class, age)
    end
  end

  def self_rude(character) when is_map(character) do
    gender = Map.get(character, :gender) || Map.get(character, "gender") || "男性"
    char_class = Map.get(character, :class) || Map.get(character, "class")
    age = Map.get(character, :age) || Map.get(character, "age") || 20

    cond do
      gender == "女性" -> self_rude_female(char_class, age)
      true -> self_rude_male(char_class, age)
    end
  end

  defp self_rude_female("bonze", age) when is_integer(age) and age < 50, do: "贫尼"
  defp self_rude_female("bonze", _age), do: "老尼"

  defp self_rude_female("taoist", _age), do: "本仙姑"

  defp self_rude_female(nil, age) when is_integer(age) and age < 20, do: "本姑娘"
  defp self_rude_female(nil, age) when is_integer(age) and age < 30, do: "本姑奶奶"
  defp self_rude_female(nil, _age), do: "老娘"

  defp self_rude_female(_class, age) when is_integer(age) and age < 50, do: "贫尼"
  defp self_rude_female(_class, _age), do: "老尼"

  defp self_rude_male("bonze", age) when is_integer(age) and age < 50, do: "大和尚我"
  defp self_rude_male("bonze", _age), do: "老和尚我"

  defp self_rude_male("taoist", age) when is_integer(age) and age < 30, do: "本山人"
  defp self_rude_male("taoist", _age), do: "老道我"

  defp self_rude_male("scholar", age) when is_integer(age) and age < 50, do: "本相公"
  defp self_rude_male("scholar", _age), do: "老夫子我"

  defp self_rude_male(nil, age) when is_integer(age) and age < 20, do: "本少爷我"
  defp self_rude_male(nil, age) when is_integer(age) and age < 40, do: "本老公我"
  defp self_rude_male(nil, _age), do: "老不死"

  defp self_rude_male(_class, age) when is_integer(age) and age < 20, do: "本少爷我"
  defp self_rude_male(_class, age) when is_integer(age) and age < 40, do: "本老公我"
  defp self_rude_male(_class, _age), do: "老不死"

  @doc """
  `chatter.c short()` 等价：按 LPC `clone/user/chatter.c:383-397` 拼接显示名。

  形如 `「nickname」title name(id)` —— nickname 用「」包裹并置于最前，
  title 紧贴 name（有 nickname 时无空格，无 nickname 时空格分隔）。
  供聊天魂魄、NPC 短名展示等消费端使用，保持 `ex ≥ LPC`（LPC 无 nickname/title
  时退化为 `name(id)`，EX 同上）。
  """
  def short(%{name: name, id: id} = character) do
    meta = Map.get(character, :meta, %{})
    nickname = Map.get(meta, :nickname) || Map.get(meta, "nickname")
    title = Map.get(meta, :title) || Map.get(meta, "title")

    str = "#{name}(#{id})"

    has_nick = is_binary(nickname) and byte_size(nickname) > 0
    has_title = is_binary(title) and byte_size(title) > 0

    cond do
      has_nick and has_title ->
        "「#{nickname}」#{title}#{str}"

      has_nick ->
        "「#{nickname}」#{str}"

      has_title ->
        "#{title} #{str}"

      true ->
        str
    end
  end

  def short(name, id \\ nil) when is_binary(name) do
    if id, do: "#{name}(#{id})", else: name
  end

  @doc """
  `RANK_D->query_rude(me)` 等价：对玩家的贬称（LPC `adm/daemons/rankd.c:833`）。

  与 `respect/1` 同源：按 gender + class + age 返回称谓，逐条复刻 rankd.c
  的女性/男性 × bonze/taoist/scholar/默认 分支。缺省年龄 20、性别「男性」、
  class 走默认分支（与 LPC `query()` 返回 0 时的行为一致）。

  用于 NPC 辱骂式台词（#913 枯荣 start_fight 的 `query_rude` 插槽）。
  """
  def rude(nil), do: "家伙"

  def rude(character) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    attrs = Map.get(character, :attributes) || %{}
    family = Map.get(meta, :family) || %{}
    gender =
      Map.get(meta, :gender) || Map.get(meta, "gender") ||
        Map.get(env, :gender) || Map.get(env, "gender") || "男性"
    char_class =
      Map.get(meta, :class) || Map.get(meta, "class") ||
        Map.get(family, :class) || Map.get(family, "class")
    age =
      Map.get(meta, :age) || Map.get(meta, "age") ||
        Map.get(env, :age) || Map.get(env, "age") || 20

    cond do
      override = rank_override(attrs, env, "rude") -> override
      Map.get(character, :id) == "mudren" -> "神棍"
      gender == "女性" -> rude_female(char_class, age)
      true -> rude_male(char_class, age)
    end
  end

  # LPC `if (stringp(str = ob->query("rank_info/rude"))) return str;`
  defp rank_override(attrs, env, key) do
    Map.get(attrs, "rank_info/#{key}") || Map.get(attrs, "rank_info_#{key}") ||
      Map.get(env, "rank_info/#{key}") || Map.get(env, :"rank_info/#{key}")
  end

  defp rude_female("bonze", age) when is_integer(age) and age < 18, do: "小贼尼"
  defp rude_female("bonze", age) when is_integer(age) and age < 30, do: "贼尼"
  defp rude_female("bonze", _age), do: "老贼尼"

  defp rude_female("taoist", age) when is_integer(age) and age < 18, do: "小妖女"
  defp rude_female("taoist", age) when is_integer(age) and age < 30, do: "妖女"
  defp rude_female("taoist", _age), do: "老妖婆"

  defp rude_female(_class, age) when is_integer(age) and age < 18, do: "小娘皮"
  defp rude_female(_class, age) when is_integer(age) and age < 25, do: "小贱人"
  defp rude_female(_class, age) when is_integer(age) and age < 40, do: "贼婆娘"
  defp rude_female(_class, _age), do: "死老太婆"

  defp rude_male("bonze", age) when is_integer(age) and age < 18, do: "小贼秃"
  defp rude_male("bonze", age) when is_integer(age) and age < 50, do: "死秃驴"
  defp rude_male("bonze", _age), do: "老秃驴"

  defp rude_male("taoist", age) when is_integer(age) and age < 18, do: "小杂毛"
  defp rude_male("taoist", age) when is_integer(age) and age < 30, do: "死牛鼻子"
  defp rude_male("taoist", _age), do: "老杂毛"

  defp rude_male("scholar", age) when is_integer(age) and age < 18, do: "小书呆子"
  defp rude_male("scholar", age) when is_integer(age) and age < 50, do: "臭书呆子"
  defp rude_male("scholar", _age), do: "老童生"

  defp rude_male(_class, age) when is_integer(age) and age < 18, do: "小兔崽子"
  defp rude_male(_class, age) when is_integer(age) and age < 20, do: "小王八蛋"
  defp rude_male(_class, age) when is_integer(age) and age < 30, do: "直娘贼"
  defp rude_male(_class, age) when is_integer(age) and age < 50, do: "臭贼"
  defp rude_male(_class, age) when is_integer(age) and age < 80, do: "老匹夫"
  defp rude_male(_class, _age), do: "老不死"

  @doc """
  `query("food") >= max_food_capacity()*90/100`

  食物**当前值**尚未建模（属 O4 饥饿系统）：`meta.vitals` 无 `food` 字段时按 `0`
  计，于是新玩家（未吃饱）= 未满，守卫放行。容量走 `Kantele.Feature.Damage`。
  """
  def food_full?(conn) do
    character = current(conn)
    food = food_value(character)
    max = max_food(character)
    is_integer(max) and max > 0 and food >= div(max * 90, 100)
  end

  defp food_value(character) do
    case Map.get(character.meta || %{}, :vitals) do
      %{} = vitals -> Map.get(vitals, :food) || 0
      _ -> 0
    end
  end

  defp max_food(character) do
    Kantele.Feature.Damage.max_food_capacity(character)
  rescue
    _ -> 0
  end

  # 当前生效的 character：`put_character/2` 只写 `private.update_character`，
  # 后续 helper 必须经此读取，否则会丢掉同一 handler 内先前的改动。
  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
