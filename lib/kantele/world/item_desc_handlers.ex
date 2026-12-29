defmodule Kantele.World.ItemDescHandlers do
  @moduledoc """
  动态 `item_desc` handler 注册表（P5-4d）。

  LPC `set("item_desc", ([ "bi" : (: look_bi :) ]))` 的闭包值在 UCL 中表示为
  `bi = { kind = "..." ... }`。`kind` 到 Elixir `{module, function}` 的解析在
  本模块。handler 接收 `(context, requester, params)`，返回更新后的房间
  `context`：

      def run(context, requester, %{keyword: keyword, config: config}) do
        # ...
        render(context, requester.pid, CommandView, "text", %{text: text})
      end

  ## 安全降级（P7）
  未注册的 kind 由 `lookup/2` 返回 `{:unimplemented, kind}`，房间回落到
  「这里没有这个东西。」，与未回填的 `item_desc` 行为一致。
  """

  @registry %{
    "hengyang:inzhushendong" => %{
      "gated_text" => {Kantele.World.ItemDescHandlers.GatedText, :run}
    },
    # 剑冢 `fen` / `sec sword` / `thi sword` 按房间 state 多键分支（P5-4i）。
    "huashan:jianzhong" => %{
      "room_state_tiers" => {Kantele.World.ItemDescHandlers.RoomStateTiers, :run}
    },
    # 金蛇洞 `sword`：按 had_sword / had_miji 房间 state 切换剑柄描述（#64）。
    "huashan:jinshedong" => %{
      "room_state_tiers" => {Kantele.World.ItemDescHandlers.RoomStateTiers, :run}
    },
    # 小山路 `look_men`：门牌随开关/占用三态变化（#64）。
    "huashan:xiaolu2" => %{
      "look_men" => {Kantele.World.ItemDescHandlers.HuashanXiaolu2Men, :run}
    },
    # 峭壁 `look_door`：六室机关火炬状态（#64）。
    "huashan:s" => %{
      "look_door" => {Kantele.World.ItemDescHandlers.HuashanSLookDoor, :run}
    },
    "shaolin:putiyuan" => %{
      "score_tiers" => {Kantele.World.ItemDescHandlers.ScoreTiers, :run},
      "room_state_tiers" => {Kantele.World.ItemDescHandlers.RoomStateTiers, :run}
    },
    "beijing:aofu_shufang" => %{
      "score_tiers" => {Kantele.World.ItemDescHandlers.ScoreTiers, :run}
    },
    "hengyang:furong1" => %{
      "room_temp" => {Kantele.World.ItemDescHandlers.RoomTempText, :run}
    },
    "hengyang:zigaihole" => %{
      "room_temp" => {Kantele.World.ItemDescHandlers.RoomTempText, :run},
      "room_temp_tiers" => {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}
    },
    "guanwai:jingxiu" => %{
      "room_occupancy" => {Kantele.World.ItemDescHandlers.RoomOccupancyText, :run}
    },
    # outzigai1 `look_bi`：按房间 temp `marks/破` / `marks/推` 三态选择文本（P5-4l）。
    "hengyang:outzigai1" => %{
      "room_temp_tiers" => {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}
    },
    # 神风甬道 / 雪山山谷（Task #1415）：黄金斧 / 中平枪谱取走前后两套 look 文案。
    "shenfeng:yongdao3" => %{
      "room_temp_tiers" => {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}
    },
    "xuedao:sroad8" => %{
      "room_temp_tiers" => {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}
    },
    "fuzhou:mishi" => %{
      "score_tiers" => {Kantele.World.ItemDescHandlers.ScoreTiers, :run},
      "player_temp_branch" => {Kantele.World.ItemDescHandlers.PlayerTempBranch, :run}
    },
    # 石洞群 `look_bi`：按识字技能等级选择蝌蚪文 / 壁画文本（P5-4k）。
    "xiakedao:shidong2" => %{
      "player_skill" => {Kantele.World.ItemDescHandlers.PlayerSkill, :run}
    },
    "xiakedao:shidong4" => %{
      "player_skill" => {Kantele.World.ItemDescHandlers.PlayerSkill, :run}
    },
    "xiakedao:shidong7" => %{
      "player_skill" => {Kantele.World.ItemDescHandlers.PlayerSkill, :run}
    },
    "xiakedao:shidong10" => %{
      "player_skill" => {Kantele.World.ItemDescHandlers.PlayerSkill, :run}
    },
    # houdong `look_pet`：星宿派且星宿奇术 >= 160 才见五圣剧毒（P5-4m）；
    # `look_desk`：石桌移开后的木鼎/空洞提示 + poison 160 判断（#54）。
    "xiyu:houdong" => %{
      "player_skill" => {Kantele.World.ItemDescHandlers.PlayerSkill, :run},
      "look_desk" => {Kantele.World.ItemDescHandlers.XiyuHoudongDesk, :run}
    },
    # city:leitai `look_tiaofu`：按擂台关闭状态（Arena.close_by）显示开放 / 被某人关闭（P5-4n）。
    "city:leitai" => %{
      "arena_state" => {Kantele.World.ItemDescHandlers.ArenaState, :run}
    },
    # 城门/关卡告示牌 look_gaoshi：FINGER_D 通缉名单 + 各城落款（P5-4p / FINGER_D 子系统）。
    # footer 为各城知府/提督落款，详见 adm/daemons/fingerd.c get_killer() 的拼接。
    "chengdu:eastgate" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "chengdu:northgate" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "chengdu:southgate" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "chengdu:westgate" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "city:beimen" => %{"finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}},
    "city:dongmen" => %{"finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}},
    "city:nanmen" => %{"finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}},
    "city:ximen" => %{"finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}},
    "lanzhou:beimen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "lanzhou:dongmen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "lanzhou:nanmen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "lanzhou:ximen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "suzhou:beimen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "suzhou:dongmen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "suzhou:nanmen" => %{
      "finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}
    },
    "suzhou:ximen" => %{"finger_d_killer" => {Kantele.World.ItemDescHandlers.FingerDKiller, :run}},
    # city:guangchang `look_gaoshi`：扬州府通告访客计数条幅（P5-4q）。
    # 读房间 state.visitor（UCL state 播种）转中文数字拼装定宽 ASCII 条幅。
    "city:guangchang" => %{
      "gaoshi_visitor" => {Kantele.World.ItemDescHandlers.GaoshiVisitor, :run}
    },
    # 天龙寺塔顶供桌 look：始终渲染文本并置 marks/ask_temp0（P5-4z，tianlongsi）。
    "tianlongsi:tading" => %{
      "zhuozi_look" => {Kantele.World.ItemDescHandlers.TianlongsiZhuoziLook, :run}
    },

    # city:eproom/nproom/sproom/wproom `look_table` / `look_scoreboard` / `look_rules`：
    # 拱猪牌桌、成绩表与规则说明（P5-4r 骨架 → P5-4ad 接上 PigGame 状态机）。
    # 键是 UCL 里的 **kind**（`lookup/2` 用 `config["kind"]` 查表），不是 item_desc
    # 的关键词 —— P5-4r 曾把键写成 "table"，于是 `look table` 一直落到
    # 「这里没有这个东西。」（已修正为 kind 值 "pig_table"）。
    "city:eproom" => %{
      "pig_table" => {Kantele.World.ItemDescHandlers.PigTable, :run},
      "pig_scoreboard" => {Kantele.World.ItemDescHandlers.PigTable, :run_scoreboard},
      "pig_rules" => {Kantele.World.ItemDescHandlers.PigRules, :run}
    },
    "city:nproom" => %{
      "pig_table" => {Kantele.World.ItemDescHandlers.PigTable, :run},
      "pig_scoreboard" => {Kantele.World.ItemDescHandlers.PigTable, :run_scoreboard},
      "pig_rules" => {Kantele.World.ItemDescHandlers.PigRules, :run}
    },
    "city:sproom" => %{
      "pig_table" => {Kantele.World.ItemDescHandlers.PigTable, :run},
      "pig_scoreboard" => {Kantele.World.ItemDescHandlers.PigTable, :run_scoreboard},
      "pig_rules" => {Kantele.World.ItemDescHandlers.PigRules, :run}
    },
    "city:wproom" => %{
      "pig_table" => {Kantele.World.ItemDescHandlers.PigTable, :run},
      "pig_scoreboard" => {Kantele.World.ItemDescHandlers.PigTable, :run_scoreboard},
      "pig_rules" => {Kantele.World.ItemDescHandlers.PigRules, :run}
    }
  }

  # 全局 kind（§63/§64 二期）：与房间无关的 handler 只按 kind 分发。
  # `"door"` 对应 LPC `look_door/1` —— loader 为每个建门房间合成
  # `item_desc[dir] = %{"kind" => "door", "dir" => dir}` 后经本表命中；
  # 无门房间无此条目，`lookup/2` 的 per-room 路径不受影响。
  @global_registry %{
    "door" => {Kantele.World.ItemDescHandlers.DoorLook, :run}
  }

  @doc """
  解析 `(room_id, kind)` 到 Elixir `{module, function}`。

  返回 `{:ok, {module, function}}` 或 `{:unimplemented, kind}`。
  房间专属 `@registry` 优先，未命中回落全局 kind 表 `@global_registry`
  （当前仅 `"door"`，对应 LPC `look_door/1` 的全房通用语义）。
  """
  def lookup(room_id, kind) when is_binary(room_id) and is_binary(kind) do
    room_map = Map.get(@registry, room_id)

    case room_map && Map.get(room_map, kind) do
      nil -> global_lookup(kind)
      handler -> {:ok, handler}
    end
  end

  defp global_lookup(kind) do
    case Map.get(@global_registry, kind) do
      nil -> {:unimplemented, kind}
      handler -> {:ok, handler}
    end
  end

  def lookup(_room_id, kind), do: {:unimplemented, kind}

  @doc "该房间的 kind 是否已有 Elixir 实现（已注册）。"
  def registered?(room_id, kind), do: match?({:ok, _}, lookup(room_id, kind))

  @doc "当前已注册的房间 id 列表，用于覆盖度统计。"
  def registered_rooms(), do: Map.keys(@registry)
end
