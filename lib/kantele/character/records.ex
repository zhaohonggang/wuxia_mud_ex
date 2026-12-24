defmodule ExVenture.Characters.Metadata do
  @moduledoc """
  玩家武侠属性的持久化（combat_exp/potential/skills/neili 上限等）

  对应 LPC 玩家 dbase 中可成长字段的落盘；登录时恢复。
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias ExVenture.Characters.Character

  schema "character_metadata" do
    belongs_to(:character, Character)

    field(:str, :integer, default: 20)
    field(:dex, :integer, default: 20)
    field(:con, :integer, default: 20)
    field(:int, :integer, default: 20)
    field(:combat_exp, :integer, default: 0)
    field(:potential, :integer, default: 100)
    field(:learned_points, :integer, default: 0)
    field(:max_neili, :integer, default: 200)
    field(:max_jingli, :integer, default: 0)
    field(:coins, :integer, default: 100)
    field(:bank_coins, :integer, default: 0)
    field(:score, :integer, default: 0)
    field(:weiwang, :integer, default: 0)
    field(:gongxian, :integer, default: 0)
    field(:shen, :integer, default: 0)
    field(:family, :map, default: %{})
    # LPC `set("gender", "男性")`。经 apply_to_character 写进 meta.env["gender"]，
    # 供 `me->query("gender")` 读取（11 条 valid_leave 条件依赖它）。
    field(:gender, :string, default: "男性")
    field(:skills, :map, default: %{})
    field(:mapped, :map, default: %{})
    field(:performs, {:array, :string}, default: [])
    field(:inventory, {:array, :map}, default: [])
    field(:equipment, :map, default: %{})
    field(:nickname, :string)
    field(:title, :string, default: "")
    field(:option, :map, default: %{})
    field(:alias_commands, :map, default: %{})
    field(:bag, :map, default: %{})
    field(:quest, :map, default: %{})
    field(:league, :map, default: %{})
    field(:brothers, {:array, :map}, default: [])
    field(:spouse, :map, default: %{})
    field(:schedule, :string)
    field(:tianshu_books, :map, default: %{})
    field(:jifen, :integer, default: 0)
    # marks：剧情/任务持久标记（LPC `set("marks/<key>", 1)`），如 %{"qianlong" => 1}
    field(:marks, :map, default: %{})
    # 注册/转世迁移承载字段（EX-注册与转世迁移计划.zh-CN.md Phase 0.2.1）：
    # env: LPC `set()` 属性统一仓库（gender/born/surname/registered/age/reborn
    #     计数/地府三关标记/startroom 等），落盘后重登不丢
    field(:env, :map, default: %{})

    # personality: 人格/天性（如 "国士无双"，仅转世时由 updated.c 设定；普通玩家恒 nil）。
    # 列名不能用 :character——schema 顶部 belongs_to(:character, Character) 已占用该名。
    field(:personality, :string)

    # guilty: 戒律违犯计数（LPC query("guilty")；杀僧/食肉等破戒 +1，0=清净）；落盘后重登恢复
    field(:guilty, :integer, default: 0)

    # per/kar: 容貌/福缘，由新玩家「阎罗殿洗点」(washto) 分配，随机 5+random(26)
    field(:per, :integer, default: 20)
    field(:kar, :integer, default: 0)
    # setup_done: 注册问答是否完成（首登判定）；迁移前既有行回填 true
    field(:setup_done, :boolean, default: false)
    # 拱猪持久统计（inherit/room/pigroom.c after_hand）：
    field(:pig_played, :integer, default: 0)
    field(:pig_score, :integer, default: 0)
    field(:pig_head, :integer, default: 0)

    # channels：LPC `query("channels")` 收听频道列表（tune.c/channeld.c 自动 tune），重登恢复
    field(:channels, {:array, :string}, default: [])
    # 击杀计数（对应 LPC combatd.c combat/PKS/MKS/WPK）：
    # - pks：杀害的玩家数目
    # - mks：杀死的 NPC 数目
    # - wpk：主动杀死玩家的次数
    # - wpk_good/bad/notgood/notbad：按受害者正邪阵营细分的 WPK
    field(:pks, :integer, default: 0)
    field(:mks, :integer, default: 0)
    field(:wpk, :integer, default: 0)
    field(:wpk_good, :integer, default: 0)
    field(:wpk_bad, :integer, default: 0)
    field(:wpk_notgood, :integer, default: 0)
    field(:wpk_notbad, :integer, default: 0)

    timestamps()
  end

  def changeset(struct, params) do
    struct
    |> cast(params, [
      :character_id,
      :str,
      :dex,
      :con,
      :int,
      :combat_exp,
      :potential,
      :learned_points,
      :max_neili,
      :max_jingli,
      :coins,
      :bank_coins,
      :score,
      :weiwang,
      :gongxian,
      :shen,
      :family,
      :gender,
      :skills,
      :mapped,
      :performs,
      :inventory,
      :equipment,
      :nickname,
      :title,
      :option,
      :alias_commands,
      :bag,
      :quest,
      :league,
      :brothers,
      :spouse,
      :schedule,
      :tianshu_books,
      :jifen,
      :marks,
      :env,
      :personality,
      :per,
      :kar,
      :setup_done,
      :pig_played,
      :pig_score,
      :pig_head,
      :pks,
      :mks,
      :wpk,
      :wpk_good,
      :wpk_bad,
      :wpk_notgood,
      :wpk_notbad,
      :channels
    ])
    |> validate_required([:character_id])
    |> unique_constraint(:character_id)
  end
end

defmodule Kantele.Character.Records do
  @moduledoc """
  玩家战斗属性存取（Kantele 内存结构 <-> DB）

  - 登录：`load/1` 按角色名恢复 Stats 与 neili 上限
  - 成长：击杀奖励、learn/practice 后调用 `save/1` 落盘
  """

  require Logger

  import Ecto.Query

  alias ExVenture.Characters.Character
  alias ExVenture.Characters.Metadata
  alias ExVenture.Repo
  alias Kantele.Character.Stats

  @doc """
  按角色名加载持久化属性，无记录则返回 nil（调用方用默认值）
  """
  def load(character_name) do
    case find_character(character_name) do
      nil ->
        :error

      character ->
        case Repo.get_by(Metadata, character_id: character.id) do
          nil -> :error
          metadata -> {:ok, metadata, character.wiz_level || 0}
        end
    end
  end

  @doc """
  保存玩家属性（仅 PlayerMeta 生效；失败只记日志，绝不影响游戏进程）

  这里的「失败」包含两类，缺一不可：

    * **异常**（`rescue`）—— 如 `DBConnection.OwnershipError`（测试沙盒没签出连接）
    * **进程退出**（`catch :exit`）—— 连接池取用失败是 exit 而不是 raise：
      `DBConnection.Holder.checkout/3` 会抛 `{:shutdown, "owner <pid> exited"}`、
      `:timeout` 等
  """
  def save(%{meta: %Kantele.Character.PlayerMeta{}, name: name} = character) do
    meta = character.meta

    # 击杀计数：从 meta.combat.temp 映射读取（enemy_died/2 维护，Craft.killer_reward/3 为物品级）
    combat = Map.get(meta, :combat) || %{}
    temp = Map.get(combat, :temp) || %{}
    pks = Map.get(temp, :PKS, 0)
    mks = Map.get(temp, :MKS, 0)
    wpk = Map.get(temp, :WPK, 0)
    wpk_good = Map.get(temp, :WPK_GOOD, 0)
    wpk_bad = Map.get(temp, :WPK_BAD, 0)
    wpk_notgood = Map.get(temp, :WPK_NOTGOOD, 0)
    wpk_notbad = Map.get(temp, :WPK_NOTBAD, 0)

    # vitals / stats 可能为 nil（如测试手工构造的角色未初始化），
    # 兜底为空结构体，避免 nil.字段 被 Elixir 解析为 nil.函数() 调用而抛 UndefinedFunctionError。
    vitals = meta.vitals || %Kantele.Character.Vitals{}
    stats = meta.stats || %Kantele.Character.Stats{}

    with {:ok, record} <- ensure_record(name) do
      metadata =
        Metadata.changeset(record, %{
          str: stats.str || 0,
          dex: stats.dex || 0,
          con: stats.con || 0,
          int: stats.int || 0,
          combat_exp: stats.combat_exp || 0,
          potential: stats.potential || 0,
          learned_points: stats.learned_points || 0,
          max_neili: vitals.max_neili || 200,
          max_jingli: vitals.max_jingli || 0,
          coins: meta.coins || 0,
          bank_coins: meta.bank_coins || 0,
          score: stats.score || 0,
          weiwang: stats.weiwang || 0,
          gongxian: stats.gongxian || 0,
          shen: stats.shen || 0,
          family: serialize_family(meta.family),
          # %Stats{} 空结构体 skills/mapped 为 nil，NOT NULL 列需兜底空 map
          skills: stats.skills || %{},
          mapped: stats.mapped || %{},
          # performs 运行态是 MapSet；兜底 nil/列表，避免 MapSet.to_list/1 FunctionClauseError
          performs: MapSet.new(stats.performs || []) |> MapSet.to_list(),
          inventory: Enum.map(character.inventory, &serialize_inventory_item/1),
          # meta.combat 可能为 nil（手工构造测试角色），守卫避免 nil.equipped 抛
          # UndefinedFunctionError{module: nil, function: :equipped}；equipped 为 nil 时
          # 兜底空 map，serialized_equipment(%{}) 返回 %{}。
          equipment: serialized_equipment(Map.get(meta.combat || %{}, :equipped) || %{}),
          nickname: meta.nickname,
          title: meta.title || "",
          option: meta.option || %{},
          alias_commands: meta.alias_commands || %{},
          bag: Kantele.Item.Backpack.serialize(meta.bag || []),
          quest: Kantele.Quest.serialize(meta.quests),
          league: meta.league || %{},
          brothers: meta.brothers || [],
          spouse: meta.spouse || %{},
          schedule: meta.schedule,
          tianshu_books: meta.tianshu_books || %{},
          jifen: meta.jifen || 0,
          marks: meta.marks || %{},
          channels: tuned_channels(meta),
          # 注册/转世迁移承载字段（Phase 0.2.1）：
          # - per/kar 取 Stats 真实值（由 washto 分配）
          # - env 整表落盘（gender/born/surname/registered/reborn 计数/三关标记/startroom）
          # - character 人格（转世设"国士无双"，普通玩家恒 nil）
          # - gender 回写 env.gender 的当前值，闭合读/写环；缺失时兜底 "男性"，
          #   否则写入 nil 会撞数据库 gender 列 NOT NULL 约束（not_null_violation）。
          per: stats.per || 0,
          kar: stats.kar || 0,
          env: meta.env,
          personality: meta.character,
          guilty: meta.guilty || 0,
          gender: Map.get(meta.env, :gender) || "男性",
          # 拱猪持久统计（after_hand 写入，重登恢复）：
          pig_played: meta.pig_played || 0,
          pig_score: meta.pig_score || 0,
          pig_head: meta.pig_head || 0,
          # setup_done: 注册问答完成标志（首登判定）；新玩家问答结束置 true
          setup_done: meta.setup_done,
          # 击杀计数（对应 LPC combatd.c combat/PKS/MKS/WPK）
          pks: pks,
          mks: mks,
          wpk: wpk,
          wpk_good: wpk_good,
          wpk_bad: wpk_bad,
          wpk_notgood: wpk_notgood,
          wpk_notbad: wpk_notbad
        })

      case Repo.insert_or_update(metadata) do
        {:ok, _metadata} ->
          :ok

        {:error, changeset} ->
          Logger.warn("Failed to save character metadata - #{inspect(changeset.errors)}")
          :error
      end
    end
  rescue
    error ->
      case error do
        %DBConnection.OwnershipError{} ->
          # 测试沙盒未签出连接：属预期噪音，降级记录
          Logger.debug("Skipped saving character metadata in sandbox")
          :error

        _ ->
          Logger.error("Failed to save character metadata - #{inspect(error)}")
          :error
      end
  catch
    # 连接池的取用失败是 **exit**（`DBConnection.Holder.checkout` 抛
    # `{:shutdown, "owner <pid> exited"}` / `:timeout`），`rescue` 抓不到。
    # 不在这里兜住，一次落库失败就会把角色进程打死，与本函数承诺的
    # 「失败只记日志，绝不影响游戏进程」相反。
    :exit, reason ->
      Logger.error("Failed to save character metadata - exit: #{inspect(reason)}")
      :error
  end

  def save(_character), do: :error

  # b6/B4 多槽位序列化：每个槽位独立键（"weapon"/"cloth"/"head"/...），
  # 快照含可选 prop 表（string-key JSON）
  defp serialized_equipment(equipped) do
    Enum.into(equipped, %{}, fn {slot, snap} ->
      {to_string(slot), snapshot_to_json(snap)}
    end)
  end

  defp snapshot_to_json(snap) do
    json = %{"name" => Map.get(snap, :name)}

    json =
      case Map.get(snap, :skill_type) do
        nil -> json
        v -> Map.put(json, "skill_type", v)
      end

    json =
      case Map.get(snap, :damage) do
        nil -> json
        v -> Map.put(json, "damage", v)
      end

    json =
      case Map.get(snap, :armor) do
        nil -> json
        v -> Map.put(json, "armor", v)
      end

    case Map.get(snap, :prop) do
      nil -> json
      prop -> Map.put(json, "prop", stringify_keys(prop))
    end
  end

  defp stringify_keys(prop) when is_map(prop) do
    Enum.into(prop, %{}, fn
      {key, value} when is_atom(key) -> {Atom.to_string(key), value}
      {key, value} -> {key, value}
    end)
  end

  @doc "把持久化记录合并进新建角色的 meta"
  def apply_to_character(character, nil, _wiz_level), do: character

  @default_skills %{
    "unarmed" => 60,
    "sword" => 60,
    "dodge" => 60,
    "parry" => 60,
    "force" => 20
  }

  def apply_to_character(character, {:ok, metadata}, wiz_level) do
    # 保底合并：存档里的等级与默认值取较大者，
    # 防止历史坏档（空 skills 等）把角色打回零级
    skills =
      Map.merge(@default_skills, atomize_keys(metadata.skills), fn
        _key, default_lvl, loaded_lvl -> max(default_lvl, loaded_lvl)
      end)

    combat_exp = max(metadata.combat_exp, 0)
    potential = max(metadata.potential, 100)

    stats = %Stats{
      str: metadata.str,
      dex: metadata.dex,
      con: metadata.con,
      int: metadata.int,
      combat_exp: combat_exp,
      potential: potential,
      learned_points: max(metadata.learned_points || 0, 0),
      score: max(metadata.score || 0, 0),
      weiwang: max(metadata.weiwang || 0, 0),
      gongxian: max(metadata.gongxian || 0, 0),
      shen: metadata.shen || 0,
      skills: skills,
      mapped: atomize_keys(metadata.mapped),
      performs: MapSet.new(metadata.performs),
      # per/kar 由存档恢复；旧档缺列时退化为缺省（per=20, kar=0）
      per: metadata.per || 20,
      kar: metadata.kar || 0
    }

    vitals =
      character.meta.vitals
      |> Map.put(:max_neili, metadata.max_neili)
      |> Map.put(:base_neili, metadata.max_neili)
      |> Map.put(:neili, metadata.max_neili)
      |> Map.put(:max_jingli, metadata.max_jingli || 0)
      |> Map.put(:jingli, metadata.max_jingli || 0)
      |> Kantele.Character.Vitals.recalculate_max_neili(stats, character)

    inventory = restore_inventory(character.inventory, metadata.inventory)
    combat = restore_equipment(Kantele.Character.Combat.new(), metadata.equipment)
    # 击杀计数（PKS/MKS/WPK 及正邪细分）落盘后重登恢复到 combat.temp，
    # 供 shaolin_kneel.ex（K_record = PKS + MKS）与 shaolin_gate.ex（WPK 门控）读取。
    temp =
      combat.temp
      |> Map.put(:PKS, metadata.pks || 0)
      |> Map.put(:MKS, metadata.mks || 0)
      |> Map.put(:WPK, metadata.wpk || 0)
      |> Map.put(:WPK_GOOD, metadata.wpk_good || 0)
      |> Map.put(:WPK_BAD, metadata.wpk_bad || 0)
      |> Map.put(:WPK_NOTGOOD, metadata.wpk_notgood || 0)
      |> Map.put(:WPK_NOTBAD, metadata.wpk_notbad || 0)

    combat = Map.put(combat, :temp, temp)

    meta =
      character.meta
      |> Map.put(:stats, stats)
      |> Map.put(:vitals, vitals)
      |> Map.put(:combat, combat)
      # env 整表恢复（注册/转世迁移核心）：以存档 env 为准（落盘的 LPC `set()`
      # 属性：gender/born/surname/registered/reborn 计数/三关标记/startroom…），
      # 兜底补 gender（缺省 "男性"）。旧档 metadata.env 为 nil → 视如 %{}。
      #
      # key 必须是**原子** :gender：`query_prop/2` 走
      # `TreeMap.query(env, path_parts(key))`，而 `path_parts/1` 做的是
      # `String.to_atom/1`。用字符串 key 的话 query 永远读不到
      # （顺带发现：`set` 命令写的是字符串 key，所以 `set gender 男性`
      #   与 `query("gender")` 本来就接不上，那是另一个既有问题）。
      |> Map.update(:env, %{}, fn existing ->
        Map.merge(existing || %{}, atomize_env_keys(metadata.env))
        |> Map.put_new(:gender, metadata.gender || "男性")
        # 镜像 setup_done 至 env，供任何 query("setup_done") 消费者读取（LPC 兼容）
        |> Map.put(:setup_done, metadata.setup_done)
      end)
      # character 人格：转世设 "国士无双"，普通玩家恒 nil（与 LPC 一致）。
      # 注意此处从 DB 列 personality 读回（schema 不能用 :character 作列名）。
      |> Map.put(:character, metadata.personality)
      # guilty: 戒律违犯计数（杀僧/食肉等破戒，0=清净）；重登经 apply_to_character 恢复
      |> Map.put(:guilty, metadata.guilty || 0)
      # 拱猪持久统计（after_hand 写入，重登恢复）：
      |> Map.put(:pig_played, metadata.pig_played || 0)
      |> Map.put(:pig_score, metadata.pig_score || 0)
      |> Map.put(:pig_head, metadata.pig_head || 0)
      # setup_done：注册问答完成标志（首登判定，决定登录落点/控制器）
      |> Map.put(:setup_done, metadata.setup_done)
      |> Map.put(:coins, max(metadata.coins || 0, 0))
      |> Map.put(:bank_coins, metadata.bank_coins || 0)
      |> Map.put(:family, restore_family(metadata.family))
      |> Map.put(:nickname, metadata.nickname)
      |> Map.put(:title, metadata.title || "")
      |> Map.put(:option, metadata.option || %{})
      |> Map.put(:alias_commands, metadata.alias_commands || %{})
      |> Map.put(:bag, Kantele.Item.Backpack.deserialize(metadata.bag))
      |> Map.put(:quests, Kantele.Quest.deserialize(metadata.quest))
      |> Map.put(:league, restore_optional_map(metadata.league))
      |> Map.put(:brothers, List.wrap(metadata.brothers))
      |> Map.put(:spouse, restore_spouse(metadata.spouse))
      |> Map.put(:schedule, metadata.schedule)
      |> Map.put(:tianshu_books, metadata.tianshu_books || %{})
      |> Map.put(:jifen, metadata.jifen || 0)
      |> Map.put(:marks, metadata.marks || %{})
      # channels：LPC `query("channels")` 收听频道列表，重登恢复（旧存档为 nil 时空表）
      |> Map.put(:channels, List.wrap(metadata.channels))

    character = %{character | meta: meta, inventory: inventory}

    # 回灌「与生俱来」特技（注册 born_player 授予，经 env[:special_skills] 落盘）：
    # character.attributes 当前不进 DB 列，故用 env 镜像持久化后在登录时恢复，
    # 避免重登即丢（与 SpecialSkills 宿主形状一致：attributes["special_skills"][id]=true）。
    specials = Map.get(character.meta.env, :special_skills, []) || []

    character =
      if specials == [] do
        character
      else
        existing = Map.get(character.attributes, "special_skills", %{})
        merged = Enum.reduce(specials, existing, fn id, acc -> Map.put(acc, id, true) end)
        %{character | attributes: Map.put(character.attributes, "special_skills", merged)}
      end

    %{character | attributes: Map.put(character.attributes, "wiz_level", wiz_level)}
  end

  # 存档里的 family 是 string-key JSON，转回 atom-key 运行态
  #
  # `generation` / `enter_time` 对齐 LPC `family["generation"]` / `family["enter_time"]`：
  # `look2 <人物>` 的师门关系行（师兄/师弟/师父/师伯/师叔/弟子/师侄）要靠
  # generation 定辈分、enter_time 定先后。这两个键此前**没有落盘**，重登后关系行
  # 只能退化。这里补上（`family` 列是 `:map`，多两个键不影响既有存档）。
  defp restore_family(family) when is_map(family) and map_size(family) > 0 do
    %{
      name: family["name"],
      master_id: family["master_id"],
      master_name: family["master_name"],
      class: family["class"],
      title: family["title"],
      beggarlvl: family["beggarlvl"],
      generation: family["generation"],
      enter_time: family["enter_time"]
    }
    |> drop_nil_values()
  end

  defp restore_family(_), do: nil

  # league/brothers 等社会字段：空表/空 map 视为缺失（nil），否则原样恢复
  defp restore_optional_map(map) when is_map(map) and map_size(map) > 0, do: map
  defp restore_optional_map(_), do: nil

  # spouse 落盘是 string-key JSON，转回 atom-key 运行态；空 map 视为未婚(nil)
  defp restore_spouse(spouse) when is_map(spouse) and map_size(spouse) > 0 do
    %{id: spouse["id"], name: spouse["name"]}
  end

  defp restore_spouse(_), do: nil

  # channels 存盘规整：LPC `query("channels")` 是频道名 string 数组。
  # 运行态可能混入 atom/其它值（手工构造的测试角色），统一 to_string 过滤 nil。
  defp tuned_channels(%{channels: channels}) when is_list(channels) do
    Enum.flat_map(channels, fn
      nil -> []
      other -> [to_string(other)]
    end)
  end

  defp tuned_channels(_meta), do: []

  defp serialize_family(nil), do: %{}

  defp serialize_family(%{} = family) do
    case {Map.get(family, :name), Map.get(family, :master_id)} do
      {nil, nil} ->
        # 剃度玩家可能只有 class=bonze 而无门派/师父（LPC class 与 family 独立）；
        # 这里必须保留 class，否则重登后 query("class") 恒 nil、又会被清法收为俗家弟子。
        case Map.get(family, :class) do
          nil -> %{}
          class -> %{class: class}
        end

      _ ->
        %{
          name: Map.get(family, :name),
          master_id: Map.get(family, :master_id),
          master_name: Map.get(family, :master_name)
        }
        |> maybe_put_class(family)
        |> maybe_put_title(family)
        |> maybe_put_beggarlvl(family)
        |> maybe_put_generation(family)
        |> maybe_put_enter_time(family)
    end
  end

  defp serialize_family(_), do: %{}

  defp maybe_put_class(json, family) do
    case Map.get(family, :class) do
      nil -> json
      class -> Map.put(json, :class, class)
    end
  end

  defp maybe_put_title(json, family) do
    case Map.get(family, :title) do
      nil -> json
      title when is_binary(title) and byte_size(title) > 0 -> Map.put(json, :title, title)
      _ -> json
    end
  end

  defp maybe_put_beggarlvl(json, family) do
    case Map.get(family, :beggarlvl) do
      nil -> json
      lvl when is_integer(lvl) -> Map.put(json, :beggarlvl, lvl)
      _ -> json
    end
  end

  # `generation` / `enter_time` 对齐 LPC `family["generation"]` / `family["enter_time"]`。
  # 见 restore_family 的注释：`look2 <人物>` 的师门关系行靠这两个键定辈分与先后。
  defp maybe_put_generation(json, family) do
    case Map.get(family, :generation) do
      nil -> json
      gen when is_integer(gen) -> Map.put(json, :generation, gen)
      _ -> json
    end
  end

  defp maybe_put_enter_time(json, family) do
    case Map.get(family, :enter_time) do
      nil -> json
      t when is_integer(t) -> Map.put(json, :enter_time, t)
      _ -> json
    end
  end

  defp drop_nil_values(map) do
    map |> Enum.reject(fn {_k, v} -> is_nil(v) end) |> Map.new()
  end

  # 背包项：只存 `item_id` + 容器液体余量（`Liquid.serialize/1`）
  # + 含沙射影毒针余量（`Needle.serialize/1`，LPC `set("zhen", N)`）
  # + 可消耗余量（`Consumable.serialize/1`，LPC `food_remaining`/`remaining`/`mi_count`）。
  #
  # **不**存 `instance.meta` 全量 —— 秘籍的随机标题/技能按 LPC
  # 「驱动重启后重跑 `create()`」的语义每次登录重掷（见 restore_inventory/2 注释），
  # 一旦被存档固化就再也不会变。液体/毒针余量不同：LPC 里它们是对象状态，
  # 跨登录要保留。
  defp serialize_inventory_item(instance) do
    %{item_id: instance.item_id}
    |> Map.merge(Kantele.World.Item.Liquid.serialize(instance))
    |> Map.merge(Kantele.World.Item.Needle.serialize(instance))
    |> Map.merge(Kantele.World.Item.Consumable.serialize(instance))
    # P0-1 容器内容（LPC all_inventory(dest)）：每实例嵌套内容随背包落盘，
    # 与 Liquid/Needle 同为增量键；无内容时返回 %{}（旧格式兼容）。
    |> Map.merge(Kantele.World.Container.serialize(instance))
  end

  # 存档里有背包记录则按 item_id 重建实例；空记录保留默认新手物品
  defp restore_inventory(default_inventory, []) do
    default_inventory
  end

  defp restore_inventory(default_inventory, saved) when is_list(saved) do
    now = DateTime.utc_now()

    # 存档只存 item_id；wuji 类书册重建成实例后按对象创建重掷一次骰
    # （与 LPC 驱动重启后所有对象重跑 create() 一致，见
    #  docs/lpc-port-gaps.zh-CN.md §十二之一 的持久化语义）——普通秘籍则把
    #  共享 book 元数据拷进 instance.meta，否则研习命令读不到。
    Enum.map(saved, fn entry ->
      instance = %Kalevala.World.Item.Instance{
        id: Kalevala.World.Item.Instance.generate_id(),
        item_id: entry["item_id"],
        created_at: now,
        meta: %{}
      }

      instance
      |> Kantele.World.Item.Liquid.restore(entry)
      |> Kantele.World.Item.Needle.restore(entry)
      |> Kantele.World.Item.Consumable.restore(entry)
      # P0-1：容器内容随背包恢复（双写两层，见 Kantele.World.Container）
      |> Kantele.World.Container.restore(entry)
      |> Kantele.World.Item.materialize_book()
    end)
  end

  defp restore_inventory(default_inventory, _other), do: default_inventory

  # b6/B4 双读兼容：
  # - 新格式：每槽位一键（"weapon"/"cloth"/"head"/...）
  # - 旧格式：单层 %{"weapon" => snap, "armor" => snap}，"armor" 无类型信息，
  #   归入 cloth 槽位（袍类是历史唯一护甲）
  defp restore_equipment(combat, equipment) when is_map(equipment) do
    Enum.reduce(equipment, combat, fn {key, snap}, acc ->
      cond do
        key == "weapon" ->
          maybe_equip(acc, weapon_snapshot(snap), :weapon)

        key == "armor" ->
          maybe_equip(acc, armor_snapshot(snap), :cloth)

        true ->
          case Kantele.World.Item.Meta.normalize_armor_type(key) do
            nil -> acc
            slot -> maybe_equip(acc, armor_snapshot(snap), String.to_atom(slot))
          end
      end
    end)
  end

  defp maybe_equip(combat, nil, _slot), do: combat

  defp maybe_equip(combat, snapshot, slot),
    do: Kantele.Character.Combat.equip(combat, slot, snapshot)

  # 存档里的快照是 string-key 的 JSON 对象，转回 atom-key 快照
  defp weapon_snapshot(nil), do: nil

  defp weapon_snapshot(%{"name" => name} = s),
    do: %{
      name: name,
      skill_type: s["skill_type"] || "sword",
      damage: s["damage"] || 0,
      prop: prop_from_json(s["prop"])
    }

  defp armor_snapshot(nil), do: nil

  defp armor_snapshot(%{"name" => name} = s),
    do: %{name: name, armor: s["armor"] || 0, prop: prop_from_json(s["prop"])}

  defp prop_from_json(nil), do: nil

  defp prop_from_json(prop) when is_map(prop) do
    Enum.into(prop, %{}, fn {key, value} ->
      {String.to_atom(key), value}
    end)
  end

  defp prop_from_json(_), do: nil

  def apply_to_character(character, :error, _wiz_level), do: character

  @doc "Backward-compatible 2-arg version (wiz_level defaults to 0)"
  def apply_to_character(character, {:ok, metadata}) do
    apply_to_character(character, {:ok, metadata}, 0)
  end

  def apply_to_character(character, :error) do
    apply_to_character(character, :error, 0)
  end

  defp ensure_record(character_name) do
    case find_character(character_name) do
      nil ->
        # telnet 直接登录的角色尚无档案：首次保存时自动建档
        changeset = Character.create_changeset(%Character{}, %{name: character_name})

        case Repo.insert(changeset) do
          {:ok, character} ->
            {:ok, insert_metadata(character.id)}

          {:error, _changeset} ->
            case find_character(character_name) do
              nil ->
                :error

              character ->
                {:ok, insert_metadata(character.id)}
            end
        end

      character ->
        {:ok, insert_metadata(character.id)}
    end
  end

  defp insert_metadata(character_id) do
    case Repo.get_by(Metadata, character_id: character_id) do
      nil -> Repo.insert!(Metadata.changeset(%Metadata{}, %{character_id: character_id}))
      metadata -> metadata
    end
  end

  @doc "按角色名查找持久化的 Character 行，供银行转账等离线目标加载使用"
  def find_character(name) do
    Repo.one(from c in Character, where: c.name == ^name, limit: 1)
  end

  defp atomize_keys(nil), do: %{}

  # 统一为字符串键（与 Stats.skill/2 的查找方式一致）
  defp atomize_keys(map) do
    Enum.into(map, %{}, fn {key, value} ->
      {key, value}
    end)
  end

  # env 从 DB(jsonb) 读出时键是字符串，而运行态 meta.env 用原子键
  # （`meta.env[:gender]`/`[:startroom]`/`[:setup_done]`），故合并前把顶层键
  # 统一为原子，闭合读/写环。env 键由本框架指令写入（非玩家任意输入），
  # 用 String.to_atom 风险可控。
  defp atomize_env_keys(nil), do: %{}

  defp atomize_env_keys(env) when is_map(env) do
    Enum.into(env, %{}, fn
      {key, value} when is_binary(key) -> {String.to_atom(key), value}
      {key, value} -> {key, value}
    end)
  end
end
