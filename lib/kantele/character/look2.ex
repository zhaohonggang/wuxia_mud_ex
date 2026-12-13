defmodule Kantele.Character.Look2 do
  @moduledoc """
  `look2` 详细查看的**纯函数层**（LPC `cmds/std/look2.c`）。
  
  拆成纯函数是为了能脱离房间进程 / 角色进程单测，也让命令层只负责「取数 + 拼串」。
  
  对应的 LPC 函数：
  
  | EX | LPC | 说明 |
  |---|---|---|
  | `tough_level/1` | `tough_level()` | 武功档次（50 档） |
  | `heavy_level/1` | `getdam()` | 出手轻重（6 档） |
  | `description/1` | `description()` | 相貌描述（男 6 档 / 女 8 档粗评） |
  
  ## 关于 `look2` 与 `look` 的档位差异（易踩，勿「修正」）
  
  LPC 里 `look.c` 与 `look2.c` 各有一套 `description()`：
  
  - `look.c`：**40 档**精细分档，且**带 ANSI 色码**（HIW/HIG/HIY/MAG/CYN/YEL/RED）；
  - `look2.c`：**6 档（男）/ 8 档（女）**粗分档，**不带色码**。
  
  所以 `look2` **不是** `look` 的「更详细版」，而是另一套更粗的分档。这里按
  `look2.c` 原样实现（粗档、无色码）。
  
  两者的 `tough_level_desc`（50 档）与 `heavy_level_desc`（6 档）则**完全相同**。
  """

  # ---- ANSI 色码（LPC mudcore/include/ansi.h）----
  @nor "\e[0m"
  @blu "\e[34m"
  @hib "\e[1;34m"
  @cyn "\e[36m"
  @hic "\e[1;36m"
  @hig "\e[1;32m"
  @yel "\e[33m"
  @hiy "\e[1;33m"
  @red "\e[31m"
  @wht "\e[37m"
  @hiw "\e[1;37m"
  @mag "\e[35m"
  @him "\e[1;35m"
  @hir "\e[1;31m"

  # LPC `tough_level_desc`（50 项，look2.c L30-81）。
  # 颜色分组：[色码, 描述…]；逐组展开后顺序与 LPC 完全一致。
  @tough_groups [
    {@blu, ["不堪一击", "毫不足虑", "不足挂齿", "初学乍练", "略知一二"]},
    {@hib, ["粗通皮毛", "初窥门径", "勉勉强强", "平平淡淡", "初出茅庐"]},
    {@cyn, ["平淡无奇", "半生不熟", "普普通通", "马马虎虎", "略有小成"]},
    {@hic, ["已有小成", "鹤立鸡群", "驾轻就熟", "青出于蓝", "融会贯通"]},
    {@hig, ["心领神会", "炉火纯青", "了然于胸", "略有大成", "已有大成"]},
    {@yel, ["豁然贯通", "出类拔萃", "无可匹敌", "技冠群雄", "神乎其技"]},
    {@hiy, ["出神入化", "非同凡响", "傲视群雄", "登峰造极", "无与伦比"]},
    {@red, ["所向披靡", "一代宗师", "精深奥妙", "神功盖世", "举世无双"]},
    {@wht, ["惊世骇俗", "撼天动地", "震古铄今", "超凡入圣", "威镇寰宇"]},
    {@hiw, ["空前绝后", "天人合一"]},
    {@mag, ["深藏不露"]},
    {@him, ["深不可测"]},
    {@hir, ["返璞归真"]}
  ]

  @tough_level_desc for {color, words} <- @tough_groups,
                        word <- words,
                        do: color <> word <> @nor

  # LPC `heavy_level_desc`（6 项，look2.c L82-89）
  @heavy_level_desc ["极轻", "很轻", "不重", "不轻", "很重", "极重"]

  @doc "LPC `tough_level_desc`（50 项，带色码）"
  def tough_level_desc, do: @tough_level_desc

  @doc "LPC `heavy_level_desc`（6 项）"
  def heavy_level_desc, do: @heavy_level_desc

  @doc """
  武功档次（LPC `tough_level(int power)`）。
  
  ```
  rawlvl = (int)pow(1.0 * power, 0.3);
  lvl    = to_int(rawlvl / 1);      // grade 恒为 1
  if (lvl >= 50) lvl = 49;
  ```
  
  `power < 0` 先归零（`power = 0`），负 pow 在 C 里是 NaN，LPC 靠这道归零挡住。
  """
  @spec tough_level(number()) :: String.t()
  def tough_level(power) do
    power = if power < 0, do: 0, else: power

    lvl =
      case :math.pow(power * 1.0, 0.3) do
        value when is_float(value) -> trunc(value)
        value when is_integer(value) -> value
        _ -> 0
      end

    lvl = if lvl >= length(@tough_level_desc), do: length(@tough_level_desc) - 1, else: lvl
    Enum.at(@tough_level_desc, max(lvl, 0))
  end

  @doc """
  出手轻重（LPC `getdam(object me, object obj)`）。
  
  ```
  level = obj->query_temp("apply/damage") / 50;   // 整数除法
  if (level >= 6) level = 5;
  ```
  
  `apply/damage` 是**临时**加成（LPC `query_temp`），EX 侧对应
  `combat.temp[:damage]`。
  """
  @spec heavy_level(integer()) :: String.t()
  def heavy_level(damage) when is_integer(damage) do
    level = div(damage, 50)
    level = if level >= length(@heavy_level_desc), do: length(@heavy_level_desc) - 1, else: level
    Enum.at(@heavy_level_desc, max(level, 0))
  end

  def heavy_level(damage) when is_float(damage), do: heavy_level(trunc(damage))
  def heavy_level(_), do: Enum.at(@heavy_level_desc, 0)

  @doc """
  相貌描述（LPC `description(object obj)`）。
  
  - 玩家：按有效容貌 `per` 分档（男 6 档 / 女 8 档），**不带色码**（look2.c 版）。
  - 非玩家且不能说话（`!query("can_speak")`）且是活物：畜生两句。
  - 其余：空串。
  
  LPC 判定顺序：`playerp(obj)` 优先；玩家分支里 `special_skill/youth` 会把
  `age` 强制成 14（本函数不输出年龄，但会影响 `per` 的年龄衰减 —— 见 `per_of/1`）。
  """
  @spec description(map()) :: String.t()
  def description(character) do
    meta = Map.get(character, :meta) || %{}

    if player?(character) do
      per = per_of(character)
      gender = gender_of(character)

      if gender in ["男性", "无性"] do
        male_description(per)
      else
        female_description(per)
      end
    else
      beast_description(character)
    end
  end

  # LPC look2.c L599-630：男性/无性 6 档
  defp male_description(per) do
    cond do
      per >= 30 -> "长得宛如玉树临风，风流倜傥，顾盼之间，神采飞扬。真正是人中龙凤！\n"
      per >= 28 -> "英俊潇洒，气宇轩昂，风度翩翩，面目俊朗，貌似潘安。\n"
      per >= 24 -> "相貌英俊，仪表堂堂。骨格清奇，丰姿非俗。\n"
      per >= 18 -> "五官端正。\n"
      per >= 15 -> "相貌平平。没什么好看的。\n"
      true -> "长得有点对不住别人。\n"
    end
  end

  # LPC look2.c L615-629：女性 8 档
  defp female_description(per) do
    cond do
      per >= 30 ->
        "有倾国倾城之貌，容色丽郁，娇艳绝伦，堪称人间仙子！\n长发如云，肌肤胜雪，风华绝代，不知倾倒了多少英雄豪杰。\n"

      per >= 28 ->
        "清丽绝俗，风姿动人。有沉鱼落雁之容，避月羞花之貌！\n俏脸生春，妙目含情，顾盼神飞，轻轻一笑，不觉让人怦然心动。\n"

      per >= 26 ->
        "肤如凝脂，眉目如画，风情万种，楚楚动人。当真是我见犹怜！\n"

      per >= 24 ->
        "容色秀丽，面带晕红，眼含秋波。举手投足之间，确有一番风韵。\n"

      per >= 21 ->
        "气质高雅，面目姣好，虽算不上绝世佳人，也颇有几分姿色。\n"

      per >= 18 ->
        "相貌平平，还看得过去。\n"

      per >= 15 ->
        "相貌马马虎虎。\n"

      true ->
        "长得和无盐有点相似耶。\n"
    end
  end

  # LPC look2.c L632-639：不能说话的活物
  defp beast_description(character) do
    if can_speak?(character) do
      ""
    else
      meta = Map.get(character, :meta) || %{}
      temp = Map.get(meta, :temp) || %{}

      case Map.get(temp, "owner") || Map.get(temp, :owner) do
        nil ->
          "是一只未被驯服的畜生，眼光里满是戒心和敌意。\n"

        _owner ->
          owner_name = Map.get(temp, "owner_name") || Map.get(temp, :owner_name) || "主人"
          "是一只被" <> owner_name <> "驯服的畜生，一副很温驯的样子。\n"
      end
    end
  end

  @doc """
  有效容貌（LPC `obj->query_per()`）。
  
  用 `Kantele.Character.Attributes.per/2`（base + 纹身 + 转世 + 临时 apply − 年龄
  惩罚；有 `special_skill/youth` 则不衰减），与 EX 其它展示层（`who3`）一致。
  
  `Attributes.per/2` 的 opts 形状是**刻意**的：`{:tattoo, "per"}` /
  `{:reborn, "per"}` 元组键 + `:apply` 下**字符串**键的 apply 表。这里按该形状
  构造，避免「传了却读不到」的静默失效。
  """
  @spec per_of(map()) :: integer()
  def per_of(character) do
    meta = Map.get(character, :meta) || %{}
    stats = Map.get(meta, :stats) || %{}
    combat = Map.get(meta, :combat) || %{}
    age = Kantele.Character.Age.age(character)

    tattoo = Map.get(stats, :tattoo) || %{}
    reborn = Map.get(stats, :reborn) || %{}
    apply = Map.get(combat, :temp) || %{}

    apply_map = Map.new(apply, fn {key, value} -> {to_string(key), value} end)

    opts =
      %{
        skills: Map.get(stats, :skills) || %{},
        age: age,
        apply: apply_map
      }
      |> Map.put(:youth?, youth?(character))
      |> Map.put({:tattoo, "per"}, Map.get(tattoo, :per, 0) || 0)
      |> Map.put({:reborn, "per"}, Map.get(reborn, :per, 0) || 0)

    Kantele.Character.Attributes.per(Map.get(stats, :per, 0) || 0, opts)
  end

  @doc """
  性别（LPC `obj->query("gender")`）。
  
  EX 的性别写在 `meta.env["gender"]`（`Records.apply_to_character` 落点），
  旧存档可能落在 `meta.gender`，两处都读。
  """
  @spec gender_of(map()) :: String.t() | nil
  def gender_of(character) do
    meta = Map.get(character, :meta) || %{}
    env = Map.get(meta, :env) || %{}

    Map.get(env, "gender") || Map.get(env, :gender) || Map.get(meta, :gender)
  end

  @doc "是否是玩家（LPC `playerp(obj)`）"
  def player?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  def player?(_), do: false

  @doc """
  是否能说话（LPC `obj->query("can_speak")`）。
  
  与 `Kantele.Character.Commands.AnsuanCommand` 的判定同源：属性表里显式
  `can_speak == false` 才算不能说话。
  """
  def can_speak?(character) do
    attrs = Map.get(character, :attributes) || %{}
    meta = Map.get(character, :meta) || %{}

    not (attrs["can_speak"] == false or
           Map.get(meta, "can_speak") == false or
           Map.get(meta, :can_speak) == false)
  end

  @doc """
  是否拥有 `special_skill/youth`（天颜永驻）。
  
  LPC `description()` 里用它把 `age` 强制成 14；EX 侧 `Attributes.per/2` 也据此
  免除年龄衰减，故这里同时提供查询。
  """
  def youth?(character) do
    attrs = Map.get(character, :attributes) || %{}
    Kantele.Character.SpecialSkills.owned?(attrs, "youth")
  end
end
