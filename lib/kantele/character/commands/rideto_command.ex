defmodule Kantele.Character.RidetoCommand do
  @moduledoc """
  骑乘传送命令：`rideto <地点>`

  对应 LPC cmds/usr/rideto.c。
  利用坐骑到达某个地点，需要骑马且满足各种状态条件。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.Character.Carry
  alias Kantele.Character.Family
  alias Kantele.Character.Records
  alias Kantele.Combat.Skill
  alias Kantele.Admin.Prison
  alias Kantele.Util.TreeMap
  alias Kantele.World.Room
  alias Kantele.World.VirtualMaze
  alias Kantele.World.FingerD
  alias Kantele.World.QuestTarget
  alias Kantele.World.ZoneCache

  @places %{
    "baituo" => "baituo:guangchang",
    "beijing" => "beijing:tiananmen",
    "changan" => "changan:bridge2",
    "chengdu" => "chengdu:guangchang",
    "dali" => "dali:center",
    "emei" => "emei:huayanding",
    "foshan" => "foshan:street3",
    "fuzhou" => "fuzhou:dongjiekou",
    "gc" => "city:guangchang",
    "guanwai" => "guanwai:jishi",
    "guiyun" => "guiyun:taihu",
    "gumu" => "gumu:mumen",
    "hangzhou" => "hangzhou:road10",
    "heimuya" => "heimuya:shimen",
    "hengyang" => "hengyang:hengyang",
    "huashan" => "huashan:shaluo",
    "jiaxing" => "quanzhou:jiaxing",
    "jingzhou" => "jingzhou:guangchang",
    "kaifeng" => "kaifeng:zhuque",
    "kunlun" => "kunlun:klshanlu",
    "kunming" => "kunming:jinrilou",
    "lanzhou" => "lanzhou:guangchang",
    "lingjiu" => "lingjiu:jian",
    "lingzhou" => "lingzhou:center",
    "luoyang" => "luoyang:center",
    "mingjiao" => "mingjiao:shanjiao",
    "murong" => "yanziwu:hupan",
    "nanhai" => "xiakedao:haibin",
    "nanyang" => "shaolin:nanyang",
    "quanzhen" => "quanzhen:damen",
    "quanzhou" => "quanzhou:zhongxin",
    "shaolin" => "shaolin:shanmen",
    "suzhou" => "suzhou:canlangting",
    "taishan" => "taishan:taishanjiao",
    "taohua" => "taohua:haitan",
    "wudang" => "wudang:jiejianyan",
    "wugong" => "quanzhen:zhongxin",
    "xiangyang" => "xiangyang:guangchang",
    "xiaoyao" => "xiaoyao:xiaodao4",
    "xingxiu" => "xiyu:xxh1",
    "xuedao" => "xuedao:wangyougu",
    "xueshan" => "xuedao:nroad4",
    "yangzhou" => "city:guangchang",
    "yanziwu" => "yanziwu:bozhou",
    "yongdeng" => "huanghe:yongdeng",
    "zhongnan" => "quanzhen:shanjiao",
    "zhongzhou" => "zhongzhou:shizhongxin",
    "hengshan" => "hengyang:nantian",
    "jueqing" => "jueqing:shanjiao",
    "tiezhang" => "tiezhang:shanjiao"
  }

  # LPC cmds/usr/rideto.c:144-228：`rideto family` 门派 → 任务使房间映射。
  # 旁注：LPC 中「古墓派」「绝情谷」按 master_name 分支，单独在 family_room/2 处理。
  @family_rooms %{
    "少林派" => "shaolin:fzlou2",
    "慕容世家" => "yanziwu:canheju",
    "欧阳世家" => "baituo:dating",
    "玄冥谷" => "xuanminggu:xuanmingfeng",
    "昆仑派" => "kunlun:tieqinju",
    "逍遥派" => "xiaoyao:qingcaop",
    "八卦门" => "beijing:zhengting",
    "星宿派" => "xiyu:riyuedong",
    "大轮寺" => "xueshan:neidian",
    "五毒教" => "wudu:huating1",
    "桃花岛" => "taohua:dating",
    "血刀门" => "xuedao:shandong3",
    "铁掌帮" => "tiezhang:wztang",
    "武当派" => "wudang:xiaoyuan",
    "梅庄" => "meizhuang:houting",
    "关外胡家" => "guanwai:xiaowu",
    "全真教" => "quanzhen:shiweishi",
    "中原苗家" => "zhongzhou:miaojia_houting",
    "红花会" => "kaifeng:hh_zhengting",
    "灵鹫宫" => "lingjiu:dating",
    "华山派" => "huashan:qunxianguan",
    "段氏皇族" => "dali:neitang",
    "丐帮" => "gaibang:undertre",
    "衡山派" => "hengyang:zhurongfeng",
    "日月神教" => "quanzhou:chating",
    "明教" => "mingjiao:dadian",
    "峨嵋派" => "emei:hcahoudian",
    "嵩山派" => "songshan:fengchantai"
  }

  @family_exp_gate 800_000
  @incense_item_id "clone_lib:yinzongxiang"

  def run(conn, %{"place" => place}) do
    character = conn.character

    cond do
      # LPC cmds/usr/rideto.c:79：over_encumbranced → "你的负荷过重，动弹不得。"
      is_over_encumbered?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你的负荷过重，动弹不得。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:82-83：query_encumbrance() < 0 → "你的负荷出现故障，动弹不得。"
      encumbrance_fault?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你的负荷出现故障，动弹不得。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:85-86：query_temp("sleeped") → "你现在正躺着呢。"
      sleeped?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你现在正躺着呢。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:88：is_in_prison() → "你正在坐牢呢，你想干什么？！"
      prisoned?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你正在坐牢呢，你想干什么？！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:91-92：is_fighting() → "你现在正在战斗！"
      is_fighting?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你现在正在战斗！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:94-95：is_busy() || query("doing") → "你的动作还没有完成，不能移动。"
      is_busy?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你的动作还没有完成，不能移动。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:97-98：!objectp(query_temp("is_riding")) → "你还没有坐骑！"
      !has_riding?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你还没有坐骑！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:100-101：!present(riding->query("id"), me) → "你的坐骑不在你身边！"
      riding_not_here?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你的坐骑不在你身边！\n"})
        |> prompt(CommandView, "prompt", %{})

      is_ghost?(character) ->
        conn
        |> render(CommandView, "text", %{text: "等你还了阳再说吧。\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:111：environment(me)->query("outdoors") == "gaochang"
      gaochang_outdoors?(character.room_id) ->
        conn
        |> render(CommandView, "text", %{text: "你发现在这里坐骑好象不听你的指挥！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:114-115：no_ride || maze
      no_ride_room?(character.room_id) ->
        conn
        |> render(CommandView, "text", %{text: "你发现这里有点古怪，你的坐骑好象不听你的指挥！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:118：query_condition("killer")
      killered?(conn, character) ->
        conn
        |> render(CommandView, "text", %{text: "你有命案在身呢，你想肆无忌惮的在官道上溜达？！\n"})
        |> prompt(CommandView, "prompt", %{})

      # LPC cmds/usr/rideto.c:104-105（LPC 原文被 /* */ 注释，EX 侧保留）：present("letter", me) → "密函"
      carrying_letter?(character) ->
        conn
        |> render(CommandView, "text", %{text: "你身上带着密函！\n"})
        |> prompt(CommandView, "prompt", %{})

      true ->
        case resolve_place(conn, character, place) do
          {:ok, room_id} ->
            do_rideto(conn, character, room_short_or(room_id, place), room_id)

          # `rideto npc` 命中目标：先播引踪香燃烧文案并消耗香，再骑乘传送
          {:npc, room_id, effect_text} ->
            conn
            |> render(CommandView, "text", %{text: effect_text})
            |> consume_incense()
            |> do_rideto(character, room_short_or(room_id, "任务目标所在之处"), room_id)

          {:error, msg} ->
            conn
            |> render(CommandView, "text", %{text: msg})
            |> prompt(CommandView, "prompt", %{})
        end
    end
  end

  def run(conn, %{}) do
    list_places(conn)
  end

  defp is_over_encumbered?(character) do
    carry_weight = character.attributes["carry_weight"] || 0
    max_carry = character.attributes["max_carry"] || 100
    carry_weight > max_carry
  end

  defp is_busy?(character) do
    combat = character.meta.combat
    (combat && combat.busy && combat.busy > 0) || character.attributes["doing"]
  end

  defp is_fighting?(character) do
    combat = character.meta.combat
    combat && combat.enemies != []
  end

  defp is_ghost?(character) do
    character.attributes["ghost"] == true
  end

  defp has_riding?(character) do
    Map.get(character.meta, :riding) != nil
  end

  defp prisoned?(character) do
    name = Map.get(character, :name) || Map.get(character.meta, :name)
    is_binary(name) and Prison.in_prison?(name)
  end

  # LPC `me->query_condition("killer")`：EX 侧 killer 条件由 ConditionEvent
  # 挂在 session.conditions（见 beijing_reward.ex killer_condition?/1），
  # 通缉名单另由 FingerD 维护；两处任一命中即视为「有命案在身」。
  defp killered?(conn, character) do
    conds = get_session(conn, "conditions")
    in_session? = is_map(conds) and Map.has_key?(conds, "killer")

    name = Map.get(character, :name) || Map.get(character.meta, :name)
    in_wanted? = is_binary(name) and name in FingerD.wanted_killer_names()

    in_session? or in_wanted?
  end

  defp carrying_letter?(character) do
    Carry.find(character, "letter") != nil
  end

  # LPC cmds/usr/rideto.c:82-83：query_encumbrance() < 0 → "你的负荷出现故障，动弹不得。"
  defp encumbrance_fault?(character) do
    carry_weight = character.attributes["carry_weight"] || 0
    carry_weight < 0
  end

  # LPC cmds/usr/rideto.c:85-86：query_temp("sleeped") → "你现在正躺着呢。"
  defp sleeped?(character) do
    Map.get(character.meta.temp, "sleeped") == true
  end

  # LPC cmds/usr/rideto.c:100-101：!present(riding->query("id"), me) → "你的坐骑不在你身边！"
  defp riding_not_here?(character) do
    case Map.get(character.meta, :riding) do
      %{instance_id: instance_id} when is_binary(instance_id) ->
        Carry.find(character, instance_id) == nil

      _ ->
        false
    end
  end

  defp gaochang_outdoors?(room_id) when is_binary(room_id) do
    zone_id = room_id |> String.split(":", parts: 2) |> hd()
    zone_id == "gaochang" and Room.flag?(room_id, "outdoors")
  end

  defp gaochang_outdoors?(_), do: false

  # `no_ride` 是房间 flag（UCL `flags = ["no_ride"]`），`maze` 同理；
  # VRM 虚拟迷宫房间本身没有 `maze` flag（LPC 也只设 `maze_room`），
  # 所以额外认 `VirtualMaze.room_id?/1`。
  defp no_ride_room?(room_id) do
    VirtualMaze.room_id?(room_id) or Room.flag?(room_id, "no_ride") or
      Room.flag?(room_id, "maze")
  end

  # LPC cmds/usr/rideto.c:121-241：普通地点 / home / family / npc 目标解析。
  defp resolve_place(conn, character, place) do
    case Map.fetch(@places, place) do
      {:ok, room_id} -> {:ok, room_id}
      :error -> resolve_special_place(conn, character, place)
    end
  end

  # LPC cmds/usr/rideto.c:124-129：me->query("private_room/position")
  # EX 无私人房间系统，该值恒为 nil → 恒提示「你还没有住房呢！」，与 LPC 无房玩家等价。
  defp resolve_special_place(_conn, _character, "home"), do: {:error, "你还没有住房呢！\n"}

  # LPC cmds/usr/rideto.c:133-231：rideto family 门派任务使直达
  defp resolve_special_place(_conn, character, "family") do
    family = Map.get(character.meta, :family)
    family_name = family && Family.name(family)

    cond do
      is_nil(family_name) ->
        {:error, "你还没有门派，不能使用 rideto family 指令！\n"}

      combat_exp(character) < @family_exp_gate and not Skill.reborn?(character) ->
        {:error, "以你现在的经验还不够使用 rideto family 指令。\n"}

      true ->
        master_name = Map.get(family, :master_name) || Map.get(family, "master_name")

        case family_room(family_name, master_name) do
          nil -> {:error, "你所在的门派无法使用 rideto family 直达任务使功能。\n"}
          room_id -> {:ok, room_id}
        end
    end
  end

  # LPC cmds/usr/rideto.c:232-239 + clone/misc/yinzongxiang.c::find_room()
  # 1) present("yinzong xiang", me) 门控 → "缺少神魂引踪香，你无法追踪任务目标。"
  # 2) find_room()：quest["id"] 缺失 → "你没有任务在身，折腾个啥。"
  #    find_living(quest["id"]) 失败 → "你的任务目标早就无影无踪了，还是想想其它办法吧。"
  #    两者 find_room 都返回 0，rideto.c:243 `if (!room)` 再补一句
  #    "你的坐骑变得迷茫起来，不知道要去哪儿...。"
  # 3) 命中 → 引踪香燃烧文案 + destruct(香) + 返回 environment(npc)
  defp resolve_special_place(_conn, character, "npc") do
    if not has_incense?(character) do
      {:error, "缺少神魂引踪香，你无法追踪任务目标。\n"}
    else
      lost_text = "你的坐骑变得迷茫起来，不知道要去哪儿...。\n"

      case quest_target_id(character) do
        nil ->
          {:error, "你没有任务在身，折腾个啥。\n" <> lost_text}

        quest_id ->
          case QuestTarget.find_room(quest_id) do
            :error ->
              {:error, "你的任务目标早就无影无踪了，还是想想其它办法吧。\n" <> lost_text}

            {:ok, room_id} ->
              {:npc, room_id, incense_effect_text()}
          end
      end
    end
  end

  defp resolve_special_place(_conn, _character, _), do: {:error, "这个地方无法乘坐骑去。\n"}

  defp combat_exp(character) do
    stats = Map.get(character.meta, :stats)
    (stats && Map.get(stats, :combat_exp)) || 0
  end

  defp has_incense?(character) do
    Enum.any?(character.inventory || [], &(Map.get(&1, :item_id) == @incense_item_id))
  end

  # LPC `me->query("quest")["id"]`（等价于 `set("quest/id", npc_id)`）：
  # 存于 meta.env 这一 LPC set() 属性仓库，Records.save 落盘、重登恢复。
  defp quest_target_id(character) do
    env = Map.get(character.meta, :env, %{}) || %{}

    case TreeMap.query(env, [:quest, :id]) do
      id when is_binary(id) and id != "" -> id
      _ -> nil
    end
  end

  # LPC clone/misc/yinzongxiang.c:49-52 引踪香燃烧的视觉/提示文案（剥 ANSI 色码）。
  defp incense_effect_text do
    "你手中掐诀，一缕真元注入神魂引踪香中！\n" <>
      "线香顶端突然亮起一点银光，香烟袅袅升起，在空中形成奇异的纹路...\n" <>
      "借助师门任务的因果之力和引踪香中的神魂之力，你与目标之间建立了一丝微妙的联系！\n" <>
      "神魂引踪香燃烧殆尽，化作一缕青烟，缓缓消散在天地间。\n"
  end

  # LPC clone/misc/yinzongxiang.c:56 `destruct(this_object())`：消耗背包中的引踪香实例。
  defp consume_incense(conn) do
    character = conn.private.update_character || conn.character
    inventory = character.inventory || []

    remaining = Enum.reject(inventory, fn inst -> Map.get(inst, :item_id) == @incense_item_id end)

    if length(remaining) == length(inventory) do
      conn
    else
      new_character = %{character | inventory: remaining}
      Records.save(new_character)
      put_character(conn, new_character)
    end
  end

  # LPC cmds/usr/rideto.c:144-228（含古墓派、绝情谷的 master_name 分支）
  defp family_room("古墓派", master_name) do
    if master_name == "李莫愁", do: "gumu:liangong3", else: "gumu:mishi8"
  end

  defp family_room("绝情谷", master_name) do
    if master_name == "裘千尺", do: "jueqing:undertan", else: "jueqing:zizhuxuan"
  end

  defp family_room(family_name, _master_name), do: Map.get(@family_rooms, family_name)

  # 目标房间中文名：LPC 用 room->query("short")，EX 从 ZoneCache 的 room.name 取，
  # 取不到（房间未加载 / 测试环境）时回退到 place 参数。
  defp room_short_or(room_id, fallback) when is_binary(room_id) do
    zone_id = room_id |> String.split(":", parts: 2) |> hd()

    with {:ok, zone} <- ZoneCache.get(zone_id),
         %{} = room <- Enum.find(Map.get(zone, :rooms, []), &(&1.id == room_id)),
         name when is_binary(name) and name != "" <- Map.get(room, :name) do
      name
    else
      _ -> fallback
    end
  rescue
    _ -> fallback
  end

  # LPC cmds/usr/rideto.c:246-255：离开/到达的房间 vision 广播 + 到达提示 + 传送
  defp do_rideto(conn, character, place, room_id) do
    name = Map.get(character, :name) || "某人"
    riding_name = riding_name(character)
    from_room_id = (conn.private.update_character || conn.character).room_id

    conn
    |> publish_message(
      "rooms:#{from_room_id}",
      "#{name}骑着「#{riding_name}」匆匆忙忙地离开了。\n",
      [type: "vision", meta: %{exclude_actor: true}],
      &publish_error/2
    )
    |> render(CommandView, "text", %{text: "你一路马不停蹄，风尘仆仆的赶到了#{place}。\n"})
    |> Teleport.teleport(room_id)
    |> publish_message(
      "rooms:#{room_id}",
      "#{name}骑着「#{riding_name}」一路疾驰而来。\n",
      [type: "vision", meta: %{exclude_actor: true}],
      &publish_error/2
    )
    |> assign(:prompt, false)
  end

  defp riding_name(character) do
    case Map.get(character.meta, :riding) do
      %{name: name} when is_binary(name) and name != "" -> name
      _ -> "坐骑"
    end
  end

  defp publish_error(conn, _error), do: conn

  defp list_places(conn) do
    places_text = """
    利用坐骑到达某个地点。目前可以利用坐骑去的地方有：
    baituo   : 白驼山        beijing  : 北  京        changan  : 长  安
    chengdu  : 成  都        dali     : 大  理        emei     : 峨眉山
    foshan   : 佛  山        fuzhou   : 福  州        guanwai  : 关  外
    guiyun   : 归云庄        gumu     : 古  墓        hangzhou : 杭  州
    heimuya  : 黑木崖        hengyang : 衡  阳        huashan  : 华  山
    jiaxing  : 嘉  兴        jingzhou : 荆  州        kaifeng  : 开  封
    kunlun   : 昆仑山        kunming  : 昆  明        lanzhou  : 兰  州
    lingjiu  : 灵鹫宫        lingzhou : 灵  州        luoyang  : 洛  阳
    mingjiao : 光明顶        murong   : 慕  容        nanhai   : 南  海
    nanyang  : 南  阳        quanzhen : 全真教        quanzhou : 泉  州
    suzhou   : 苏  州        taishan  : 泰  山        wudang   : 武当山
    wugong   : 武功镇        xiangyang: 襄  阳        xiaoyao  : 逍遥林
    xingxiu  : 星宿海        xuedao   : 血刀门        xueshan  : 雪  山
    yangzhou : 扬  州        yanziwu  : 燕子坞        yongdeng : 永  登
    zhongnan : 终南山        zhongzhou: 中  州        hengshan : 衡  山
    jueqing  : 绝情谷        tiezhang : 铁掌山        taohua   : 桃花岛
    home     : 住  房        family   : 任务使

    注：rideto family 可直达门派任务使，只限有门派的人使用，且exp需达到80万。
        rideto npc 可以直达任务目标位置，需消耗神魂引踪香。
    """

    conn
    |> render(CommandView, "text", %{text: places_text})
    |> prompt(CommandView, "prompt", %{})
  end
end
