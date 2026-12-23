defmodule Kantele.World.QuestTargetNPC do
  @moduledoc """
  师门任务动态目标 NPC 的**生产侧实体 / 落位 / 游走 / 生命周期**（阶段 A）。

  对应 LPC：
    - `adm/daemons/questd.c:660-680, 771-787`：接受师门任务时 `new(killed.c)`、
      `NPC_D->place_npc`、`NPC_D->set_from_me`、`add_temp("apply/...")`、
      `set_temp("quester", who->query("id"))`、`NPC_D->random_move`，并把
      `quest/id`、`quest/name`、`quest/place`、`quest/limit` 等写进玩家属性。
    - `kungfu/class/generate/killed.c:13-37, 39-136`：随机姓名/性别/年龄、
      `set_from_me` 属性与气血缩放、`apply` 加成、`born_time`/`dest_time` 超时、
      `silver` 随身银两。
    - `adm/daemons/npcd.c:20-218, 428-497, 501-611`：完整 `place` 地点→房间表、
      `place_npc` 落位、`random_move` 沿出口游走（MAX_MOVED 折返）、`random_place`。

  ## 与消费侧 `QuestTarget` 的分工

  本模块负责**生成并驱动**动态目标 NPC，每次落位/游走/注销都同步
  `Kantele.World.QuestTarget.register/move/unregister`，使消费侧 `rideto npc`
  （`Kantele.Character.RidetoCommand`）能通过玩家 `meta.env[:quest][:id]` 定位到目标房间。

  阶段 A 只落地「动态目标 NPC 实体 + 落位 + 游走 + 超时销毁」；
  「师门任务接受派发写 `quest/*`」（阶段 B）与「击杀交付/取消/过期奖励链」（阶段 C）
  见 `docs/师门任务动态目标NPC移植计划.zh-CN.md`。
  """

  alias Kantele.Character.Combat
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.NameGenerator
  alias Kantele.World.QuestTarget

  # LPC `adm/daemons/npcd.c:20-218` 完整 `place` 表：地点名 → EX `zone:key` 房间列表。
  # LPC `/d/<zone>/<name>` 归一为 `"<zone>:<name>"`；长安四城门在 EX 中带下划线
  # （`dong_chengmen` 等，已按 EX 实际房间 id 对齐）。141 个房间全部在 EX UCL 中存在。
  @places %{
    "洛阳城" => [
      "luoyang:xidoor",
      "luoyang:beidoor",
      "luoyang:dongdoor",
      "luoyang:nandoor",
      "luoyang:juyi",
      "luoyang:nantou",
      "luoyang:suanming",
      "luoyang:laofang",
      "luoyang:center",
      "luoyang:nantou2"
    ],
    "北京城" => [
      "beijing:tiananmen",
      "beijing:dianmen",
      "beijing:huangling",
      "beijing:wenmiao",
      "beijing:xingchang",
      "beijing:minju_y",
      "beijing:mianguan",
      "beijing:yong_3",
      "beijing:tiantan",
      "beijing:caishi"
    ],
    "长安城" => [
      "changan:dong_chengmen",
      "changan:nan_chengmen",
      "changan:xi_chengmen",
      "changan:bei_chengmen",
      "changan:qinglong2",
      "changan:baihu2"
    ],
    "开封城" => [
      "kaifeng:road4",
      "kaifeng:zhuque",
      "kaifeng:yanqing",
      "kaifeng:huiguan",
      "kaifeng:nanying",
      "kaifeng:fangsheng"
    ],
    "中州城" => [
      "zhongzhou:shizhongxin",
      "zhongzhou:nanmeng",
      "zhongzhou:beimen",
      "zhongzhou:chenglou",
      "zhongzhou:yanlingdong1",
      "zhongzhou:inpomiao"
    ],
    "苏州城" => [
      "suzhou:xidajie2",
      "suzhou:dongdajie2",
      "suzhou:road5",
      "suzhou:road1",
      "suzhou:gumujiaohe",
      "suzhou:zhenquting"
    ],
    "杭州城" => [
      "hangzhou:suti2",
      "hangzhou:jujingyuan",
      "hangzhou:liuzhuang",
      "hangzhou:road19",
      "hangzhou:huangniling",
      "hangzhou:qinglindong"
    ],
    "襄阳城" => [
      "xiangyang:westjie2",
      "xiangyang:southjie2",
      "xiangyang:xiaorong1",
      "xiangyang:zhonglie",
      "xiangyang:guangchang",
      "xiangyang:dingzi"
    ],
    "扬州城" => ["city:beimen", "city:nanmen", "city:ximen", "city:dongmen"],
    "昆明城" => ["kunming:nandajie2", "kunming:yunnan1", "kunming:xiaoximen", "kunming:xiaolu"],
    "荆州城" => ["jingzhou:guangchang", "jingzhou:jznanmen", "jingzhou:wenquan", "jingzhou:zizhulin"],
    "兰州城" => ["lanzhou:guangchang", "lanzhou:nroad1", "lanzhou:nanmen", "lanzhou:ximen"],
    "成都城" => [
      "chengdu:southroad1",
      "chengdu:qingyanggong",
      "chengdu:northroad2",
      "chengdu:fuheqiaoe"
    ],
    "福州城" => ["fuzhou:ximendajie", "fuzhou:dongxiaojie", "fuzhou:nanmen", "fuzhou:pingshan"],
    "灵州城" => ["lingzhou:xidajie", "lingzhou:nanmen", "lingzhou:dongdajie"],
    "武功镇" => ["quanzhen:xijie", "quanzhen:nanjie"],
    "泉州城" => ["quanzhou:zhongxin"],
    "华山附近" => ["huashan:pingxinshi", "village:square", "village:wexit"],
    "凌霄城附近" => ["lingxiao:sroad5", "lingxiao:bar"],
    "五毒教附近" => ["wudu:cun3", "wudu:jiang2", "wudu:bianzhai1", "wudu:milin4"],
    "佛山一带" => ["foshan:street1", "foshan:southgate"],
    "南海一带" => ["xiakedao:xkroad4"],
    "汝州一带" => ["shaolin:ruzhou"],
    "嵩山一带" => ["songshan:tianzhongge", "shaolin:shijie1", "shaolin:shijie8"],
    "终南山" => [
      "quanzhen:shanlu1",
      "quanzhen:shijie1",
      "quanzhen:shijie9",
      "quanzhen:cuipinggu",
      "quanzhen:baishulin3",
      "gumu:taiyi1",
      "gumu:shenheyuan",
      "quanzhen:banshanting"
    ],
    "星宿海" => ["xiyu:tianroad2"],
    "天山" => ["lingjiu:yan"],
    "关外" => [
      "guanwai:baihe",
      "guanwai:road8",
      "guanwai:xuedi1",
      "guanwai:beicheng",
      "guanwai:shanshenmiao"
    ],
    "西域" => [
      "xiyu:shamo5",
      "baituo:gebi",
      "xueshan:shenghu",
      "xueshan:hubian4",
      "xuedao:sroad3",
      "xuedao:nroad6",
      "mingjiao:gebitan5",
      "xiyu:nanjiang2"
    ],
    "大理一带" => [
      "dali:northgate",
      "dali:southgate",
      "dali:shanlu2",
      "dali:buxiongbu",
      "dali:jinzhihe",
      "dali:xiaodao1",
      "dali:tianweijing",
      "dali:wuding",
      "dali:luwang",
      "dali:gudao",
      "dali:biluoxueshan",
      "dali:zhenxiong",
      "dali:yixibu",
      "dali:cangshanzhong",
      "dali:wumeng",
      "dali:hongsheng"
    ]
  }

  # LPC `questd.c:669`：`NPC_D->place_npc(ob, ...)` 的 `in_place` 限制。
  @quest_places_low ["大理一带", "终南山", "关外", "西域"]
  @quest_places_mid ["大理一带", "终南山", "西域"]
  @max_moved 5

  # LPC `chinese.c` 武当分支的公共技能表（阶段 A 核心战斗 + 道学/太极神功条件技能）。
  @npc_skills [
    "force",
    "taiji-shengong",
    "taoism",
    "parry",
    "dodge",
    "tiyunzong",
    "sword",
    "taiji-jian",
    "hand",
    "paiyun-shou",
    "unarmed",
    "taiji-quan",
    "literate",
    "martial-cognize"
  ]

  @doc "LPC `npcd.c` 完整地点表（地点名 → EX 房间 id 列表）。"
  def places, do: @places

  @doc """
  LPC `questd.c:669` 按接任务者 `combat_exp` 决定可用的任务地点集合：
  - `< 500000` → `{"大理一带", "终南山", "关外", "西域"}`
  - `< 800000` → `{"大理一带", "终南山", "西域"}`
  - `>= 800000` → 全部 30 个地点（`in_place = 0`）
  """
  def allowed_places(combat_exp) when is_integer(combat_exp) and combat_exp < 500_000,
    do: @quest_places_low

  def allowed_places(combat_exp) when is_integer(combat_exp) and combat_exp < 800_000,
    do: @quest_places_mid

  def allowed_places(_combat_exp), do: Map.keys(@places)

  @doc """
  LPC `npcd.c:516-563` `place_npc/2`：在允许地点中按 `not_place` 排除后随机取一个地点，
  再在该地点的房间表中随机取一个房间落位。

  返回 `{:ok, %{place: place, room_id: room_id}}`；无候选返回 `:error`。
  `rng` 可注入以便定向测试钉住结果（默认 `&:rand.uniform/1`）。
  """
  def place_npc(opts \\ []) do
    opts = Enum.into(opts, %{})
    allowed = Map.get(opts, :allowed_places) || Map.keys(@places)
    not_place = List.wrap(Map.get(opts, :not_place, []))
    in_place = Map.get(opts, :in_place)
    rng = Map.get(opts, :rng, &:rand.uniform/1)

    candidates =
      (in_place || allowed)
      |> Enum.filter(&(&1 in allowed and &1 not in not_place))
      |> Enum.flat_map(fn p -> Enum.map(@places[p] || [], &{p, &1}) end)

    case candidates do
      [] -> :error
      _ -> {:ok, Enum.at(candidates, rng.(length(candidates)) - 1) |> to_placement()}
    end
  end

  defp to_placement({place, room_id}), do: %{place: place, room_id: room_id}

  @doc """
  LPC `npcd.c:568-611` `random_move`：沿房间出口随机走一步，`moved` 记录已走方向，
  满 `MAX_MOVED = 5` 步后按反向折返，避免跑太远；`no_fight` 出口不可走。

  返回 `{:ok, dir, new_moved}`；无可用出口返回 `:error`。
  `exits` 为 `%{dir => dest_room_id}` 或 `%{dir => %{no_fight: bool}}`。
  """
  def random_move(exits, moved \\ [], rng \\ &:rand.uniform/1) do
    dirs = normalize_exits(exits)

    cond do
      dirs == [] ->
        :error

      length(moved) >= @max_moved ->
        dir = reverse_dir(List.last(moved))
        {:ok, dir, List.delete_at(moved, -1)}

      true ->
        case pick_walkable_dir(dirs, rng) do
          nil ->
            :error

          dir ->
            new_moved =
              if moved != [] and reverse_dir(dir) == List.last(moved) do
                List.delete_at(moved, -1)
              else
                moved ++ [dir]
              end

            {:ok, dir, new_moved}
        end
    end
  end

  defp normalize_exits(exits) when is_map(exits) do
    exits
    |> Enum.reject(fn {_dir, dest} ->
      is_map(dest) and Map.get(dest, :no_fight) == true
    end)
    |> Enum.map(fn {dir, _dest} -> to_string(dir) end)
    |> Enum.sort()
  end

  defp normalize_exits(_), do: []

  defp pick_walkable_dir(dirs, rng) do
    n = length(dirs)
    Enum.at(dirs, rng.(n) - 1)
  end

  # LPC `GO_CMD->query_reverse`：EX 出口方向用英文方位名
  @reverse %{
    "north" => "south",
    "south" => "north",
    "east" => "west",
    "west" => "east",
    "up" => "down",
    "down" => "up",
    "n" => "s",
    "s" => "n",
    "e" => "w",
    "w" => "e",
    "northwest" => "southeast",
    "northeast" => "southwest",
    "southwest" => "northeast",
    "southeast" => "northwest",
    "enter" => "out",
    "out" => "enter"
  }

  def reverse_dir(dir) when is_binary(dir), do: Map.get(@reverse, dir, dir)

  def reverse_dir(dir) when is_atom(dir),
    do: Map.get(@reverse, Atom.to_string(dir), Atom.to_string(dir))

  def reverse_dir(_), do: nil

  @doc """
  LPC `killed.c:132-135, 296` / `questd.c:782-787` 目标消失期限（Unix 秒）：
  - `place == "西域"` → 4320 秒（否则 2880 秒）；`random_place` 的近距离分支沿用同值。
  - `place == "很远的地方"` → 1800 秒。
  """
  def dest_time(place, now \\ nil) do
    now = now || System.system_time(:second)

    offset =
      cond do
        place == "西域" -> 4320
        place == "很远的地方" -> 1800
        true -> 2880
      end

    now + offset
  end

  @doc """
  LPC `questd.c:660-680` + `killed.c:13-37, 39-136` + `npcd.c:428-497`：
  按接任务者属性生成动态目标 NPC 的完整规格（`%{id, name, gender, age, place, room_id,
  stats, vitals, apply, shen, quester, born_time, dest_time, silver, ...}`）。

  - `id`：唯一任务目标 id（写入玩家 `quest/id`，供 `find_living` / `QuestTarget` 定位）
  - `name`：`NPC_D->generate_cn_name()` → `NameGenerator.random_name/2`
  - `gender`：`random(5) ? "男性" : "女性"`（4/5 男、1/5 女）
  - `age`：`30 + random(30)`
  - `stats.combat_exp`：接任务者 `combat_exp`（`npcd.c:494`）
  - `str/dex/con/int`：`npcd.c:448-482` 40 点随机分配（10..30）+ `reborn * 2`
  - `stats.skills`/`vitals`：`npcd.c:301-331 init_npc_skill` 由 `combat_exp` 立方根推算技能等级，
    `npcd.c:448-497` + `killed.c:39-136` 派生气血/内力/精力学（含 breakup/animaout/道学加气）
  - `apply`：killed.c 基础 `armor=100, damage=15` + `questd.c:671-676` 按 `level` 加成
  - `shen`：正派 `-combat_exp/2000`、邪派 `+combat_exp/2000`、中立 `0`（`questd.c:686,702,710`）
  - `silver`：`10 + random(20)`（`killed.c:32`）

  `rng`（属性/落位掷骰）、`name_rng`（姓名掷骰）、`name`、`now` 均可注入以便测试钉住结果。
  """
  def build_spec(opts \\ []) do
    opts = Enum.into(opts, %{})
    rng = Map.get(opts, :rng, &:rand.uniform/1)
    now = Map.get(opts, :now) || System.system_time(:second)
    quester = Map.get(opts, :quester, "")
    quest_ob = Map.get(opts, :quest_ob, nil)
    level = Map.get(opts, :level, 0)
    reborn = Map.get(opts, :reborn, 0)
    combat_exp = Map.get(opts, :combat_exp, 0) || 0
    shen_align = Map.get(opts, :shen_align, :neutral)

    placement =
      case Map.get(opts, :placement) do
        nil ->
          case place_npc(allowed_places: allowed_places(combat_exp), rng: rng) do
            {:ok, p} -> p
            :error -> :error
          end

        {:ok, p} ->
          p

        p when is_map(p) ->
          p

        :error ->
          :error
      end

    name_rng = Map.get(opts, :name_rng, &:rand.uniform/1)

    case placement do
      :error ->
        :error

      %{place: place, room_id: room_id} ->
        gender = if rng.(5) == 1, do: "女性", else: "男性"

        name =
          Map.get(opts, :name) ||
            elem(NameGenerator.random_name(gender, name_rng), 0)

        age = 30 + rng.(30) - 1
        {str, dex, con, int} = roll_quadrature_stats(rng, reborn)

        # LPC `npcd.c:301-331 init_npc_skill`：按 combat_exp 立方根推算技能等级，
        # 并把 chinese.c 的基础技能全设为该等级（阶段 A 只落核心战斗技能 + 道学/
        # 太极神功条件技能，门派专属 map_skill / perform 随阶段 C 战斗链再接）。
        skill_lvl = npc_skill_level(combat_exp)
        skills = Map.new(@npc_skills, &{&1, skill_lvl})

        level_delta = level - 1
        force_bonus = div(skill_lvl * level_delta, 15)
        damage_bonus = 5 + level * 7
        armor_bonus = 10 + level * 15

        apply = %{
          "armor" => 100 + armor_bonus,
          "damage" => 15 + damage_bonus,
          "unarmed_damage" => 15 + damage_bonus,
          "attack" => force_bonus,
          "dodge" => force_bonus,
          "parry" => force_bonus
        }

        shen =
          case shen_align do
            :good -> -div(combat_exp, 2000)
            :bad -> div(combat_exp, 2000)
            _ -> 0
          end

        # LPC `npcd.c:448-497` + `killed.c:39-136` 派生的气血/内力/精力学：
        # 与 `set_from_me(ob, who, 100)` 之后被 `killed.c::set_from_me` 覆写的终值一致。
        vitals =
          derive_vitals(%{
            age: age,
            str: str,
            con: con,
            int: int,
            skill_lvl: skill_lvl,
            breakup: skill_lvl >= 300,
            animaout: skill_lvl >= 500
          })

        id = "quest_target_" <> Base.encode16(:crypto.strong_rand_bytes(6), case: :lower)

        %{
          id: id,
          name: name,
          gender: gender,
          age: age,
          place: place,
          room_id: room_id,
          quester: quester,
          quest_ob: quest_ob,
          level: level,
          reborn: reborn,
          combat_exp: combat_exp,
          born_time: now,
          dest_time: dest_time(place, now),
          silver: 10 + rng.(20) - 1,
          shen: shen,
          shen_align: shen_align,
          stats: %Stats{
            str: str,
            dex: dex,
            con: con,
            int: int,
            per: 5 + rng.(25) - 1,
            combat_exp: combat_exp,
            skills: skills,
            jiali: div(skill_lvl, if(combat_exp > 800_000, do: 3, else: 6))
          },
          vitals: vitals,
          apply: apply
        }
    end
  end

  # LPC `npcd.c:313-322 init_npc_skill`：由 combat_exp 立方根推算技能等级。
  defp npc_skill_level(exp) do
    base = trunc(:math.pow(exp * 10, 1 / 3))

    cond do
      exp < 600_000 -> trunc(base * 0.6 + 10)
      exp < 2_000_000 -> trunc(base * (0.6 + exp / 10_000_000))
      true -> trunc(base * 0.8)
    end
  end

  # LPC `npcd.c:448-497 set_from_me` + `killed.c:39-136 set_from_me` 终值。
  defp derive_vitals(%{
         age: age,
         str: str,
         con: con,
         int: int,
         skill_lvl: skill_lvl,
         breakup: breakup,
         animaout: animaout
       }) do
    s = con + str

    magic_points = skill_lvl * 20
    max_jingli = div(magic_points, 30) + int * 30
    max_jingli = if animaout, do: max_jingli + div(max_jingli * 4, 10), else: max_jingli

    max_neili_base = skill_lvl * 15 + con * 15
    max_neili = if breakup, do: max_neili_base + div(max_neili_base * 4, 10), else: max_neili_base

    max_qi = 100 + div((age - 14) * s * 2, 3) + div(max_neili, 4)

    # LPC `killed.c:62-85`：taoism + taiji-shengong 均 > 39 时的加气（阶段 A 两技能同为 skill_lvl）
    max_qi =
      if skill_lvl > 39 do
        x = compress_taiji_skill(skill_lvl)
        max_qi + div((x + 100) * (x + 100), 100)
      else
        max_qi
      end

    max_qi = if breakup, do: max_qi * 2, else: max_qi

    max_jing = 100 + div((age - 14) * s * 2, 3) + div(max_jingli, 4)
    max_jing = if breakup, do: max_jing * 2, else: max_jing
    max_jing = if animaout, do: max_jing * 2, else: max_jing

    %Vitals{
      max_qi: max_qi,
      qi: max_qi,
      max_jing: max_jing,
      jing: max_jing,
      max_jingli: max_jingli,
      jingli: max_jingli,
      max_neili: max_neili,
      neili: max_neili
    }
  end

  # LPC `killed.c:64-72` 的两次封顶压缩（整数除法截断）。
  defp compress_taiji_skill(x) do
    x = if x > 350, do: div(x - 350, 2) + 350, else: x
    if x > 200, do: div(x - 200, 2) + 200, else: x
  end

  # `npcd.c:448-482`：从 (10,10,10,10) 起分配 40 点，单项封顶 30；再 + reborn*2。
  defp roll_quadrature_stats(rng, reborn) do
    {str, int, con, dex} =
      Enum.reduce(1..40, {10, 10, 10, 10}, fn _i, {s, i, c, d} ->
        case rng.(4) do
          1 -> {min(s + 1, 30), i, c, d}
          2 -> {s, min(i + 1, 30), c, d}
          3 -> {s, i, min(c + 1, 30), d}
          _ -> {s, i, c, min(d + 1, 30)}
        end
      end)

    {str + reborn * 2, dex + reborn * 2, con + reborn * 2, int + reborn * 2}
  end

  @doc """
  由 `build_spec/1` 的规格构造 `%Kalevala.Character{}` + `%NonPlayerMeta{}`，
  可直接交给 `Kalevala.World.start_character/2` 启动（与 `room.ex:5858` 同款）。
  `meta.temp["quester"]`、`meta.env[:quest_id]` 对应 LPC `set_temp("quester", ...)`，
  供交付与击杀奖励链核对归属。
  """
  def build_character(spec, zone_id) do
    vitals = Map.get(spec, :vitals) || Vitals.new()
    stats = Map.get(spec, :stats) || Stats.new()
    apply = Map.get(spec, :apply) || %{}

    combat = %Combat{
      jiali: Map.get(stats, :jiali) || 0,
      temp: Map.merge(Combat.new().temp, apply)
    }

    meta = %NonPlayerMeta{
      initial_events: [],
      zone_id: zone_id,
      gender: Map.get(spec, :gender),
      age: Map.get(spec, :age),
      shen_type: shen_align_to_type(Map.get(spec, :shen_align, :neutral)),
      vitals: vitals,
      stats: stats,
      combat: combat,
      combat_config: %Kantele.Character.NPCConfig{
        attitude: "friendly",
        spawn_room_id: Map.get(spec, :room_id)
      },
      temp: %{
        "quester" => Map.get(spec, :quester),
        "quest_ob" => Map.get(spec, :quest_ob),
        "born_time" => Map.get(spec, :born_time),
        "dest_time" => Map.get(spec, :dest_time),
        "place" => Map.get(spec, :place)
      },
      env: %{
        quest_id: Map.get(spec, :id),
        place: Map.get(spec, :place),
        startroom: Map.get(spec, :room_id)
      },
      money: %{"silver" => Map.get(spec, :silver, 0)},
      coins: Map.get(spec, :silver, 0) * 100,
      aliases: [Map.get(spec, :name)]
    }

    %Kalevala.Character{
      brain: %Kalevala.Brain{root: %Kalevala.Brain.NullNode{}},
      id: Map.get(spec, :id),
      name: Map.get(spec, :name),
      room_id: Map.get(spec, :room_id),
      meta: meta,
      inventory: []
    }
  end

  defp shen_align_to_type(:good), do: 1
  defp shen_align_to_type(:bad), do: -1
  defp shen_align_to_type(_), do: 0

  @doc """
  阶段 A 运行时入口：生成并落位一个动态目标 NPC，登记到 `QuestTarget`，
  启动其角色进程（对应 `NPC_D->place_npc` + `NPC_D->random_move`）。

  成功返回 `{:ok, spec}`；无候选落点或角色进程启动失败均返回 `{:error, reason}`，
  且不会有残留的 `QuestTarget` 登记。
  """
  def spawn(opts \\ []) do
    case build_spec(opts) do
      :error ->
        {:error, :no_placement}

      %{id: quest_id, room_id: room_id} = spec ->
        :ok = QuestTarget.register(quest_id, room_id)

        case start_npc(spec, opts) do
          {:ok, _pid} ->
            {:ok, spec}

          {:error, reason} ->
            QuestTarget.unregister(quest_id)
            {:error, reason}
        end
    end
  end

  # 启动角色进程：与 `room.ex:5881 safe_start_character/1` 同款，
  # 需要目标 zone 的 CharacterSupervisor 已运行；未运行则 fail-safe 返回错误。
  defp start_npc(spec, opts) do
    opts = Enum.into(opts, %{})
    zone_id = String.split(spec.room_id, ":", parts: 2) |> hd()

    supervisor =
      Map.get(opts, :supervisor) ||
        GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id))

    case supervisor do
      nil ->
        {:error, :no_supervisor}

      sup when is_pid(sup) ->
        character = build_character(spec, zone_id)

        Kalevala.World.start_character(character,
          supervisor_name: sup,
          communication_module: Kantele.Communication,
          initial_controller: Kantele.Character.SpawnController,
          quit_view: {Kantele.Character.QuitView, "disconnected"}
        )
    end
  rescue
    _ -> {:error, :start_failed}
  catch
    _, _ -> {:error, :start_failed}
  end

  @doc "目标移动后同步 `QuestTarget`（对应 `NPC_D->random_move` 后的落点刷新）。"
  def move(quest_id, room_id) do
    QuestTarget.move(quest_id, room_id)
  end

  @doc "目标消失/任务过期时注销（对应 `destruct(ob)`）。"
  def despawn(quest_id) when is_binary(quest_id) do
    QuestTarget.unregister(quest_id)
  end

  def despawn(_), do: :ok
end
