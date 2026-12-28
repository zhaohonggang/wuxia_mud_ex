defmodule Kantele.Character.Look2Command do
  @moduledoc """
  详细查看命令：`look2 [<物品>|<人物>|<方向>] [of <here|me|人物>]`
  （LPC `cmds/std/look2.c`），兼供 `look <目标>` 复用（LPC `cmds/std/look.c`）。

  ## `look` 与 `look2` 共享实现（P0-4）

  LPC 两文件除 `description()` 容貌表外同构，故目标查看共用本模块流水线，
  用 `opts.variant` 分流（`run/2` 默认 `:look2`；`look` 走
  `run_look_target/2` 入口，见 `LookCommand`）：

  | 差异点 | `:look2`（默认） | `:look` |
  |---|---|---|
  | 相貌表 | 粗档无色码（`Look2.description/1`） | 40 档带色码（`Look2.description_look/1`） |
  | `□` 后空格 | `"  □"` | `"  □ "`（look.c 的 wielded/worn 行） |
  | 附加属性分隔符行 | `"\n-----…\n"` | `"-----…\n"`（无前导换行） |

  `look` 的**裸房间视图**不在此模块（结构化 `room/look` 事件，EX 既有形态），
  本模块只承接 `look <目标>` 的纯文字路径。远望方向、失败语、盯视广播、
  狂暴对视与 `look2` 完全一致（两 LPC 文件同构）。

  ## 与 LPC 的对应

  | LPC | EX |
  |---|---|
  | `main/2` | `run/2`（`<objid> of <where>` 语法 + `present` 回退链） |
  | `look_room/3` | `look_room/2`（**文字版**房间视图） |
  | `look_item/2` | `look_item/2`（长描述 + 附加属性 + 耐久度 + 内容物） |
  | `look_living/2` | `look_living/2`（年龄/相貌/纹身/武功档次/关系/装备） |
  | `look_room_item/2` | `look_room_item/2`（房间 `item_desc` → 出口 → 失败语） |
  | `look_equiped/3` | `look_equiped/2` |
  | `tough_level/1` `getdam/2` `description/1` | `Kantele.Character.Look2`（纯函数层） |
  | `ENCHASE_D->special_desc/1` | `Kantele.Item.SpecialDesc.special_desc/1` |

  ## 输出形态

  LPC 的 `look2` 是**纯文字**命令（`tell_object` / `message("vision", …)`），
  与 `look` 的房间结构化视图不同。所以这里走 `CommandView "text"`，输出一整段
  文字，不发 `Room.Info` 事件。

  ## 已知差异（EX 数据层限制，非本层简化）

  1. **纹身文字**（LPC `tattoo/face_long` 等）：EX 的 `stats.tattoo` 只存属性
     加成（`%{str:, int:, con:, dex:, per:}`），没有「脸上刺有XXX」这类**文字**。
     LPC 侧该字段只由 `adm/npc/qingyangzi.c` 写入。代码按同一形状读取
     （`meta.env["tattoo/face_long"]` 等），数据到位即自动生效。
  2. **死亡保护 `die_guard`**：EX 存在**会话**（`conn.session`）里，房间侧看不到
     别人的会话，所以「看别人」时只能读到自己的 `die_guard`。
  3. **`is_chatter()`**：LPC 的聊天魂魄是独立 clone 类型，EX 无对应实体，这里按
     「NPC 且标记为 chatter」判定，实际恒为 false（不影响任何现有数据）。
  4. **`auto_fight`**：EX 的 `Kantele.Combat.Engine.auto_fight/3` 仍是桩实现，
     狂暴对视的**文案**（「突然转过头来瞪你一眼。」）完整保留，自动开打环节
     沿用现有桩。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.Character.Look2
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Messages
  alias Kantele.Item.SpecialDesc
  alias Kantele.World.ChineseNumber
  alias Kantele.World.Corpse
  alias Kantele.World.Item
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room

  # ---- ANSI（LPC mudcore/include/ansi.h）----
  @nor "\e[0m"
  @hic "\e[1;36m"
  @hig "\e[1;32m"
  @wht "\e[37m"
  @bold "\e[1m"

  # LPC `look_equiped` 里 "wielded" / "worn" 两类
  @weapon_slots [:weapon, :secondary_weapon]
  @armor_slots [:cloth, :head, :feet, :waist, :hands, :neck, :cloak, :finger]

  # LPC sort_string/2 不折行的尾随标点（同 cook_command.ex）
  @no_break_graphemes [
    "’",
    "”",
    "、",
    "。",
    "！",
    "）",
    "，",
    "：",
    "；",
    "？",
    " ",
    "!",
    "\"",
    "'",
    ")",
    ",",
    ".",
    ":",
    ";",
    "?"
  ]

  def run_bare(conn, _params), do: run(conn, %{"rest" => ""})

  def run(conn, params), do: run(conn, params, :look2)

  # `look <目标>` 的统一入口（由 LookCommand 调用）：与 `look2 <目标>` 同流水线，
  # 仅相貌表与两处字面细节按 look.c 原文分流（见 moduledoc）。
  def run_look_target(conn, params), do: run(conn, params, :look)

  defp run(conn, params, variant) do
    character = conn.character
    arg = params |> Map.get("rest", "") |> to_string() |> String.trim()

    cond do
      # LPC `if (!arg) result = look_room(me, environment(me), 0);`
      arg == "" ->
        if variant == :look do
          # 裸 `look` 仍走结构化房间视图（EX 既有形态，不经文字版）
          conn
          |> event("room/look")
          |> assign(:prompt, false)
        else
          look_room(conn, character)
        end

      true ->
        case parse_of(arg) do
          {:of, objid, where} -> resolve_of(conn, character, objid, where, variant)
          :none -> resolve_plain(conn, character, arg, variant)
        end
    end
  end

  # ---- 参数解析：`<objid> of <where>` ----
  #
  # LPC `sscanf(arg, "%s of %s", objid, where) == 2`：两个 `%s` 各吃一个**词**，
  # 中间是字面量 " of "（C scanf 里空白可匹配零个或多个空白）。这里用等价正则：
  # 首词 + 空白 + "of" + 可选空白 + 末词。匹配到两个词才算命中，否则整串退回
  # `present(arg, …)` 路径。
  defp parse_of(arg) do
    case Regex.run(~r/^(\S+)\s+of\s*(\S+)/, arg) do
      [_, objid, where] -> {:of, objid, where}
      _ -> :none
    end
  end

  # ---- `<objid> of here|me|<人物>` ----

  defp resolve_of(conn, character, objid, where, variant) do
    snapshot = room_snapshot(conn, character)

    case where do
      "here" ->
        case present_in_room(conn, character, objid) do
          {:ok, target} -> describe(conn, character, target, variant)
          :error -> fail(conn, "那里没有这样东西。\n")
        end

      "me" ->
        case present_in_self(character, objid) do
          {:ok, target} -> describe(conn, character, target, variant)
          :error -> fail(conn, "那里没有这样东西。\n")
        end

      _ ->
        case find_room_character(snapshot, character, where) do
          nil ->
            fail(conn, "你要看哪里的东西？\n")

          person ->
            if same?(person, character) do
              case present_in_self(character, objid) do
                {:ok, target} -> describe(conn, character, target, variant)
                :error -> fail(conn, "那里没有这样东西。\n")
              end
            else
              case find_equipped(person, objid) do
                nil ->
                  fail(conn, "这人好像并没有漏出来你想看的东西啊。\n")

                item_view ->
                  broadcast_stare(conn, character, person, item_view.name)
                  describe(conn, character, {:item, item_view}, variant)
              end
            end
        end
    end
  end

  # ---- 普通 `look2 <arg>` ----
  #
  # LPC：`present(arg, environment(me))` → `present(arg, me)` → `look_room_item`。

  defp resolve_plain(conn, character, arg, variant) do
    case present_in_room(conn, character, arg) do
      {:ok, target} ->
        describe(conn, character, target, variant)

      :error ->
        case present_in_self(character, arg) do
          {:ok, target} -> describe(conn, character, target, variant)
          :error -> look_room_item(conn, character, arg)
        end
    end
  end

  # ---- 目标解析 ----

  defp present_in_room(conn, character, keyword) do
    snapshot = room_snapshot(conn, character)

    case find_item(room_items(snapshot), keyword) do
      {:ok, instance} ->
        {:ok, {:item, item_view(instance)}}

      :error ->
        case find_room_character(snapshot, character, keyword) do
          nil -> :error
          person -> {:ok, {:character, person}}
        end
    end
  end

  defp present_in_self(character, keyword) do
    case find_item(character.inventory || [], keyword) do
      {:ok, instance} ->
        {:ok, {:item, item_view(instance)}}

      :error ->
        case find_equipped(character, keyword) do
          nil -> :error
          view -> {:ok, {:item, view}}
        end
    end
  end

  # 房间里找到的人：排除自己。
  defp find_room_character(snapshot, me, keyword) do
    snapshot
    |> room_characters()
    |> Enum.reject(fn c -> same?(c, me) end)
    |> Enum.find(fn c -> match_name?(c, keyword) end)
  end

  # LPC `present(str, env)` 的名字/别名匹配。
  defp find_item(instances, keyword) do
    Enum.find(instances, fn instance ->
      match_item?(instance, keyword)
    end)
    |> case do
      nil -> :error
      instance -> {:ok, instance}
    end
  end

  defp match_item?(instance, keyword) do
    item = Item.instance_item(instance)

    Item.matches?(item, keyword) or
      (is_binary(instance.id) and String.downcase(instance.id) == String.downcase(keyword))
  rescue
    _ -> false
  end

  defp match_name?(character, keyword) do
    name = to_string(Map.get(character, :name) || "")
    id = to_string(Map.get(character, :id) || "")

    String.downcase(name) == String.downcase(keyword) or
      String.downcase(id) == String.downcase(keyword)
  end

  # 别人身上「露出来」的东西：装备槽 + 手持（LPC `obj->query("equipped")` 或
  # `env->query_temp("handing") == obj`）。
  defp find_equipped(character, keyword) do
    equipped = equipped_map(character)

    weapon =
      Enum.find_value(@weapon_slots, fn slot ->
        snapshot = Map.get(equipped, slot)
        snapshot && snapshot_matches?(snapshot, keyword) && snapshot_view(slot, snapshot)
      end)

    armor =
      Enum.find_value(@armor_slots, fn slot ->
        snapshot = Map.get(equipped, slot)
        snapshot && snapshot_matches?(snapshot, keyword) && snapshot_view(slot, snapshot)
      end)

    handing =
      case Map.get(equipped, :handing) do
        nil -> nil
        snapshot -> if snapshot_matches?(snapshot, keyword), do: snapshot_view(:handing, snapshot)
      end

    weapon || armor || handing
  end

  defp snapshot_matches?(snapshot, keyword) do
    name = to_string(Map.get(snapshot, :name) || "")
    String.downcase(name) == String.downcase(keyword) or String.starts_with?(name, keyword <> " ")
  end

  defp equipped_map(character) do
    meta = Map.get(character, :meta) || %{}
    combat = Map.get(meta, :combat) || %{}
    Map.get(combat, :equipped) || %{}
  end

  # ---- 分派：人物 → look_living，物品 → look_item ----

  defp describe(conn, me, {:character, person}, variant) do
    look_living(conn, me, person, variant)
  end

  defp describe(conn, me, {:item, view}, variant) do
    look_item(conn, me, view, variant)
  end

  # ---- look_item（LPC look_item/2）----

  defp look_item(conn, me, view, variant) do
    # LPC `str = obj->long()`。房间/背包里的物品有完整定义（description），
    # 别人装备槽里的**快照**只有 name —— 兜底用名称（LPC long() 默认也是 name）。
    # 留言板（bboard.c）的 long() 是动态的（留言列表 + 未读高亮 + noname_room 限制）。
    str =
      if Map.get(view, :board) && Map.get(view, :item_def) do
        Kantele.World.BoardDisplay.long_text(view.item_def, me, Map.get(me, :room_id))
      else
        view.description || view.name || ""
      end

    str = str <> prop_block(view.prop, variant)

    str = str <> daub_block(me, view)

    str =
      case view.consistence do
        nil -> str
        consistence -> str <> "耐久度：" <> @wht <> "#{consistence}%" <> "\n" <> @nor
      end

    contents = view.contents || []

    if contents == [] do
      text(conn, str)
    else
      header =
        if view.corpse? do
          "里面的遗物有：\n"
        else
          "里面有：\n"
        end

      text(conn, str <> header <> contents_block(contents))
    end
  end

  # LPC look2.c L344-379：附加属性块
  #
  # 两文件仅分隔行有别：look2 的分隔行带前导换行（`"\n-----…\n"`，与上一行
  # 隔开一条空行）；look.c 是 `"-----…\n"` 紧跟序号行（L426）。其余完全一致。
  defp prop_block(prop, variant) when is_map(prop) and map_size(prop) > 0 do
    body =
      Enum.map(prop, fn {key, value} ->
        desc = SpecialDesc.special_desc(key)
        sign = if int(value) > 0, do: "+", else: "-"

        @hic <>
          desc <>
          String.pad_leading(sign, 10) <>
          String.pad_trailing(to_string(abs(int(value))), 5) <> "\n" <> @nor
      end)
      |> Enum.join()

    separator =
      if variant == :look do
        "-------------------------------------\n"
      else
        "\n-------------------------------------\n"
      end

    "---------------附加属性--------------\n" <> body <> separator
  end

  defp prop_block(_, _variant), do: ""

  # LPC look2.c L381-415：物品上的毒
  defp daub_block(me, view) do
    case view.daub do
      nil -> ""
      poison when is_map(poison) -> daub_poison_block(me, poison)
      _ -> ""
    end
  end

  defp daub_poison_block(me, poison) do
    remain = int(poison["remain"])

    if remain <= 0 do
      ""
    else
      my_id = Map.get(me, :id)
      poison_id = poison["id"]
      poison_name = poison["name"] || "毒"
      who_id = poison["who_id"]

      cond do
        poison_id && poison_id == my_id ->
          @hig <> "你发现这上面还有你炼制的" <> poison_name <> @hig <> "呢。\n" <> @nor

        who_id && who_id == my_id ->
          @hig <> "这上面还有你亲手布下的" <> poison_name <> @hig <> "呢。\n" <> @nor

        true ->
          @hig <> "忽然间你发现上面似乎泛着一些奇异荧光" <> maybe_poison_name(me, poison_name) <> "。\n" <> @nor
      end
    end
  end

  # LPC：毒术 >= 120 才能看出是什么毒。
  defp maybe_poison_name(me, poison_name) do
    if poison_skill(me) >= 120 do
      "，可能是" <> poison_name
    else
      ""
    end
  end

  # LPC look2.c L449-476：内容物清单
  defp contents_block(contents) do
    contents
    |> Enum.group_by(fn c -> c.name end)
    |> Enum.sort_by(fn {name, _} -> name end)
    |> Enum.map(fn {name, entries} ->
      marker = if Enum.any?(entries, & &1.equipped), do: @hic <> "  □" <> @nor, else: "    "

      count_text =
        if length(entries) > 1 do
          ChineseNumber.chinese(length(entries)) <> unit_of(entries)
        else
          ""
        end

      marker <> count_text <> name <> "\n"
    end)
    |> Enum.join()
  end

  defp unit_of(entries) do
    entries
    |> Enum.find_value(fn c -> if is_binary(c.unit) and c.unit != "", do: c.unit end)
    |> Kernel.||("")
  end

  # ---- look_living（LPC look_living/2）----

  defp look_living(conn, me, obj, variant) do
    meta = Map.get(obj, :meta) || %{}
    gender = Look2.gender_of(obj)
    pro = if same?(obj, me), do: Helpers.gender_self(gender), else: Helpers.gender_pronoun(gender)

    # LPC L661-665：玩家未投胎（元神状态）
    if Look2.player?(obj) and not born?(meta) do
      text(conn, pro <> "还没有投胎，只有一股元神，什么都看不到耶！\n")
    else
      look_living_body(conn, me, obj, meta, pro, variant)
    end
  end

  defp look_living_body(conn, me, obj, meta, pro, variant) do
    # LPC L667-675：被别人盯着看时的 vision 广播
    unless same?(obj, me) do
      broadcast_watching(conn, me, obj)
    end

    str = league_prefix(meta) <> long_of(obj, me)

    str = str <> riding_line(obj, pro)

    str = str <> age_line(obj, meta, pro)

    desc = if variant == :look, do: Look2.description_look(obj), else: Look2.description(obj)
    str = if desc == "", do: str, else: str <> pro <> desc

    str = str <> tattoo_lines(obj, meta, pro)

    str =
      str <>
        pro <>
        "武功看起来好象" <> tough_of(obj) <> "，" <> "出手似乎" <> heavy_of(meta) <> "。\n"

    str = str <> relation_lines(conn, me, obj, meta, pro)

    str = str <> family_lines(me, obj, meta, pro)

    str = str <> status_lines(obj, meta, pro)

    str = str <> poison_line(me, obj, meta, pro)

    str = str <> look_equiped(obj, meta, pro, variant)

    # ⚠️ `text/2` 返回**新** conn（渲染会写进 conn.output），必须接住，
    # 否则后面的 `maybe_berserk/4` 拿到的还是旧 conn，输出整段丢失。
    conn = text(conn, str)

    # LPC L876-882：狂暴对视（正邪值相反且差距过大时对方会翻脸）
    maybe_berserk(conn, me, obj, meta)
  end

  # LPC L677-682
  defp league_prefix(meta) do
    case Map.get(meta, :league) do
      %{} = league ->
        case Map.get(league, :league_name) || Map.get(league, "league_name") do
          name when is_binary(name) and name != "" -> @hig <> "「" <> name <> "」" <> @nor
          _ -> ""
        end

      _ ->
        ""
    end
  end

  # LPC `obj->long()`：玩家没有 long 属性 → 返回名字；NPC 用 loader 的 description。
  # 特例：王语嫣（d/xiaoyao/npc/wangyuyan.c）按查看者性别分叉返回三套文案。
  defp long_of(obj, viewer) do
    if Look2.player?(obj) do
      to_string(Map.get(obj, :name) || "")
    else
      wangyuyan_long(obj, viewer) ||
        case Map.get(obj, :description) do
          description when is_binary(description) and description != "" -> description
          _ -> to_string(Map.get(obj, :name) || "")
        end
    end
  end

  defp wangyuyan_long(obj, viewer) do
    id = to_string(Map.get(obj, :id) || "")
    name = to_string(Map.get(obj, :name) || "")

    if name == "王语嫣" or String.contains?(id, "wangyuyan") do
      case Look2.gender_of(viewer || %{}) do
        "男性" ->
          "眼前是如此一位美貌女子，无法用言辞形容。便是天上仙女，只怕也不过如此。\n"

        "女性" ->
          "你心前如遭痛击，眼前女子如此美貌，大概自己再长一百年也比不上了。\n"

        _ ->
          "一位仙女般的女子里在面前，不带一丝人间烟火气，你真后悔当初一刀爽快了。\n"
      end
    else
      nil
    end
  end

  # LPC L683-684：骑乘
  defp riding_line(obj, pro) do
    case Map.get(Map.get(obj, :meta) || %{}, :riding) do
      %{name: name} when is_binary(name) -> pro <> "正骑在" <> name <> "上，低头看着你。\n"
      _ -> ""
    end
  end

  # LPC L686-702：年龄
  defp age_line(obj, _meta, pro) do
    if Look2.can_speak?(obj) do
      age = Kantele.Character.Age.age(obj)

      cond do
        age >= 25 and Look2.youth?(obj) ->
          pro <> "看不出年纪的大小，好像只有二十多岁。\n"

        age >= 200 ->
          pro <> "看起来年纪很大了，难以估计。\n"

        age < 10 ->
          pro <> "看起来年纪尚幼。\n"

        true ->
          pro <> "看起来有" <> ChineseNumber.chinese(div(age, 10) * 10) <> "多岁。\n"
      end
    else
      ""
    end
  end

  # LPC L709-769：纹身文字
  #
  # EX 的 `stats.tattoo` 只存属性加成，没有文字；这里按 LPC 的斜杠键形状从
  # `meta.env` 读，数据到位即生效（见 @moduledoc「已知差异」第 1 条）。
  defp tattoo_lines(obj, meta, pro) do
    if Look2.can_speak?(obj) do
      tattoo = meta.env || %{}
      face = tattoo["tattoo/face_long"]
      chest = tattoo["tattoo/chest_long"]
      back = tattoo["tattoo/back_long"]
      left = tattoo["tattoo/leftarm_long"]
      right = tattoo["tattoo/rightarm_long"]

      clothed? = Map.get(equipped_map(obj), :cloth) != nil

      str = ""

      str =
        if is_binary(face) and face != "" do
          str <> pro <> "的脸上刺有" <> face <> "。\n"
        else
          str
        end

      str =
        cond do
          chest && back && chest == back && not clothed? ->
            str <> "裸露出的胸口和背部都刺有" <> chest <> "。\n"

          chest && not clothed? ->
            str <> "裸露出的胸口上刺有" <> chest <> "。\n"

          back && not clothed? ->
            if chest do
              str <> "而" <> pro <> "的背部还刺有" <> back <> "。\n"
            else
              str <> "裸露出的背部刺有" <> back <> "。\n"
            end

          true ->
            str
        end

      str =
        cond do
          left && right && left == right ->
            str <> "结实的双臂上都刺有" <> left <> "。\n"

          left && right ->
            str <> "结实的左臂上刺有" <> left <> "，而右臂则刺有" <> right <> "。\n"

          right ->
            str <> "结实的右臂上刺有" <> right <> "。\n"

          left ->
            str <> "结实的左臂上刺有" <> left <> "。\n"

          true ->
            str
        end

      str
    else
      ""
    end
  end

  # LPC `gettof`：武功档次
  defp tough_of(obj) do
    weapon = Kantele.Character.Combat.weapon(Map.get(Map.get(obj, :meta) || %{}, :combat) || %{})
    skill_type = if weapon, do: Map.get(weapon, :skill_type) || "sword", else: "unarmed"

    fighter = Fighter.from_character(obj)
    power = Engine.skill_power(fighter, skill_type, :attack)
    Look2.tough_level(div(power, 25))
  rescue
    _ -> Look2.tough_level(0)
  end

  # LPC `getdam`：出手轻重（读 query_temp("apply/damage")）
  defp heavy_of(meta) do
    combat = Map.get(meta, :combat) || %{}
    temp = Map.get(combat, :temp) || %{}
    Look2.heavy_level(Map.get(temp, :damage) || Map.get(temp, "damage") || 0)
  end

  # ---- 关系行（夫妻 / 结义 / 同盟）----

  defp relation_lines(_conn, me, obj, meta, pro) do
    spouse_id = spouse_id(Map.get(me, :meta) || %{})

    cond do
      spouse_id && spouse_id == Map.get(obj, :id) ->
        if Look2.gender_of(me) == "女性" do
          pro <> "就是你的夫君。\n"
        else
          pro <> "就是你的妻子。\n"
        end

      brother?(me, obj) ->
        if Look2.gender_of(obj) == "女性" do
          if mud_age(obj) > mud_age(me), do: pro <> "是你的义姐。\n", else: pro <> "是你的结义妹子。\n"
        else
          if mud_age(obj) > mud_age(me), do: pro <> "是你的结义兄长。\n", else: pro <> "是你的义弟。\n"
        end

      league_same?(me, obj) ->
        name = league_name(meta)
        pro <> "和你均是" <> name <> "的同盟义士。\n"

      true ->
        ""
    end
  end

  defp spouse_id(meta) do
    case Map.get(meta, :spouse) do
      %{} = spouse -> Map.get(spouse, :id) || Map.get(spouse, "id")
      _ -> nil
    end
  end

  defp brother?(me, obj) do
    meta = Map.get(me, :meta) || %{}
    brothers = Map.get(meta, :brothers) || []
    target_id = Map.get(obj, :id)

    Enum.any?(brothers, fn b ->
      Map.get(b, :id) || Map.get(b, "id") == target_id
    end)
  end

  defp league_same?(me, obj) do
    me_name = league_name(Map.get(me, :meta) || %{})
    obj_name = league_name(Map.get(obj, :meta) || %{})

    is_binary(me_name) and me_name != "" and me_name == obj_name
  end

  defp league_name(meta) do
    case Map.get(meta, :league) do
      %{} = league -> Map.get(league, :league_name) || Map.get(league, "league_name")
      _ -> nil
    end
  end

  defp mud_age(character), do: Kantele.Character.Age.mud_age(character)

  # ---- 师门关系行 ----

  defp family_lines(me, obj, meta, pro) do
    my_fam = Map.get(Map.get(me, :meta) || %{}, :family)
    fam = Map.get(meta, :family)

    if same?(obj, me) or not is_map(fam) or not is_map(my_fam) do
      ""
    else
      if family_name(fam) == family_name(my_fam) and family_name(fam) != nil do
        gen = Map.get(fam, :generation)
        my_gen = Map.get(my_fam, :generation)

        cond do
          is_integer(gen) and is_integer(my_gen) and gen == my_gen ->
            prefix =
              if Map.get(my_fam, :master_id) == Map.get(fam, :master_id),
                do: "",
                else: "同门"

            if Look2.gender_of(obj) in ["男性", "无性"] do
              pro <> "是你的" <> prefix <> senior_junior(my_fam, fam, "师兄", "师弟") <> "。\n"
            else
              pro <> "是你的" <> prefix <> senior_junior(my_fam, fam, "师姐", "师妹") <> "。\n"
            end

          is_integer(gen) and is_integer(my_gen) and gen < my_gen ->
            cond do
              Map.get(my_fam, :master_id) == Map.get(obj, :id) ->
                pro <> "是你的师父。\n"

              my_gen - gen > 1 ->
                pro <> "是你的同门长辈。\n"

              enter_time(fam) < enter_time(my_fam) ->
                pro <> "是你的师伯。\n"

              true ->
                pro <> "是你的师叔。\n"
            end

          is_integer(gen) and is_integer(my_gen) and gen > my_gen ->
            cond do
              gen - my_gen > 1 ->
                pro <> "是你的同门晚辈。\n"

              Map.get(fam, :master_id) == Map.get(me, :id) ->
                pro <> "是你的弟子。\n"

              true ->
                pro <> "是你的师侄。\n"
            end

          true ->
            ""
        end
      else
        ""
      end
    end
  end

  defp family_name(family), do: Map.get(family, :name) || Map.get(family, "name")

  # LPC：`my_fam["enter_time"] > fam["enter_time"]` → 我入门更晚 → 对方是师兄。
  defp senior_junior(my_fam, fam, senior, junior) do
    if enter_time(my_fam) > enter_time(fam), do: senior, else: junior
  end

  defp enter_time(family), do: Map.get(family, :enter_time) || Map.get(family, "enter_time") || 0

  # ---- 状态 / 中毒行 ----

  defp status_lines(_obj, meta, pro) do
    temp = Map.get(meta, :temp) || %{}

    case Map.get(temp, "eff_status_msg") || Map.get(temp, :eff_status_msg) do
      msg when is_binary(msg) and msg != "" ->
        msg <> "\n"

      _ ->
        vitals = Map.get(meta, :vitals) || %{}
        max_qi = Map.get(vitals, :max_qi) || 0
        eff_qi = Map.get(vitals, :eff_qi) || 0

        if max_qi > 0 do
          pro <> Messages.eff_status_msg(div(eff_qi * 100, max_qi)) <> "\n"
        else
          ""
        end
    end
  end

  # LPC L865-871：淬毒
  defp poison_line(me, obj, meta, pro) do
    temp = Map.get(meta, :temp) || %{}
    poison = Map.get(temp, "daub/hand") || Map.get(temp, :daub) || Map.get(temp, "daub/hand")

    case poison do
      %{} = p ->
        if int(p["remain"]) > 0 and (same?(me, obj) or poison_skill(me) > 80) do
          name = if same?(me, obj), do: p["name"] || "毒", else: "毒"

          pro <>
            @hig <>
            "身上现在" <> if(same?(me, obj), do: "", else: "似乎") <> "淬了" <> name <> @nor <> "。\n"
        else
          ""
        end

      _ ->
        ""
    end
  end

  defp poison_skill(character) do
    meta = Map.get(character, :meta) || %{}
    stats = Map.get(meta, :stats) || %{}
    Kantele.Character.Stats.skill(stats, "poison")
  rescue
    _ -> 0
  end

  # ---- look_equiped（LPC look_equiped/3）----

  # LPC look_equiped/3
  #
  # LPC 按 `all_inventory(obj)` 的**创建顺序**遍历：`wielded` 的物品前插（最后
  # 遍历到的排最前），`worn` 的物品后插。EX 的装备是**槽位表**（无创建顺序），
  # 这里按「主手 → 副手 → 防具槽顺序」输出；单件武器时与 LPC 完全一致。
  defp look_equiped(obj, _meta, pro, variant) do
    equipped = equipped_map(obj)

    wielded =
      @weapon_slots
      |> Enum.map(&Map.get(equipped, &1))
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&equip_line(&1, variant))
      |> Enum.join()

    worn =
      @armor_slots
      |> Enum.map(&Map.get(equipped, &1))
      |> Enum.reject(&is_nil/1)
      |> Enum.map(&equip_line(&1, variant))
      |> Enum.join()

    subs = wielded <> worn

    str =
      if subs != "" do
        pro <> "装备着：\n" <> subs
      else
        ""
      end

    str =
      case Map.get(equipped, :handing) do
        nil ->
          str

        snapshot ->
          mad = Map.get(equipped, :cloth) == nil and armor_type_of(snapshot) == "cloth"

          hand_text =
            pro <>
              "手中" <>
              if(mad, do: "却", else: "") <>
              "握着一" <>
              unit_of_snapshot(snapshot) <>
              name_of(snapshot) <> if mad, do: "，疯了，一定是疯了！\n", else: "。\n"

          hand_text <> str
      end

    str =
      if Look2.player?(obj) and Map.get(equipped, :cloth) == nil do
        pro <> "身上没有穿衣服啊！\n" <> str
      else
        str
      end

    str
  end

  # LPC：`HIC "  □" NOR + inv[i]->short() + "\n"`；look 版「□」后**有**空格
  # （look.c L551/556 `"  □ "`），look2 版无空格（look2.c L505/510）。
  defp equip_line(snapshot, variant) do
    marker = if variant == :look, do: "  □ ", else: "  □"
    @hic <> marker <> @nor <> name_of(snapshot) <> "\n"
  end

  defp name_of(snapshot), do: to_string(Map.get(snapshot, :name) || "")

  defp unit_of_snapshot(snapshot), do: Map.get(snapshot, :unit) || "件"

  defp armor_type_of(snapshot), do: Map.get(snapshot, :armor_type)

  # ---- 狂暴对视（LPC look2.c L876-882）----

  defp maybe_berserk(conn, me, obj, meta) do
    me_shen = shen_of(Map.get(me, :meta) || %{})
    obj_shen = shen_of(meta)
    obj_id = Map.get(obj, :id)
    my_spouse = spouse_id(Map.get(me, :meta) || %{})

    max_neili = max_neili_of(meta)

    if not same?(obj, me) and living?(obj) and not brother?(me, obj) and
         not die_guard?(conn) and my_spouse != obj_id and
         ((me_shen < 0 and obj_shen > 0) or (me_shen > 0 and obj_shen < 0)) and
         abs(me_shen - obj_shen) > max_neili * 20 do
      conn = text(conn, to_string(Map.get(obj, :name) || "") <> "突然转过头来瞪你一眼。\n")

      if Kantele.Character.Age.age(obj) > 15 and Kantele.Character.Age.age(me) > 15 and
           not Access.wizardp(obj) and not Access.wizardp(me) do
        # EX 的 auto_fight/3 仍是桩（见 @moduledoc「已知差异」第 4 条）。
        _ = Engine.auto_fight(obj, me, "berserk")
      end

      conn
    else
      conn
    end
  end

  defp shen_of(meta) do
    stats = Map.get(meta, :stats) || %{}
    Map.get(stats, :shen) || 0
  end

  defp max_neili_of(meta) do
    vitals = Map.get(meta, :vitals) || %{}
    Map.get(vitals, :max_neili) || 0
  end

  defp die_guard?(conn) do
    session = Map.get(conn, :session) || %{}
    conditions = Map.get(session, "conditions") || %{}
    Map.has_key?(conditions, "die_guard")
  rescue
    _ -> false
  end

  defp living?(obj) do
    not String.contains?(to_string(Map.get(obj, :status) || ""), "尸体")
  end

  # ---- look_room（LPC look_room/3）----

  defp look_room(conn, character) do
    snapshot = room_snapshot(conn, character)
    data = Map.get(snapshot, :data) || %{}
    name = Map.get(snapshot, :name) || Map.get(data, :name) || ""
    characters = Map.get(Map.get(snapshot, :private, %{}), :characters, [])
    description = room_description(data, characters)

    str = @hic <> to_string(name) <> @nor <> " - " <> "\n    " <> description <> @nor
    str = str <> exits_line(data)
    str = str <> objects_line(conn, character, snapshot)

    text(conn, str)
  end

  defp room_description(data, characters \\ []) do
    base =
      case Kantele.World.Room.long_description(data) do
        text when is_binary(text) and text != "" -> text
        _ -> to_string(Map.get(data, :description) || "")
      end

    # 逍遥·青草坪保留 look2 原有按名称判定；其余房间与 LookView 共用 dynamic_long/3
    cond do
      Map.get(data, :name) == "青草坪" or
          String.contains?(to_string(Map.get(data, :id) || ""), "qingcaop") ->
        qingcaop_long(base, characters)

      true ->
        Kantele.World.Room.dynamic_long(base, data, characters)
    end
  rescue
    _ -> to_string(Map.get(data, :description) || "")
  end

  # LPC d/xiaoyao/qingcaop.c long() 精确文案（look2 文字版）
  defp qingcaop_long(base, characters) do
    # create() set("zhenlong", 1)，全库无清除
    zhenlong? = true

    msg =
      if zhenlong? do
        "    空地中间摆了一副棋盘，上面放了不少的子。一旁围着不少的人在观看，有的冥神思索，有的看似漫不经心。"
      else
        "    "
      end

    msg =
      if character_present?(characters, "duan yanqing", "段延庆") do
        msg <>
          "旁边一怪客一袭青衫、容貌丑陋，冷酷异常，冷冷的看着" <>
          if(zhenlong?, do: "棋盘。", else: "众人。")
      else
        msg
      end

    msg =
      if character_present?(characters, "duan yu", "段誉") do
        msg <>
          if character_present?(characters, "wang yuyan", "王语嫣") do
            "有一人最是奇特，长得风度翩翩，颇具富贵气相，却总是瞅着身旁一女子，色迷迷的样子真是让人心中窃笑。"
          else
            "有一人却是失魂落魄，六神无主，仿佛不见了什么重要东西似的。"
          end
      else
        msg
      end

    base <> msg
  end

  defp character_present?(characters, alias_name, cn_name) when is_list(characters) do
    keys =
      [alias_name, cn_name, String.replace(alias_name, " ", "")]
      |> Enum.map(&String.downcase/1)

    Enum.any?(characters, fn c ->
      meta = Map.get(c, :meta) || %{}
      aliases = Map.get(meta, :aliases) || Map.get(c, :aliases) || []

      haystacks =
        [Map.get(c, :name), Map.get(c, :id) | List.wrap(aliases)]
        |> Enum.reject(&is_nil/1)
        |> Enum.map(&(to_string(&1) |> String.downcase()))

      Enum.any?(keys, fn key ->
        Enum.any?(haystacks, fn text -> text == key or String.contains?(text, key) end)
      end)
    end)
  end

  defp character_present?(_characters, _alias_name, _cn_name), do: false

  # LPC look2.c L205-220
  defp exits_line(data) do
    dirs =
      (Map.get(data, :exits) || [])
      |> Enum.map(fn exit -> Map.get(exit, :exit_name) end)
      |> Enum.reject(&is_nil/1)

    cond do
      dirs == [] ->
        "    这里没有任何明显的出路。\n"

      length(dirs) == 1 ->
        "    这里唯一的出口是 " <> @bold <> Enum.at(dirs, 0) <> @nor <> "。\n"

      true ->
        "    这里明显的出口是 " <>
          @bold <>
          (dirs |> Enum.slice(0..-2) |> Enum.join("、")) <>
          @nor <> " 和 " <> @bold <> List.last(dirs) <> @nor <> "。\n"
    end
  end

  # LPC `look_all_inventory_of_room`：玩家 → NPC → 其它物品
  defp objects_line(_conn, character, snapshot) do
    characters = room_characters(snapshot) |> Enum.reject(fn c -> same?(c, character) end)
    items = room_items(snapshot)

    players = Enum.filter(characters, &Look2.player?/1)
    npcs = Enum.filter(characters, &(not Look2.player?(&1)))

    desc_of_objects(players) <> desc_of_objects(npcs) <> desc_of_items(items, character)
  end

  # LPC `desc_of_objects`
  defp desc_of_objects(objects) do
    objects
    |> Enum.group_by(fn c -> display_name(c) end)
    |> Enum.sort_by(fn {name, _} -> name end)
    |> Enum.map(fn {name, group} ->
      "  " <> count_prefix(length(group), unit_of_objects(group)) <> name <> "\n"
    end)
    |> Enum.join()
  end

  defp display_name(character) do
    meta = Map.get(character, :meta) || %{}

    case league_name(meta) do
      name when is_binary(name) and name != "" ->
        @hig <> "「" <> name <> "」" <> @nor <> to_string(Map.get(character, :name) || "")

      _ ->
        to_string(Map.get(character, :name) || "")
    end
  end

  defp unit_of_objects(group) do
    group
    |> Enum.find_value(fn c ->
      meta = Map.get(c, :meta) || %{}

      case Map.get(meta, :unit) do
        unit when is_binary(unit) and unit != "" -> unit
        _ -> nil
      end
    end)
    |> Kernel.||("")
  end

  # LPC `desc_of_objects` 的物品版本：按 short 名分组，计数带单位
  defp desc_of_items(instances, viewer) do
    instances
    |> Enum.map(fn instance ->
      view = item_view(instance)

      display =
        if view.board do
          Kantele.World.BoardDisplay.short_text(view.item_def, viewer)
        else
          view.name
        end

      {display, view}
    end)
    |> Enum.group_by(fn {display, _view} -> display end, fn {_display, view} -> view end)
    |> Enum.sort_by(fn {name, _group} -> name end)
    |> Enum.map(fn {name, group} ->
      "  " <> count_prefix(length(group), unit_of(group)) <> name <> "\n"
    end)
    |> Enum.join()
  end

  defp count_prefix(1, _unit), do: ""
  defp count_prefix(count, unit), do: ChineseNumber.chinese(count) <> unit

  # ---- look_room_item（LPC look_room_item/2）----

  defp look_room_item(conn, character, arg) do
    snapshot = room_snapshot(conn, character)
    data = Map.get(snapshot, :data) || %{}

    # 空快照（房间不存在）时 data 无 :item_desc 键 → 直调 item_desc_entry 会崩，
    # 缺键按「无条目」走兜底（与 exits 的 Map.get 习惯一致）。
    item_desc_data = Map.put_new(data, :item_desc, [])

    case Kantele.World.Room.item_desc_entry(item_desc_data, arg) do
      {:static, text} ->
        text(conn, text <> "\n")

      {:dynamic, _config} ->
        # 动态器由房间进程执行（与 `look <关键词>` 走同一条 `room/item_desc` 事件）。
        conn
        |> event("room/item_desc", %{keyword: arg})
        |> assign(:prompt, false)

      nil ->
        case exit_room_id(data, arg) do
          nil ->
            fail(conn, "你要看什么？\n")

          room_id ->
            look_room_by_id(conn, room_id)
        end
    end
  end

  defp exit_room_id(data, arg) do
    (Map.get(data, :exits) || [])
    |> Enum.find(fn exit -> Map.get(exit, :exit_name) == arg end)
    |> case do
      nil -> nil
      exit -> Map.get(exit, :end_room_id)
    end
  end

  defp look_room_by_id(conn, room_id) do
    snapshot = Room.snapshot(room_id)
    data = Map.get(snapshot, :data) || %{}
    name = Map.get(snapshot, :name) || Map.get(data, :name) || ""
    description = room_description(data)

    str = @hic <> to_string(name) <> @nor <> " - " <> "\n    " <> description <> @nor
    str = str <> exits_line(data)

    text(conn, str)
  end

  # ---- vision 广播 ----

  # LPC `message("vision", …, env)`：被看的人单独收到一条
  defp broadcast_watching(conn, me, obj) do
    my_name = to_string(Map.get(me, :name) || "")
    obj_name = to_string(Map.get(obj, :name) || "")

    send_to_character(obj, my_name <> "正盯著你看，不知道在打什么主意。\n")

    Room.tell_room(
      %Room{id: Map.get(me, :room_id)},
      my_name <> "盯着" <> obj_name <> "看了一会儿，不知道在打什么主意。\n",
      [Map.get(me, :pid), Map.get(obj, :pid)]
    )

    conn
  end

  # LPC `look2 <obj> of <人物>`：被看的人 + 房间里的人各一条
  defp broadcast_stare(conn, me, person, item_name) do
    my_name = to_string(Map.get(me, :name) || "")
    person_name = to_string(Map.get(person, :name) || "")

    send_to_character(person, my_name <> "盯着你的" <> item_name <> "看了一会儿，不知道在打什么主意。\n")

    Room.tell_room(
      %Room{id: Map.get(me, :room_id)},
      my_name <> "盯着" <> person_name <> "的" <> item_name <> "看了一会儿，不知道在打什么主意。\n",
      [Map.get(me, :pid), Map.get(person, :pid)]
    )

    conn
  end

  defp send_to_character(character, message) do
    case Map.get(character, :pid) do
      pid when is_pid(pid) -> send(pid, {:room_message, message})
      _ -> :ok
    end
  rescue
    _ -> :ok
  end

  # ---- 房间快照（测试可用 conn.private.look2_room 注入）----

  defp room_snapshot(conn, character) do
    case Map.get(conn.private || %{}, :look2_room) do
      %{} = snapshot -> snapshot
      _ -> Room.snapshot(Map.get(character, :room_id)) || empty_snapshot()
    end
  rescue
    _ -> empty_snapshot()
  end

  defp empty_snapshot do
    %{name: "", data: %{}, private: %{characters: [], item_instances: []}, attrs: %{}}
  end

  defp room_items(snapshot) do
    case Map.get(conn_private(snapshot), :item_instances) do
      list when is_list(list) -> list
      _ -> Map.get(snapshot, :items) || []
    end
  end

  defp room_characters(snapshot) do
    case Map.get(conn_private(snapshot), :characters) do
      list when is_list(list) -> list
      _ -> []
    end
  end

  defp conn_private(snapshot), do: Map.get(snapshot, :private) || %{}

  # ---- 物品视图 ----

  defp item_view(instance) do
    item = Item.instance_item(instance)
    meta = Map.get(item, :meta) || %{}
    instance_meta = Map.get(instance, :meta) || %{}

    %{
      name: to_string(Map.get(item, :name) || ""),
      description: dynamic_item_description(item, instance_meta, Map.get(instance, :item_id)),
      board: Kantele.World.Boards.board_of_item(item),
      item_def: item,
      prop: pick_prop(meta),
      skill_type: Map.get(meta, :skill_type) || Map.get(meta, "skill_type"),
      armor_type: Map.get(meta, :armor_type) || Map.get(meta, "armor_type"),
      consistence: consistence_of(instance, instance_meta),
      contents: contents_of(instance),
      corpse?: Corpse.corpse?(instance),
      unit: Map.get(meta, :unit) || Map.get(meta, "unit"),
      amount: Map.get(instance, :amount),
      daub: Map.get(instance_meta, "daub") || Map.get(instance_meta, :daub),
      equipped: Map.get(instance_meta, "equipped") == true
    }
  rescue
    _ -> empty_item_view(instance)
  end

  # LPC `d/gaibang/npc/obj/po-bu.c long()`：
  #   `if (query("owner") && query("from"))` 时按「从 X 处得来的破布…今日接受 Y 挑战…」
  #   覆盖静态 long，并过 `sort_string(msg, 54)` 折行；否则取 UCL 静态 description。
  #   owner/from 由 fight.h:lost() 写进物品实例 meta（与 gaibang_jian_accept.ex 同形状）。
  defp dynamic_item_description(item, instance_meta, item_id) do
    description = Map.get(item, :description)
    owner = Map.get(instance_meta, :owner) || Map.get(instance_meta, "owner")
    from = Map.get(instance_meta, :from) || Map.get(instance_meta, "from")

    cond do
      # #62 侠客岛死猪（d/xiakedao/obj/pigdie.c::long）：静态 long + F_CUTABLE 的 extra_desc()
      pigdie_item?(item_id, item) ->
        meta = Map.get(item, :meta) || %{}
        parts = Map.get(meta, :parts) || Map.get(meta, "parts") || %{}

        been_cut =
          Map.get(meta, :been_cut) || Map.get(meta, "been_cut") ||
            Map.get(instance_meta, :been_cut) || Map.get(instance_meta, "been_cut") || []

        extra =
          Kantele.Item.Cutable.extra_desc(
            parts,
            Enum.map(List.wrap(been_cut), &to_string/1)
          )

        to_string(description || "") <> extra

      owner && from && po_bu_item?(item_id, item) ->
        msg =
          "这是一块从" <>
            to_string(from) <>
            "处得来的破布，散发着一阵油臭。凭此可直接向简长老要求升袋。" <>
            "只见破布上写着「今日接受" <>
            to_string(owner) <>
            "挑战技胜一筹，同意升袋」几个歪歪斜斜的字。"

        sort_string(msg, 54)

      true ->
        description
    end
  end

  defp pigdie_item?(item_id, item) do
    ids = ["xiakedao:pigdie", "xiakedao:items.pigdie"]
    to_string(item_id || "") in ids or to_string(Map.get(item, :id) || "") in ids
  end

  defp po_bu_item?(item_id, item) do
    ids = ["gaibang:po_bu", "gaibang:items.po_bu"]
    to_string(item_id || "") in ids or to_string(Map.get(item, :id) || "") in ids
  end

  # LPC simul_efun sort_string/2（宽度 54，中文按 2 列计）
  defp sort_string(text, width) do
    {lines, _len, current} =
      String.graphemes(text)
      |> Enum.reduce({[], 0, []}, fn grapheme, {lines, len, acc} ->
        {lines, len, acc} =
          if len >= width and grapheme != "\n" and grapheme not in @no_break_graphemes do
            {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
          else
            {lines, len, acc}
          end

        if grapheme == "\n" do
          {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
        else
          {lines, len + display_width(grapheme), [grapheme | acc]}
        end
      end)

    tail = Enum.reverse(current) |> Enum.join()
    lines = if tail == "", do: lines, else: [tail | lines]

    Enum.join(Enum.reverse(lines), "\n") <> "\n"
  end

  defp display_width(grapheme) do
    case String.to_charlist(grapheme) do
      [cp] when cp > 127 -> 2
      _ -> 1
    end
  end

  defp empty_item_view(instance) do
    %{
      name: to_string(Map.get(instance, :item_id) || ""),
      description: nil,
      board: nil,
      item_def: nil,
      prop: nil,
      skill_type: nil,
      armor_type: nil,
      consistence: nil,
      contents: [],
      corpse?: false,
      unit: nil,
      amount: nil,
      daub: nil,
      equipped: false
    }
  end

  # LPC look2.c L344-350：有 weapon_prop 或 armor_prop 时才取属性表
  defp pick_prop(meta) do
    skill_type = Map.get(meta, :skill_type) || Map.get(meta, "skill_type")
    armor_type = Map.get(meta, :armor_type) || Map.get(meta, "armor_type")

    cond do
      skill_type -> Map.get(meta, :weapon_prop) || Map.get(meta, "weapon_prop")
      armor_type -> Map.get(meta, :armor_prop) || Map.get(meta, "armor_prop")
      true -> nil
    end
  end

  defp consistence_of(instance, instance_meta) do
    Map.get(instance_meta, "consistence") || Map.get(instance_meta, :consistence) ||
      Map.get(instance, :consistence)
  end

  defp contents_of(instance) do
    Corpse.contents(instance)
    |> Enum.map(&item_view/1)
    |> Enum.reject(&(&1.name == ""))
  rescue
    _ -> []
  end

  # 装备槽快照 → 物品视图
  defp snapshot_view(slot, snapshot) do
    %{
      name: to_string(Map.get(snapshot, :name) || ""),
      description: nil,
      prop: Map.get(snapshot, :prop),
      skill_type: Map.get(snapshot, :skill_type),
      armor_type: Map.get(snapshot, :armor_type),
      consistence: Map.get(snapshot, :consistence),
      contents: [],
      corpse?: false,
      unit: Map.get(snapshot, :unit),
      amount: nil,
      daub: nil,
      equipped: slot != :handing
    }
  end

  # ---- 杂项 ----

  # LPC `query("born")`：投胎后写入出身字符串（如「扬州人氏」）。
  # EX 的 `setup_controller` 用 `put_character_env(:born, spec.born)` 写 **atom 键**，
  # 旧存档可能是字符串键，两处都读。
  defp born?(meta) do
    env = Map.get(meta, :env) || %{}

    case Map.get(env, :born) || Map.get(env, "born") do
      nil -> false
      false -> false
      "" -> false
      _ -> true
    end
  end

  defp same?(a, b) do
    Map.get(a, :id) == Map.get(b, :id) and not is_nil(Map.get(a, :id))
  end

  defp int(nil), do: 0
  defp int(value) when is_integer(value), do: value
  defp int(value) when is_float(value), do: trunc(value)
  defp int(_), do: 0

  # ---- 输出 ----

  defp text(conn, content) do
    conn
    |> render(CommandView, "text", %{text: content})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, content), do: text(conn, content)
end
