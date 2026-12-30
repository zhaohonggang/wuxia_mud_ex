defmodule Kantele.Character.Combat.Buff do
  @moduledoc """
  生效中的临时增益（对应 LPC 的 temp buff + start_call_out 定时移除）
  """

  @derive Jason.Encoder
  defstruct [:key, :applies, :duration]
end

defmodule Kantele.Character.Combat do
  @moduledoc """
  角色的战斗运行时状态，存放在 `character.meta.combat`

  - `enemies` 当前敌人引用列表 `%{id, pid, name, room_id}`
  - `busy` 忙乱轮数，防御按 dp/3 计算（对应 LPC start_busy/is_busy）
  - `jiali` 加力，攻击时消耗内力换取伤害
  - `dead` 死亡标记，防止尸体继续行动
  - `buffs` 生效中的临时增益
  - `equipped` 装备中的武器/护甲 instance id
  - `temp` 临时加成表（buff + NPC apply 合并），对应 LPC temp dbase 的 apply/*
  """

  alias Kantele.Character.Combat.Buff
  alias Kantele.Character.Vitals
  alias Kantele.Item.Equip

  defstruct enemies: [],
            busy: 0,
            jiali: 0,
            dead: false,
            buffs: [],
            equipped: %{},
            temp: %{},
            attacked_by: MapSet.new(),
            helping: false,
            # #968 LPC F_ATTACK competitor：NPC 侧竞争对象 id（玩家侧仍用
            # PlayerMeta.attack_competitor）。duel/competition_with 写入。
            competitor: nil,
            # 引擎增强：LPC COMBAT_D->clear_ahinfo()/query_ahinfo() 全局攻击信息缓冲区，
            # 武器 hit_ob 回调可向其中写入额外文案，由 Broadcast.publish 拼接后清空。
            ahinfo: "",
            # 引擎增强：LPC me->want_kill(target) 单向敌意标记，记录角色想杀死的目标 id。
            wants_to_kill: MapSet.new()

  defimpl Jason.Encoder do
    # Encodes Kantele.Character.Combat for websocket transmission.
    # `attacked_by` is a MapSet (Jason cannot encode it) → converted to a sorted list.
    # `enemies` may contain `:pid` (a PID) → converted to string.
    # `buffs` contains Buff structs (already derive Jason.Encoder).
    # `equipped`/`temp` are plain maps with JSON-safe values.
    def encode(combat, opts) do
      encoded = %{
        "enemies" =>
          Enum.map(combat.enemies, fn enemy ->
            Map.put(enemy, "pid", :erlang.pid_to_list(enemy.pid))
          end),
        "busy" => combat.busy,
        "jiali" => combat.jiali,
        "dead" => combat.dead,
        "buffs" => combat.buffs,
        "equipped" => combat.equipped,
        "temp" => combat.temp,
        "attacked_by" => MapSet.to_list(combat.attacked_by) |> Enum.sort(),
        "helping" => combat.helping,
        "competitor" => combat.competitor,
        "ahinfo" => combat.ahinfo,
        "wants_to_kill" => MapSet.to_list(combat.wants_to_kill) |> Enum.sort()
      }

      Jason.Encode.map(encoded, opts)
    end
  end

  # applies 白名单（Item.Meta.sanitize_prop 只放行这些键，Equip.wield_state/
  # wear_state 也只合并这些键进 applies；战斗公式经 Map.get(applies, key, 0)
  # 逐键读取，白名单外的键被丢弃）。
  #
  # B10b：补 4 个 LPC armor_prop/weapon_prop 斜杠子键（全库 96 个源文件持有，
  # 此前因不在白名单被 sanitize_prop 静默丢弃；转换器只认整体式
  # set("armor_prop", ([...]))，从未输出斜杠式，详见 backfill_item_props.py）：
  #   :personality     人格魅力（LPC enchased.c 镶嵌属性表；无本引擎消费端）
  #   :per             容貌（Stats.query_per/Attributes.per 的 temp_applies 口）
  #   :warm            保暖能力（LPC natured.c 寒冷环境影响 con；无本引擎消费端）
  #   :armor_vs_force  内力攻击伤害减免（LPC inherit/skill/force.c L79；公式未读）
  # 这 4 个键当前**无消费端**：公式只 Map.get 已知键（默认 0），故加入白名单
  # 不改变战斗行为，只是让 loader 装得下这些数据（P7）。技能类子键
  # （finger/hand/strike/cuff/claw/unarmed）仍不放行 —— 走 Fighter.skills
  # 通道，引擎 v0 未建模。
  @applies_keys [
    :attack,
    :defense,
    :damage,
    :unarmed_damage,
    :dodge,
    :parry,
    :armor,
    :personality,
    :per,
    :warm,
    :armor_vs_force
  ]

  # 护甲槽位白名单（对照 LPC equip.c 的 armor_type；cloth=衣袍，body 归一化为 cloth）
  @armor_slots ~w(cloth head feet waist hands neck cloak finger)

  def armor_slots(), do: @armor_slots

  def applies_keys(), do: @applies_keys

  def new() do
    %__MODULE__{temp: Map.new(@applies_keys, fn key -> {key, 0} end), equipped: %{}}
  end

  @doc "记录仇恨来源（A9/P11：被打过的人记下来，内存态不落盘）"
  def record_attacked_by(%__MODULE__{} = combat, id) do
    %{combat | attacked_by: MapSet.put(combat.attacked_by, id)}
  end

  # 引擎增强：LPC COMBAT_D->clear_ahinfo()，清空 ahinfo 缓冲区。
  def clear_ahinfo(%__MODULE__{} = combat), do: %{combat | ahinfo: ""}

  # 引擎增强：LPC COMBAT_D->query_ahinfo()，读取 ahinfo 缓冲区内容。
  def query_ahinfo(%__MODULE__{} = combat), do: combat.ahinfo

  # 引擎增强：向 ahinfo 缓冲区追加文案（武器 hit_ob 回调调用）。
  def put_ahinfo(%__MODULE__{} = combat, text) when is_binary(text) do
    %{combat | ahinfo: combat.ahinfo <> text}
  end

  @doc "仇恨 id 列表（aggressive 重开战时优先找这些人）"
  def attacked_by_ids(%__MODULE__{} = combat),
    do: MapSet.to_list(combat.attacked_by)

  @doc "新敌人入列（去重），返回是否为新开战"
  def add_enemy(%__MODULE__{} = combat, enemy) do
    if enemy?(combat, enemy.id) do
      {combat, false}
    else
      {%{combat | enemies: combat.enemies ++ [enemy]}, Enum.empty?(combat.enemies)}
    end
  end

  def enemy?(%__MODULE__{} = combat, id),
    do: Enum.any?(combat.enemies, &(&1.id == id))

  def remove_enemy(%__MODULE__{} = combat, id) do
    %{combat | enemies: Enum.reject(combat.enemies, &(&1.id == id))}
  end

  # 引擎增强：LPC me->want_kill(target)，将目标 id 加入单向敌意标记。
  # target_id 在 EX 中为字符串（如 "npc:1"），故不加类型限制，直接接收任意 term。
  def want_kill(%__MODULE__{} = combat, target_id) do
    %{combat | wants_to_kill: MapSet.put(combat.wants_to_kill, target_id)}
  end

  # 引擎增强：LPC target->kill_ob(me)，在目标 combat 上建立对攻击方的
  # 战斗关系（等价 add_enemy）。attacker_ref 为 %{id, pid, name, room_id}。
  # 返回新的目标 combat；调用方需另在攻击方 combat 上调用 want_kill/2。
  def kill_ob(%__MODULE__{} = combat, attacker_ref) when is_map(attacker_ref) do
    {combat, _is_new} = add_enemy(combat, attacker_ref)
    combat
  end

  # 引擎增强：判断是否在 wants_to_kill 集合中（LPC is_killing(me) 的对应查询）。
  # target_id 在 EX 中为字符串（如 "npc:1"），故不加类型限制，直接接收任意 term。
  def is_killing?(%__MODULE__{} = combat, target_id) do
    MapSet.member?(combat.wants_to_kill, target_id)
  end

  def fighting?(%__MODULE__{} = combat), do: not Enum.empty?(combat.enemies)

  @doc "应用临时加成（正负皆可）"
  def apply_temp(%__MODULE__{} = combat, applies) do
    temp =
      Enum.reduce(applies, combat.temp, fn {key, value}, temp ->
        Map.update(temp, key, value, &(&1 + value))
      end)

    %{combat | temp: temp}
  end

  def add_buff(%__MODULE__{} = combat, %Buff{} = buff) do
    buffs = Enum.reject(combat.buffs, &(&1.key == buff.key))
    %{combat | buffs: buffs ++ [buff]}
  end

  def remove_buff(%__MODULE__{} = combat, key) do
    %{combat | buffs: Enum.reject(combat.buffs, &(&1.key == key))}
  end

  def buff_active?(%__MODULE__{} = combat, key),
    do: Enum.any?(combat.buffs, &(&1.key == key))

  @doc """
  结算后的实际加成表：temp 加成 + 全部已装备槽位的基础值与多键 prop 合并

  每个槽位快照：武器 `%{name, skill_type, damage, prop}`，
  护甲 `%{name, armor, prop}`；prop 仅 @applies_keys 白名单键。
  （b6/B4 多槽位：cloth/head/waist 等同时生效，对应 LPC 多部位护甲叠加）
  """
  def effective_applies(%__MODULE__{} = combat) do
    Enum.reduce(combat.equipped, combat.temp, fn {_slot, snap}, applies ->
      applies
      |> bump(:damage, Map.get(snap, :damage) || 0)
      |> bump(:armor, Map.get(snap, :armor) || 0)
      |> apply_snapshot_prop(Map.get(snap, :prop))
    end)
  end

  defp bump(applies, _key, 0), do: applies
  defp bump(applies, key, value), do: Map.update(applies, key, value, &(&1 + value))

  defp apply_snapshot_prop(applies, nil), do: applies

  defp apply_snapshot_prop(applies, prop) when is_map(prop) do
    Enum.reduce(prop, applies, fn {key, value}, acc ->
      Map.update(acc, key, value, &(&1 + value))
    end)
  end

  @doc """
  角色的技能 `apply/*` 加成表 —— 供 `Kantele.Character.Stats.effective/3` 的
  `applies` 参数使用（LPC `query_temp("apply/" + skill)`）。

  返回 `effective_applies/1`（临时加成 + 全部已装备槽位的 prop 合并）。护甲的
  `armor_prop` 里就有技能键（如护腕的 `sword`/`parry`），所以穿装备会抬高对应
  技能的有效等级。

  角色没有 `combat` 状态（未初始化 / 部分测试夹具）时返回空表，不抛错 ——
  `Stats.effective/3` 对空表等价于 LPC 的 `query_temp` 为空。
  """
  def skill_applies(%{meta: %{combat: %__MODULE__{} = combat}}), do: effective_applies(combat)
  def skill_applies(_), do: %{}

  @doc """
  穿戴到指定槽位（weapon 或 armor_slots 内的槽位；同槽互斥由命令层把关）。
  slot 可传 atom 或白名单内的字符串；字符串经白名单校验后转 atom——
  `normalize_armor_type/1` 返回字符串是历史约定，调用点漏转曾致穿护甲 NPC 必崩。
  """
  def equip(%__MODULE__{} = combat, slot, meta) when is_atom(slot) do
    put_in(combat.equipped[slot], meta)
  end

  def equip(%__MODULE__{} = combat, slot, meta) when is_binary(slot) do
    equip(combat, to_slot!(slot), meta)
  end

  def unequip(%__MODULE__{} = combat, slot) when is_atom(slot),
    do: %{combat | equipped: Map.delete(combat.equipped, slot)}

  def unequip(%__MODULE__{} = combat, slot) when is_binary(slot),
    do: unequip(combat, to_slot!(slot))

  @doc """
  槽位是否已被占用（同槽互斥，命令层调用）。
  slot 可传 atom 或白名单内的字符串（同 equip 的归一化约定）。
  """
  def occupied?(%__MODULE__{equipped: equipped}, slot) when is_atom(slot),
    do: Map.has_key?(equipped, slot)

  def occupied?(%__MODULE__{} = combat, slot) when is_binary(slot),
    do: occupied?(combat, to_slot!(slot))

  # 装备槽位白名单：armor_slots()（字符串列表）+ weapon 类槽位。
  # 白名单外抛 ArgumentError，拒绝把任意字符串变成 atom（防 atom 表泄漏）。
  # 与 wield_command 同约定：normalize_armor_type 返回字符串、调用点转 atom。
  @slot_whitelist ~w(cloth head feet waist hands neck cloak finger weapon secondary_weapon handing)

  defp to_slot!(slot) when slot in @slot_whitelist, do: String.to_atom(slot)

  defp to_slot!(slot) do
    raise ArgumentError, "unknown equipment slot: #{inspect(slot)}"
  end

  @doc "武器快照（无则 nil）"
  def weapon(%__MODULE__{} = combat), do: Map.get(combat.equipped, :weapon)

  @doc """
  卸下主手武器（LPC 卸兵刃 `weap->move(environment(me))` 的装备侧）

  返回 `{combat, snapshot}`：`snapshot` 是被卸下的武器快照（含 `item_id` 与
  完整 `instance`，由 `wield` 写入），无武器时为 `{combat, nil}`。
  同时扣减该武器带来的 `apply/*` 临时加成，与 `unwield` 命令的
  `subtract_weapon_prop` 等价；掉落回房间由调用方（战斗结算）负责。
  """
  def disarm(%__MODULE__{} = combat) do
    case weapon(combat) do
      nil ->
        {combat, nil}

      snapshot ->
        combat = unequip(combat, :weapon)

        combat =
          case Map.get(snapshot, :prop) do
            nil -> combat
            prop -> apply_temp(combat, Equip.unequip_state(%{}, prop))
          end

        {combat, snapshot}
    end
  end

  def busy?(%__MODULE__{busy: busy}), do: busy > 0

  @doc "对目标造成气血伤害（受击方 vitals 扣 qi，不低于 0）"
  def apply_damage(%__MODULE__{} = combat, damage) when damage >= 0 do
    character = Process.get(:character)

    if character && not damage_immune?(character) do
      vitals = character.meta.vitals
      vitals = Vitals.damage(vitals, :qi, damage)
      character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
      Process.put(:character, character)
    end

    combat
  end

  # LPC `receive_damage` 空覆写（plot 保护 NPC）：免疫直接伤害。
  defp damage_immune?(%{meta: %{damage_immune: true}}), do: true
  defp damage_immune?(_character), do: false

  @doc """
  标记忙乱状态（对应 LPC start_busy/2）：设定忙乱轮数，取已有值与新值较大者

  `busy` 在战斗 tick 中逐轮递减；忙乱期间动作命令会被拒绝。
  """
  def start_busy(%__MODULE__{} = combat, rounds) when rounds > 0,
    do: %{combat | busy: max(combat.busy, trunc(rounds))}

  def start_busy(%__MODULE__{} = combat, _rounds), do: combat

  @doc "打断当前动作（对应 LPC interrupt_me/1）：忙乱清零"
  def interrupt(%__MODULE__{} = combat), do: %{combat | busy: 0}

  @doc "是否正在助战（coagent 帮手已出动）"
  def helping?(%__MODULE__{helping: helping}), do: helping == true

  @doc "标记/清除助战状态（coagent.c is_helping/set_helping）"
  def set_helping(%__MODULE__{} = combat, boolean), do: %{combat | helping: boolean == true}
end
