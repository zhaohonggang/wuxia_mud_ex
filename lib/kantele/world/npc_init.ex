defmodule Kantele.World.NpcInit do
  @moduledoc """
  逐 NPC 的 `init()` 反应派发（LPC `kungfu/class/ultra/*.c` 与
  `kungfu/class/xingxiu/ding.c:122-136` 的 `init()`）。

  运行时由 `Kantele.Character.Events.MoveEvent.notice/2` 在玩家进屋时调用：
  房间内每个 NPC 都会收到 LPC 的 `init()`。

  ## 大宗师（ultra）

  1. 无条件 `me->delete_temp("want_opinion")`：清掉玩家此前请求评价留下的意图
     （ex 侧为全部 `want_opinion/<key>` 键），经 `ultra/init` 事件投到玩家进程；
  2. `if (ultrap(me))` 时按各自逐字文案 `message_vision(...)`：
     独孤求败/黄裳微笑点头、霍山皱眉冷哼、葵花太监扫一眼冷笑。

  `ultrap/1` 在 LPC 是 `query("opinion/ultra")`（`adm/single/simul_efun/user.c:8`），
  不是 exp 阈值，因此这里读 `meta.env["opinion/ultra"]`，与
  `Kantele.NPC.Ultra.check_ultra/2` 写入的键一致。

  ## 丁春秋持鼎追杀（#816）

  LPC `ding.c:122-130`：`living(this_object()) && present("shenmu wangding", me)`
  时 `say` + `kill_ob(me)` 并 `return`（不落 `flatter`）；否则才
  `add_action("do_flatter", "flatter")`。ex 的 `flatter` 动词是静态注册，
  持鼎时由 `Kantele.World.NpcActions.XingxiuFlatter` 自己按同一条件拒绝，
  这里的 `init` 负责台词与双向 `combat/start`。

  文案取自 NPC 的 `meta.ultra.msgs["init"]`（UCL 原样存放，无硬编码）；
  返回 `{:vision, text}` 交给 `MoveEvent` 广播，`:skip` 表示无额外反应。
  """

  alias Kalevala.Event
  alias Kantele.Character.BeastTaming
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.DaoguoRepair
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  import Kalevala.Character.Conn

  @ding_names ["丁春秋", "xingxiu_ding", "ding chunqiu", "ding"]

  # #17 register 区 NPC init()（陆天抒/李自成/韦小宝/花铁干/水笙/地藏王）
  @register_names ["陆天抒", "李自成", "韦小宝", "花铁干", "水笙", "地藏王"]

  # #13 皇宫侍卫（d/huanggong/npc/shiwei.c, shiwei2.c）：
  # init() 两条独立 if 分支（非 if/else）：
  #   1. interactive(ob) && query_condition("killer") → remove_call_out("kill_ob"); call_out("kill_ob", 1, ob)
  #   2. interactive(ob) && !is_fighting() && random(10)==1 → shout + remove_call_out("kill_ob"); call_out("kill_ob", 1, ob)
  # ex 侧：条件读 session.conditions（get_session），杀手立即 CallOut 杀；非杀手 10% 概率大喝 + CallOut 杀。
  @shiwei_names ["侍卫", "shiwei", "shiwei2", "shi wei", "shi", "wei"]
  @shiwei_kill_msg "\n侍卫忽然对{name}大喝一声：何方刁民，竟敢在此撒野！看刀！\n"
  @ding_kill_msg "丁春秋说道：好家伙，原来你偷了我的神木王鼎！受死吧！\n"

  # #924 司徒焚（kungfu/class/tiezhang/fen.c:133-174）：
  # 非本帮玩家进屋按 temp/warned、temp/stay 两级计数警告，第三次越界后
  # call_out("hiting_ob", 1, ob) 开战。Fen 的 hiting_ob 尾部还有
  # call_out("moving_ob", 1, ob)，但 fen.c 全文没有 moving_ob 定义（同目录
  # d/tiezhang/npc/dizi{,1}.c 才有），因此这里只保留同名的空回调，不发明
  # LPC 不存在的驱逐语义。
  @fen_names ["司徒焚", "tiezhang_fen", "situ fen", "situ"]
  @fen_mark "绝情谷--铁掌帮"
  @fen_pending_temp "tiezhang_fen/hiting_pending"
  @fen_warn_text "司徒焚说道：站住！你不是铁掌帮弟子，不能在此久留！\n" <>
                   "司徒焚说道：你还是速速离开此地吧，不然我可要对你不客气了！！\n"
  @fen_attack_text "司徒焚说道：你活得不耐烦了，竟敢到铁掌帮来撒野！\n"

  # #33 雪山守寺僧兵（d/xueshan/npc/seng-bing1.c::init）：
  # 非大轮寺玩家进入无 no_fight 的房间，按 temp/warned、temp/stay < 30 两级
  # 警告，第三次越界后 call_out("kill_ob", 1, ob) 开战。
  @seng_bing_names ["守寺僧兵", "seng bing", "seng", "bing"]
  @seng_bing_warn_text "{npc}说道：你是谁？怎么闯入大轮寺来了！\n" <>
                         "{npc}说道：快给我速速离开，下次再看到你决不轻饶。\n"
  @seng_bing_stay_text "{npc}说道：喂，叫你离开，你怎么还呆在这里？\n"
  @seng_bing_kill_text "{npc}说道：天堂有路你不走，地狱无门你闯进来，死吧！\n"

  # #51 铁掌帮目录下的两具明教弟子（d/tiezhang/npc/dizi.c / dizi1.c）：
  # 原版把明教光明顶守卫代码复制到了 tiezhang/npc 下，两 NPC 均未被任何房间
  # 摆放（孤儿定义）。init() 对「非明教、无令、无 no_fight」的玩家两级警告，
  # 越界后 call_out hiting_ob（set_leader + 双向开战）再 call_out moving_ob。
  # 忠实保留：moving_ob 里 LPC 写了 `ob = this_player();`（call_out 上下文
  # this_player() 为 0），所以 `!living(ob)` 恒真，只会随机说一句并结束；
  # 不擅自改成「押去 jianyu」。
  @dizi_warn_text "{npc}说道：你是谁？  怎么闯到光明顶里来了？！\n" <>
                    "{npc}说道：快给我速速离开，下次看到决不轻饶！\n"
  @dizi_kill_text "{npc}说道：大胆狂徒，竟敢闯到明教来撒野！！！\n"
  @dizi_moving_lines [
    "哼，看你以后还敢不敢乱闯光明顶！！！",
    "交给冷大人处理吧，关他一年半月的。"
  ]

  @zhuangyu_names ["庄允城", "zhuangyu", "zhuang yuncheng", "zhuang", "yuncheng"]
  @zhuangyu_greeting "庄允城哈哈笑道：终于有人来救我了！\n" <>
                       "这位{respect}，鳌府的宝贝可不少啊，你要有什么不明白的，尽管问我吧。\n"

  @doc "玩家进屋时触发 NPC 的 init()；返回 `{:vision, 文案}` 或 `:skip`。"
  def init(npc, player, conn) do
    cond do
      register_init?(npc) ->
        Kantele.World.NpcInit.Register.init(npc, player)

      daoguo_mu_ren_init?(npc) ->
        trigger_daoguo_repair_init(npc)

      tiezhang_fen_init?(npc, player) ->
        trigger_tiezhang_fen_init(npc, player)

      seng_bing1_init?(npc, player) ->
        trigger_seng_bing1_init(npc, player)

      dizi_init?(npc, player) ->
        trigger_dizi_init(npc, player)

      ding_swmuding_kill?(npc, player) ->
        trigger_ding_kill(npc, player)
        :skip

      baituo_init?(npc, player) ->
        Kantele.World.NpcInit.Baituo.init(npc, player, conn)

      wanjiegu_init?(npc, player) ->
        Kantele.World.NpcInit.Wanjiegu.init(npc, player, conn)

      xiyu_init?(npc, player) ->
        Kantele.World.NpcInit.Xiyu.init(npc, player, conn)

      Kantele.World.NpcInit.Hengyang.xiaoer?(npc) ->
        Kantele.World.NpcInit.Hengyang.init(npc, player, conn)

      Kantele.World.NpcInit.Mingjiao.fighting_npc?(npc) or
          Kantele.World.NpcInit.Mingjiao.wushi?(npc) ->
        Kantele.World.NpcInit.Mingjiao.init(npc, player, conn)

      snake_init?(npc, player) ->
        trigger_snake_init(npc, player)
        :skip

      zhuangyu_init?(npc, player) ->
        trigger_zhuangyu_init(npc, player)

      liu_zhengfeng_init?(npc, player) ->
        trigger_liu_zhengfeng_init(npc, player)

      shiwei_init?(npc, player) ->
        trigger_shiwei_init(npc, player, conn)

      Map.get(npc, :id) == "shaolin:da_shou" ->
        Kantele.World.NpcInit.Shaolin.init(npc, player, conn)

      taishan_init?(npc, player) ->
        Kantele.World.NpcInit.Taishan.init(npc, player, conn)

      quanzhen_init?(npc, player) ->
        Kantele.World.NpcInit.Quanzhen.init(npc, player, conn)

      dali_init?(npc, player) ->
        Kantele.World.NpcInit.Quanzhen.init(npc, player, conn)

      # #63 屠龙万安寺蒙古官兵 / 千夫长（killer 条件开战）
      tulong_bing_init?(npc, player) ->
        Kantele.World.NpcInit.Quanzhen.init(npc, player, conn)

      true ->
        case ultra_init(npc, player) do
          text when is_binary(text) and text != "" -> {:vision, text}
          _ -> :skip
        end
    end
  end

  # 兼容旧调用（refactor 25c6870c 将 init 改为 init/3，部分测试仍沿用 init/2）。
  # 仅供 conn-free 路径（daoguo 修复、ding 追杀、liu 招募等）使用；生产一律走 init/3。
  def init(npc, player), do: init(npc, player, nil)

  defp register_init?(%{name: name}) when is_binary(name), do: name in @register_names
  defp register_init?(_), do: false

  # ---- #52 白驼山山贼/灵蛇/毒蛇 init()：各自专用开战条件 ----
  defp baituo_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["baituo:shanzei2", "baituo:lingshe", "baituo:snake"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # ---- #53 万劫谷钟万仇 / 钟灵 init() ----
  defp wanjiegu_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["wanjiegu:zhong", "wanjiegu:zhongling"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # #54 西域官兵（killer 条件开战）与采花子（进屋重置 marks/花）。
  defp xiyu_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["xiyu:bing", "xiyu:caihua"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # #57 全真官兵 / 武将（killer 条件开战）。
  defp quanzhen_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["quanzhen:bing", "quanzhen:wujiang"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # #63 屠龙蒙古官兵 / 千夫长（d/tulong/yitian/npc/bing1.c、bing2.c::init）
  defp tulong_bing_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["tulong:bing1", "tulong:bing2"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # ---- #58 大理士兵 / 武将 / 乌夷老祭司 init()：与全真 killer init 同构 ----
  defp dali_init?(npc, player) do
    is_map(npc) and
      Map.get(npc, :id) in ["dali:bing", "dali:jiang", "dali:laojisi"] and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  # ---- inherit/char/snake.c init()：无雄黄且蛇毒奇巧 < 100 的玩家自动开战 ----
  #
  # LPC 的 `call_out("kill_ob", 0, me)` 投回蛇自己；走 CallOut + SnakeInit
  # 让双向 combat/start 从蛇进程发出。NpcInit 本身在玩家进程侧，不能直接
  # 替蛇发事件。
  defp snake_init?(npc, player) do
    Kantele.World.SnakeInit.snake?(npc) and
      is_map(player) and
      is_binary(Map.get(player, :id)) and
      String.starts_with?(Map.get(player, :id), "player:")
  end

  defp trigger_snake_init(npc, player) do
    _ = Kantele.World.SnakeInit.schedule(npc, player)
    :ok
  end

  # ---- #1492 道果 init()：同房间有木人则排 repairing_1 ----

  # LPC dao-guo.c:79-91：`if (objectp(ob = present("mu ren", environment())))`
  # 不检查玩家门派/身份；只在道果自己收到玩家进屋 notice 时判定。
  defp daoguo_mu_ren_init?(npc) do
    is_map(npc) and DaoguoRepair.daoguo?(npc) and
      DaoguoRepair.mu_ren_in_room(Map.get(npc, :room_id)) != nil
  end

  defp trigger_daoguo_repair_init(npc) do
    mu_ren = DaoguoRepair.mu_ren_in_room(Map.get(npc, :room_id))
    _ = DaoguoRepair.start(npc, mu_ren)
    :skip
  end

  # ---- #924 司徒焚 init() 守卫警告 / 开战 ----

  defp tiezhang_fen_init?(npc, player) do
    is_map(npc) and is_map(player) and tiezhang_fen?(npc) and
      not no_fight?(player, npc) and not RoomHelpers.carries?(player, "tiezhang ling") and
      not fen_marked?(player) and family_name(player) != "铁掌帮"
  end

  defp tiezhang_fen?(%{name: name}) when is_binary(name), do: name in @fen_names

  defp tiezhang_fen?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @fen_names))
  end

  defp tiezhang_fen?(_), do: false

  defp fen_marked?(%{meta: %PlayerMeta{} = meta}) do
    truthy?(PlayerMeta.mark(meta, @fen_mark))
  end

  defp fen_marked?(_), do: false

  defp family_name(%{meta: meta}) when is_map(meta) do
    family = Map.get(meta, :family) || Map.get(meta, "family") || %{}

    if is_map(family) do
      Map.get(family, :family_name) || Map.get(family, "family_name") ||
        Map.get(family, :name) || Map.get(family, "name")
    end
  end

  defp family_name(_), do: nil

  defp no_fight?(player, npc) do
    room_id = Map.get(player, :room_id) || Map.get(npc, :room_id)
    truthy?(Room.get_state_by_id(room_id, "no_fight"))
  end

  defp trigger_tiezhang_fen_init(npc, player) do
    warned = temp_int(player, "warned")
    stay = temp_int(player, "stay")

    cond do
      warned < 3 ->
        notify_temp(player, [{:set_temp, "warned", warned + 1}])
        {:vision, @fen_warn_text}

      stay < 3 ->
        notify_temp(player, [{:set_temp, "stay", stay + 1}])
        :skip

      true ->
        # LPC 每次越界都先 play 台词，再 remove_call_out + call_out(hiting_ob,1)。
        # pending 只用于等价 remove_call_out 的「同时只有一记定时器」，不改玩法。
        notify_temp(player, [{:set_temp, @fen_pending_temp, true}])
        schedule_fen_hiting(npc, player)
        {:vision, @fen_attack_text}
    end
  end

  defp temp_int(%{meta: meta}, key) when is_map(meta) do
    case Map.get(meta, :temp) || Map.get(meta, "temp") || %{} do
      temp when is_map(temp) ->
        case Map.get(temp, key) || Map.get(temp, String.to_atom(key)) do
          value when is_integer(value) -> value
          _ -> 0
        end

      _ ->
        0
    end
  end

  defp temp_int(_, _), do: 0

  # NPC 进程不能直接改玩家 meta；复用 trap/effect 的 set_temp/delete_temp 通道
  # （Kantele.Character.TrapEvent 已注册在第一 router）。
  defp notify_temp(%{pid: pid}, effects) when is_pid(pid) do
    send(pid, %Event{from_pid: self(), topic: "trap/effect", data: %{effects: effects}})
    :ok
  end

  defp notify_temp(_, _), do: :ok

  @doc "LPC `dizi.c` / `dizi1.c` 的 `call_out(\"hiting_ob\", 1, ob)`：双向开战并接 moving_ob。"
  def hiting_ob(conn, player_ref) do
    npc = conn.character
    NpcAttack.kill_ob(npc, player_ref)
    CallOut.schedule(npc, __MODULE__, :moving_ob, 1, [player_ref])
    conn
  end

  @doc """
  LPC `dizi.c` / `dizi1.c` 的 `moving_ob`：原版 `ob = this_player()` 在 call_out
  上下文取到 0，`!living(ob)` 恒真，只会随机 say/nod 一句，不移动玩家。
  """
  def moving_ob(conn, _player_ref) do
    npc = conn.character
    room_id = Map.get(npc, :room_id)

    if is_binary(room_id) and room_id != "" do
      case :rand.uniform(3) - 1 do
        0 ->
          Room.tell_room(%Room{id: room_id}, "#{npc.name}说道：#{Enum.at(@dizi_moving_lines, 0)}\n")

        1 ->
          Room.tell_room(%Room{id: room_id}, "#{npc.name}说道：#{Enum.at(@dizi_moving_lines, 1)}\n")

        _ ->
          Room.tell_room(%Room{id: room_id}, "#{npc.name}点了点头。\n")
      end
    end

    conn
  end

  # ---- #51 铁掌帮目录下明教弟子 dizi/dizi1 init() 警告 / 开战 ----

  defp dizi_init?(npc, player) do
    is_map(npc) and is_map(player) and dizi?(npc) and interactive_player?(player) and
      not no_fight?(player, npc) and
      not dizi_has_ling?(npc, player) and
      dizi_outsider?(player)
  end

  defp dizi?(%{name: name}) when is_binary(name), do: dizi_role(name) != nil
  defp dizi?(_), do: false

  defp dizi_role("厚土旗弟子"), do: %{ling: "tieyan ling", stay_limit: 3}
  defp dizi_role("巨木旗教众"), do: %{ling: "shenhuo ling", stay_limit: 10}
  defp dizi_role(_), do: nil

  defp interactive_player?(%{id: "player:" <> _}), do: true
  defp interactive_player?(_), do: false

  defp dizi_has_ling?(npc, player) do
    case dizi_role(Map.get(npc, :name)) do
      %{ling: ling} -> RoomHelpers.carries?(player, ling)
      _ -> false
    end
  end

  # LPC: `(fam = ob->query("family")) && fam["family_name"] != "明教"`
  defp dizi_outsider?(player) do
    fam = family_name(player)
    is_binary(fam) and fam != "明教"
  end

  defp trigger_dizi_init(npc, player) do
    role = dizi_role(Map.get(npc, :name)) || %{stay_limit: 3}
    warned = temp_int(player, "warned")
    stay = temp_int(player, "stay")

    cond do
      warned == 0 ->
        notify_temp(player, [{:set_temp, "warned", 1}])
        {:vision, @dizi_warn_text}

      stay < role.stay_limit ->
        notify_temp(player, [{:add_temp, "stay", 1}])
        :skip

      true ->
        schedule_dizi_hiting(npc, player)
        {:vision, @dizi_kill_text}
    end
  end

  defp schedule_dizi_hiting(npc, player) do
    case {Map.get(npc, :pid), Map.get(player, :pid)} do
      {npc_pid, player_pid} when is_pid(npc_pid) and is_pid(player_pid) ->
        CallOut.schedule(npc, __MODULE__, :hiting_ob, 1, [NpcAttack.ref(player)])

      _ ->
        :ok
    end
  end

  # ---- #33 雪山守寺僧兵 init() 警告 / 开战 ----

  defp seng_bing1_init?(npc, player) do
    is_map(npc) and is_map(player) and seng_bing1?(npc) and
      not no_fight?(player, npc) and
      family_name(player) != nil and family_name(player) != "大轮寺"
  end

  defp seng_bing1?(%{name: name}) when is_binary(name), do: name in @seng_bing_names

  defp seng_bing1?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @seng_bing_names))
  end

  defp seng_bing1?(_), do: false

  defp trigger_seng_bing1_init(npc, player) do
    warned = temp_int(player, "warned")
    stay = temp_int(player, "stay")

    cond do
      warned == 0 ->
        notify_temp(player, [{:set_temp, "warned", 1}])
        {:vision, @seng_bing_warn_text}

      stay < 30 ->
        notify_temp(player, [{:add_temp, "stay", 1}])
        {:vision, @seng_bing_stay_text}

      true ->
        schedule_seng_bing1_kill(npc, player)
        {:vision, @seng_bing_kill_text}
    end
  end

  defp schedule_seng_bing1_kill(npc, player) do
    case {Map.get(npc, :pid), Map.get(player, :pid)} do
      {npc_pid, player_pid} when is_pid(npc_pid) and is_pid(player_pid) ->
        CallOut.schedule(npc, __MODULE__, :seng_bing1_kill_ob, 1, [NpcAttack.ref(player)])

      _ ->
        :ok
    end
  end

  @doc "LPC `seng-bing1.c` 的 `call_out(\"kill_ob\", 1, ob)`：1 拍后双向开战。"
  def seng_bing1_kill_ob(conn, player_ref) do
    NpcAttack.kill_ob(conn.character, player_ref)
    conn
  end

  defp schedule_fen_hiting(npc, player) do
    case {Map.get(npc, :pid), Map.get(player, :pid)} do
      {npc_pid, player_pid} when is_pid(npc_pid) and is_pid(player_pid) ->
        CallOut.schedule(npc, __MODULE__, :hiting_ob, 1, [NpcAttack.ref(player)])

      _ ->
        :ok
    end
  end

  @doc "LPC `fen.c::hiting_ob`：`kill_ob` + `fight_ob` 双向开战，并接原 call_out 尾拍。"
  def hiting_ob(conn, player_ref) do
    npc = conn.character
    NpcAttack.kill_ob(npc, player_ref)
    notify_temp(player_ref, [{:delete_temp, @fen_pending_temp}])
    CallOut.schedule(npc, __MODULE__, :moving_ob, 1, [player_ref])
    conn
  end

  @doc """
  LPC `fen.c:173` 调了 `call_out("moving_ob", 1, ob)`，但全文没有 `moving_ob`
  定义（只有同目录 `d/tiezhang/npc/dizi.c` / `dizi1.c` 有）。这里保留空回调
  只为对齐 call_out 名字，不把别的 NPC 的「押去大牢」语义发明到司徒焚身上。
  """
  def moving_ob(conn, _player_ref), do: conn

  # ---- #816 丁春秋 init 持鼎追杀 ----

  defp ding_swmuding_kill?(npc, player) do
    is_map(npc) and is_map(player) and BeastTaming.living?(npc) and
      ding_chunqiu?(npc) and
      (RoomHelpers.carries?(player, "shenmu wangding") or
         RoomHelpers.carries?(player, "swmuding"))
  end

  defp ding_chunqiu?(%{name: name}) when is_binary(name), do: name in @ding_names

  defp ding_chunqiu?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @ding_names))
  end

  defp ding_chunqiu?(_), do: false

  defp trigger_ding_kill(npc, player) do
    if room_id = npc.room_id do
      Room.tell_room(%Room{id: room_id}, @ding_kill_msg)
    end

    ref = fn character ->
      %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
    end

    combat_event = fn enemy, initiator ->
      %Event{
        from_pid: self(),
        topic: "combat/start",
        data: %{enemy: ref.(enemy), initiator_id: initiator.id, type: "kill"}
      }
    end

    # LPC `kill_ob(me)`：双方各自把对方挂进 combat.enemies。
    if is_pid(npc.pid), do: send(npc.pid, combat_event.(player, npc))
    if is_pid(player.pid), do: send(player.pid, combat_event.(npc, npc))

    :ok
  rescue
    _ -> :ok
  end

  # ---- 大宗师 init ----

  # 四位大宗师共用的 init() 骨架：先清意图（无条件），再按 ultrap 决定是否显文案。
  defp ultra_init(%{meta: %{ultra: cfg}} = _npc, player) when is_map(cfg) do
    notify_clear_intent(player)

    if ultrap?(player) do
      Map.get(Map.get(cfg, :msgs) || %{}, "init")
    else
      nil
    end
  end

  defp ultra_init(_npc, _player), do: nil

  # LPC `ultrap(ob) = ob->query("opinion/ultra")`（非 exp 门槛）。
  defp ultrap?(%{meta: %{env: env}}) when is_map(env) do
    truthy?(Map.get(env, "opinion/ultra") || Map.get(env, :"opinion/ultra"))
  end

  defp ultrap?(_), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?("0"), do: false
  defp truthy?("false"), do: false
  defp truthy?(_), do: true

  # NPC 进程不能直接改玩家 meta；发事件给玩家进程自己清。
  defp notify_clear_intent(%{pid: pid}) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "ultra/init",
      data: %{clear_want_opinion: true}
    })
  end

  defp notify_clear_intent(_player), do: :ok

  # ---- #1245 庄允城 init()：入场求救 + 威望 <20 时 +10 ----

  # LPC `d/beijing/npc/zhuangyu.c:45-62`：
  #   1) interactive(ob) && !is_fighting() 才 say 求救文案（含 RANK_D 敬称）；
  #   2) query("weiwang") < 20 时 +10 并写回，message_vision 播报；
  #   3) 无论是否提升，都 tell 当前威望。
  # MoveEvent 已保证只有玩家进屋会走到这里，所以只保留「NPC 是否战斗中」门。
  defp zhuangyu_init?(npc, player) do
    is_map(npc) and is_map(player) and zhuangyu?(npc)
  end

  defp zhuangyu?(%{name: name}) when is_binary(name), do: name in @zhuangyu_names

  defp zhuangyu?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @zhuangyu_names))
  end

  defp zhuangyu?(_), do: false

  defp trigger_zhuangyu_init(npc, player) do
    current = weiwang(player)
    updated = if current < 20, do: current + 10, else: current

    # NPC 进程不能直接改玩家 meta；交给玩家侧事件写 stats + 私有 tell。
    notify_weiwang(player, updated, npc.name)

    greeting = if fighting?(npc), do: "", else: @zhuangyu_greeting
    boost = if current < 20, do: "\n{name}的江湖威望提高了！\n", else: ""
    text = greeting <> boost

    if text == "", do: :skip, else: {:vision, text}
  end

  defp notify_weiwang(%{pid: pid}, value, npc_name) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "npc/init/weiwang",
      data: %{weiwang: value, npc_name: npc_name}
    })
  end

  defp notify_weiwang(_player, _value, _npc_name), do: :ok

  # 与 InquiryHandlers.Weiwang 同口径：Stats 权威，combat 兼容历史存档。
  defp weiwang(character) do
    meta = Map.get(character, :meta) || %{}
    stats = Map.get(meta, :stats) || Map.get(meta, "stats") || %{}
    combat = Map.get(meta, :combat) || Map.get(meta, "combat") || %{}

    case Map.get(stats, :weiwang) || Map.get(stats, "weiwang") ||
           Map.get(combat, :weiwang) || Map.get(combat, "weiwang") do
      value when is_integer(value) -> value
      _ -> 0
    end
  end

  # ---- #867 刘正风 init()：在 startroom 吹笑傲江湖，不在 startroom 则叹息 ----

  # LPC liu.c:176-195：interactive(ob) && !is_fighting() 时，
  # environment(me) == startroom → command("play xiaoao-jianghu")
  # 否则 → say(name + "深深地叹了口气。")
  defp liu_zhengfeng_init?(npc, player) do
    is_map(npc) and is_map(player) and liu_zhengfeng?(npc) and not fighting?(npc)
  end

  defp liu_zhengfeng?(%{name: name}) when is_binary(name), do: name == "刘正风"
  defp liu_zhengfeng?(_), do: false

  defp fighting?(%{
         meta: %Kantele.Character.NonPlayerMeta{
           combat: %Kantele.Character.Combat{enemies: enemies}
         }
       })
       when is_list(enemies),
       do: not Enum.empty?(enemies)

  defp fighting?(_), do: false

  defp trigger_liu_zhengfeng_init(npc, player) do
    if npc.meta.startroom && npc.meta.startroom == npc.room_id do
      # 在 startroom：command("play xiaoao-jianghu")
      {:vision, "刘正风抚琴一曲，《笑傲江湖》的琴声缓缓流出。\n"}
    else
      # 不在 startroom：say(name + "深深地叹了口气。")
      {:vision, "刘正风深深地叹了口气。\n"}
    end
  rescue
    _ -> :skip
  end

  # ---- #13 皇宫侍卫 init()：通缉犯立即开战，否则 10% 概率大喝开战 ----

  defp shiwei_init?(npc, player) do
    is_map(npc) and is_map(player) and shiwei?(npc)
  end

  defp taishan_init?(%{name: name} = npc, player) when is_binary(name) and is_map(player) do
    name in ["刀客", "剑客", "白衣武士", "红衣武士", "青衣武士"]
  end

  defp taishan_init?(%{meta: %{aliases: aliases}} = npc, player)
       when is_list(aliases) and is_map(player) do
    Enum.any?(aliases, &(&1 in ["刀客", "剑客", "白衣武士", "红衣武士", "青衣武士"]))
  end

  defp taishan_init?(_npc, _player), do: false

  defp shiwei?(%{name: name}) when is_binary(name), do: name in @shiwei_names

  defp shiwei?(%{meta: %{aliases: aliases}}) when is_list(aliases) do
    Enum.any?(aliases, &(&1 in @shiwei_names))
  end

  defp shiwei?(_), do: false

  defp trigger_shiwei_init(npc, player, conn) do
    # LPC 两条独立 if 分支（非 if/else）：
    #   1. killer 条件 → 立即 call_out kill_ob（无台词）
    #   2. interactive && !fighting && random(10)==1 → 大喝 + call_out kill_ob
    if killer?(conn) do
      CallOut.schedule(npc, __MODULE__, :shiwei_kill_ob, 1, [NpcAttack.ref(player)])
    end

    shout =
      if not fighting?(npc) and :random.uniform(10) == 1 do
        CallOut.schedule(npc, __MODULE__, :shiwei_kill_ob, 1, [NpcAttack.ref(player)])
        String.replace(@shiwei_kill_msg, "{name}", player.name)
      end

    case shout do
      nil -> :skip
      text -> {:vision, text}
    end
  end

  defp killer?(conn) do
    conds = get_session(conn, "conditions")
    is_map(conds) and Map.has_key?(conds, "killer")
  end

  @doc "LPC shiwei.c init() → call_out kill_ob：NPC 向玩家发起双向 kill。"
  def shiwei_kill_ob(conn, player_ref) do
    npc = conn.character
    NpcAttack.kill_ob(npc, player_ref)
    conn
  end
end
