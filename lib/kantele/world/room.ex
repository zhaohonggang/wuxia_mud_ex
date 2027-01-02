defmodule Kantele.World.Room do
  @moduledoc """
  Callbacks for a Kalevala room

  对应 LPC inherit/room/room.c，包括：
  - Room.reset/0 - 房间重置逻辑
  - Room.Const - 房间常量
  """

  require Logger

  alias Kalevala.Verb
  alias Kantele.Communication
  alias Kantele.Character.Combat
  alias Kantele.Character.Combat.StatusTracker
  alias Kantele.Character.Vitals
  alias Kantele.RoomChannel
  alias Kantele.World.Items
  alias Kantele.World.Room.Events
  alias Kantele.Npc.Guarder
  alias Kantele.World.NpcActions.Helpers
  alias Kalevala.World.Room.Context

  defstruct [
    :id,
    :key,
    :zone_id,
    :name,
    :description,
    :map_color,
    :map_icon,
    :x,
    :y,
    :z,
    exits: [],
    features: [],
    flags: [],
    dynamic_exits: %{},
    timers: %{},
    state: %{},
    item_desc: %{},
    exit_vetoes: [],

    # LPC inherit/room.c 门表（`create_door/4`）：dir -> 门条目
    # `%{name, id, other_side_dir, status}`，运行态可改（open/close 同步
    # 对岸）。字段必须在结构体上：框架 `state.data` 就是本结构体，
    # `DoorState.write_status/4` 经 `Room.update_data/2` 写它；若不存在
    # 该键，`Map.put(data, :doors, ...)` 会把 struct 变成 plain map，
    # 丢 `__struct__` 毁掉 Callbacks 协议分发（§63 二期回填前恒为
    # 缺省 `%{}`，无行为变化）。
    doors: %{},

    # LPC set("behavior", "guarded_exit") + behavior_config。
    # 转换器把这两个字段整组丢掉了（loader 之前根本不读），守卫拦截因此 16 个
    # 房间全部失效 —— 详见 docs/ucl-comment-todo.zh-CN.md 三、B 节。
    behavior: nil,
    behavior_config: nil,

    # LPC set("room_owner"/"room_name"/"room_position"/"room_owner_id")：
    # 房间归属信息。源 .c 中全部为 `//**` 注释块里的模板占位符（ROOM_OWNER 等），
    # 无激活的 set() 调用，故暂无数据可回填；字段先加到结构体（默认 nil），
    # loader 只读取，不产生任何行为变化（P7）。待有真实数据/消费端后再回填。
    room_owner: nil,
    room_name: nil,
    room_position: nil,
    room_owner_id: nil,

    # P5-1：逐对象 add_action 通道（LPC add_action("verb","handler")）。
    # 存玩家输入的 verb → LPC handler 函数名 的映射（如 %{"convert" => "bian"}）。
    # 注意：冻结的转换器（lpc_converter.ex L1286-1289）只存了 handler、丢了 verb，
    # 故 verb→handler 映射需由 backfill 脚本从 .c 回源重抽（见 D24）。
    # 本字段只读取、不产生任何行为变化（P7）；消费端（对象级 verb 分发路由）见 P5-1b。
    actions: %{},

    # 数据驱动的房间动词配置（UCL 房间块 `action_config = { <verb> = { ... } }`）。
    # 与 `actions`（verb → handler 名）配套：`actions` 决定「哪个动词交给哪个
    # handler」，`action_config` 存该 handler 的数据（文案 / 方向 / 门槛 / 定时器）。
    # 首个消费端：`RoomActions.CloseAction`（`action_config["close"]`）。
    # 缺省 `%{}` —— 未配置的房间行为不变。
    action_config: %{},

    # P-E 光线：房间自身光照（LPC `room light` 等价）。
    # 默认 1（明亮）；设为 <= 0 或 :dark 表示该房漆黑（室内房 look 注入可见性文案）。
    # 户外房的光照由 Weather 决定，不读此字段。
    light: 1,

    # LPC `valid_startroom`：玩家在该房间执行 `save` 时，会把
    # meta.env.startroom 更新为当前房间（对应 user.c save() 中的
    # env->query("valid_startroom") 判定）。
    #
    # 语义变更：默认所有房间都是 valid_startroom，除非显式标记
    # invalid_startroom 为 true。这样玩家在任意房间 save 后，下次
    # 登录都会回到存档时所在的房间。
    valid_startroom: true,

    # LPC `set("exercise_improve", N)`：打坐时每跳内力增益的额外加成
    # （对应 cmds/skill/exercise.c exercising/1 中的
    # `environment(me)->query("exercise_improve")`）。整数，可为负。
    # 例：lingjiu:xuanbing（玄冰室）按玩家 force 技能动态返回 force/10 或 -20。
    exercise_improve: 0,

    # LPC `set("practice_improve", N)`：练习时技能提升的百分比加成
    # （对应 cmds/skill/practice.c 中的
    # `improve += improve * where->query("practice_improve") / 100`）。
    # 整数，如 15 表示 +15%。LPC 主世界中该属性目前无激活值（panlong/lianwu.c
    # 处于注释状态），字段先落地保持与 LPC 字段集同步。
    practice_improve: 0
  ]

  @doc """
  Called after a room is initialized, used in the Callbacks protocol
  """
  def initialized(room) do
    options = [room_id: room.id]

    with {:error, _reason} <- Communication.register("rooms:#{room.id}", RoomChannel, options) do
      Logger.debug("Room channel already registered (room restarted): #{room.id}")

      :ok
    end
  end

  @doc """
  Forward an event to the Events router

  Used in the `Callbacks` protocol.
  """
  def event(context, event), do: Events.call(context, event)

  @doc """
  Load an item based on room information

  Used in the `Callbacks` protocol.

  实例已挂真实定义（wuji 书册的随机标题副本）时直接用它，否则回退世界定义。
  """
  def load_item(%{item: %Kalevala.World.Item{} = item} = _item_instance)
      when not is_nil(item.id) do
    item
  end

  def load_item(item_instance), do: Kantele.World.Item.fetch(item_instance.item_id)

  @doc """
  房间 flag 判定（对应 LPC `room->query("<flag>")`）

  flags 是 UCL 顶层的字符串列表（转换器 `build_room_flags` 白名单
  no_fight/no_steal/no_sleep_room/outdoors/water + B1 回填的
  sleep_room/no_beg/startroom），如 `["no_fight", "no_steal"]`。
  `parse_flags/1` 本身**没有白名单**，所以手工加的 flag 照样生效 ——
  例如 `maze`（`d/gaochang/*` 的 `set("maze", 1)`，回填脚本
  `scripts/backfill_gaochang_maze_flag.py`）与 `no_ride`。

  **历史坑（R6）**：room.ex 曾有若干处直读 `context.data.no_steal` 等**结构体
  不存在的字段**（Room defstruct 只有 `flags`）→ 每次求值都抛 `KeyError`
  （steal/attempt 三个条件全踩中、search 的 no_search 同理）。房间事件里的
  flag 判定一律走本函数，不要再直读字段。
  """
  def has_flag?(room, flag) when is_binary(flag) do
    room
    |> Map.get(:flags, [])
    |> List.wrap()
    |> Enum.member?(flag)
  end

  # ---- 房间广播原语（对应 LPC tell_room/message_vision/broadcast） ----

  @doc """
  向房间内所有人发消息（对应 LPC tell_room/2）

  `except` 可排除特定 pid/列表（如发送者不想看自己的 echo）。
  """
  def tell_room(room, message, except \\ nil) do
    except_list =
      cond do
        is_nil(except) -> []
        is_list(except) -> except
        true -> [except]
      end

    Enum.reduce(room.id |> get_characters_in_room(), room, fn pid, acc ->
      if pid in except_list do
        acc
      else
        send(pid, {:room_message, message})
        acc
      end
    end)
  end

  @doc """
  房间内 vision 消息 —— **已废弃，不要使用**（对应 LPC message_vision/1）

  ## 为什么废弃

  本函数 `send(pid, {:vision_message, template, bindings})`，但全库**没有任何
  进程处理 `{:vision_message, ...}`** —— 角色进程（`Kalevala.Character.Foreman`）
  只处理 `{:room_message, ...}`。所以调用它等于把消息扔进黑洞，玩家看不到任何
  东西。（`ganjiang_event` 的 6 段锻造 vision 曾因此全部丢失。）

  ## 该用什么

  从**持有 conn 的命令/事件**里广播，走房间频道的 vision 事件，由
  `Kantele.Character.VisionEvent` + `VisionView` 按接收者渲染「你」/姓名：

      alias Kantele.World.RoomActions.Helpers
      Helpers.broadcast_vision(conn, room_id, "$N长啸一声……")

  纯文本、不需要 `$N` 分流的场景用 `tell_room/3`（`{:room_message, ...}` 有处理器）。

  保留本函数只为不破坏既有 API 形状；**新代码不要调用**。
  """
  def message_vision(room, template, bindings) do
    Enum.reduce(room.id |> get_characters_in_room(), room, fn pid, acc ->
      send(pid, {:vision_message, template, bindings})
      acc
    end)
  end

  @doc "全频道广播（对应 LPC broadcast/3）：含 channel/level 过滤的大喇叭"
  def broadcast(_room, _channel, _message), do: :ok

  # ---- 房间定时器（对应 LPC set_timer/cancel_timer/call_out） ----

  @doc """
  房间级一次性定时器（对应 LPC `call_out/set_timer`）—— **当前不可用**。

  ## 为什么不可用

  本函数把 `{:room_timer, ref, data, room_id}` 投给 `self()`，即**调用方**，
  而不是房间进程；而房间进程（`Kalevala.World.Room`）**没有**
  `handle_info({:room_timer, ...})` 子句。所以：

  - 在角色进程里调用 → 该消息落到角色 Foreman，无匹配子句（只记日志）；
  - 在房间进程里调用 → 房间 GenServer 无匹配子句。

  也就是说「到期后回调房间逻辑」这层语义**从未接通**，全库也**没有任何调用方**
  （`grep` 可验）。保留本函数只为不破坏既有 API 形状，**不要用它移植
  `call_out`**。

  ## 移植 `call_out` 该用什么

  `:timer.apply_after/4` 在独立进程里回调一个模块函数，回调体只用**按 room_id**
  的运行时原语，不需要 `conn`：

      :timer.apply_after(8_000, __MODULE__, :close_hole, [room_id])

      def close_hole(room_id) do
        Room.put_state_by_id(room_id, "status", 0)
        Room.tell_room(%Room{id: room_id}, "一阵轧轧声过后，铜镜又缓缓的落下。\\n")
      end

  `Room.put_state_by_id/3` 走 `:sys.replace_state/2`（任何进程可调，房间不存在时
  返回 `:error`），`Room.tell_room/2` 只做 `send` —— 两者都不会因调用方不是房间
  进程而失败。现成范例见 `lib/kantele/scheduler.ex` 的 `schedule_once/2` 与
  `Kantele.World.RoomActions.Shaolin.Putiyuan.Xian.close_hole/1`。
  """
  def set_timer(room, ms, data) do
    ref = make_ref()
    timer = Process.send_after(self(), {:room_timer, ref, data, room.id}, ms)

    %{room | timers: Map.put(room.timers, ref, timer)}
  end

  @doc "取消房间定时器（对应 LPC cancel_timer/2）"
  def cancel_timer(room, ref) do
    case Map.pop(room.timers, ref) do
      {timer, timers} ->
        :timer.cancel(timer)
        %{room | timers: timers}

      _ ->
        room
    end
  end

  # ---- 动态出口（对应 LPC 动态 exits + sync_room） ----

  @doc "合并静态 exits 与动态 exits（如 qianting 大门开关）"
  def all_exits(room) do
    Map.merge(room.exits, room.dynamic_exits)
  end

  @doc "设置动态出口（开门/关门/陷阱刷新），返回新 room"
  def set_dynamic_exit(room, name, exit_spec) do
    %{room | dynamic_exits: Map.put(room.dynamic_exits, name, exit_spec)}
  end

  @doc "移除动态出口"
  def remove_dynamic_exit(room, name) do
    %{room | dynamic_exits: Map.delete(room.dynamic_exits, name)}
  end

  @doc "跨房间同步（对应 LPC sync_room/1）：把动态 exits/flags 广播到同区域房间"
  def sync_room(room, _zone_rooms) do
    room
  end

  # ---- valid_leave 移动拦截钩子（对应 LPC valid_leave/4） ----

  @doc """
  移动前置校验（对应 LPC valid_leave/4）

  返回 `:ok` 放行；`{:error, reason}` 拦截并提示 `reason`。
  """
  def valid_leave(_room, _character, _dir, _enter_room), do: :ok

  @doc """
  查看房间墙上器物/菜单文本（对应 LPC set("item_desc", ...) 的 look <关键词>）。

  按关键词精确匹配，退化到前缀匹配（LPC 物品 con 名惯例）；静态条目返回文本，
  动态闭包条目返回 nil（由 `item_desc_entry/2` 交给 handler）。
  """
  def item_desc(room, keyword) do
    case item_desc_entry(room, keyword) do
      {:static, text} -> text <> "\n"
      _ -> nil
    end
  end

  @doc """
  解析 item_desc 条目（P5-4d）。

  - `{:static, text}`：普通文本条目
  - `{:dynamic, config}`：LPC closure 条目，`config["kind"]` 指定 handler
  - `nil`：未找到
  """
  def item_desc_entry(room, keyword) when is_binary(keyword) and keyword != "" do
    case Enum.find(room.item_desc, fn {key, _value} ->
           key == keyword or String.starts_with?(key, keyword)
         end) do
      {_key, text} when is_binary(text) and text != "" -> {:static, text}
      {_key, %{} = config} -> {:dynamic, config}
      _ -> nil
    end
  end

  def item_desc_entry(_room, _keyword), do: nil

  @doc "房间内玩家列表（对应 LPC present/1）"
  def present(room) do
    room.id |> get_characters_in_room() |> Enum.filter(&is_player/1)
  end

  @doc "房间内活物列表（对应 LPC living/1）"
  def living(room) do
    room.id |> get_characters_in_room() |> Enum.filter(&is_living/1)
  end

  @doc "房间内物品（对应 LPC get_objects/1）"
  def get_objects(room) do
    room.id |> get_item_instances_in_room()
  end

  @doc """
  获取运行中房间的实时快照（物品、角色等），供命令在运行时读取。

  房间未启动或不存在时返回一个空快照（`items`/`private` 始终存在，避免命令读
  `room.items` 等字段时抛 KeyError）。
  """
  def snapshot(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        private = state.private
        characters = private.characters || []
        item_instances = private.item_instances || []
        data = state.data || %{}
        flags = Map.get(data, :flags, []) || []

        exits =
          Enum.reduce(Map.get(data, :exits, []), %{}, fn room_exit, acc ->
            Map.put(acc, Map.get(room_exit, :exit_name), Map.get(room_exit, :end_room_id))
          end)

        %{
          id: room_id,
          name: Map.get(data, :name, room_id),
          items: item_instances,
          private: %{characters: characters, item_instances: item_instances},
          data: state.data || %{},
          attrs: %{
            "exits" => exits,
            "short" => Map.get(data, :name, room_id),
            "sleep_room" => "sleep_room" in flags,
            "no_sleep_room" => "no_sleep_room" in flags,
            "hotel" => "hotel" in flags,
            # LPC `set("resource/water", 1)`：可取水/灌水的地点（`fill` 命令的
            # 前置条件，对应 `cmds/std/fill.c` 的 `environment(me)->query("resource/water")`）。
            # 与 sleep_room/hotel 同路：房间 flags 成员判定 → attrs 布尔。
            "water" => "water" in flags,
            # LPC 户外房间标记：正午发病事件（season_event）只在户外房间触发，
            # 与 look_view.ex 的 `"outdoors" in flags` 判定同源。
            "outdoors" => "outdoors" in flags,
            # LPC `is_chat_room()`（/inherit/room/chatroom）：剧情赠礼
            # （`storyd.c:177` `environment(pob)->is_chat_room()`）要跳过聊天室里的玩家，
            # 否则挂机在聊天室的人会白拿赠品。与 sleep_room/hotel 同路：flags 成员判定。
            "chat_room" => "chat_room" in flags,
            # LPC `valid_startroom`：在该房间 save() 后，meta.env.startroom 会
            # 更新为当前房间，下次登录直接落点于此。默认所有房间都
            # 可作为存档落点，除非被标记 invalid_startroom。
            "valid_startroom" => Map.get(data, :valid_startroom, true)
          }
        }

      _ ->
        %{
          id: room_id,
          name: room_id,
          items: [],
          private: %{characters: [], item_instances: []},
          data: %{},
          attrs: %{"exits" => %{}, "short" => room_id}
        }
    end
  end

  @doc "物品移入/移出房间（对应 LPC move_object/2）"
  def move_object(room, item_instance) do
    room
  end

  # 内部：取房间内角色 pid 列表（对应 LPC present/living/get_characters_in_room；
  # Q2-T0 真实化：对齐 RoomChannel 订阅缓存，房间的在线玩家都会订阅 "rooms:客房id"）
  defp get_characters_in_room(room_id) do
    Kantele.Communication.subscribers("rooms:#{room_id}")
    |> Enum.map(fn {_channel_name, pid, _options} -> pid end)
  end

  defp get_item_instances_in_room(_room_id), do: []

  defp is_player(pid), do: is_pid(pid)
  defp is_living(pid), do: is_pid(pid)

  # ---- add_action 指令分发（对应 LPC add_action/2，棋房/拱猪/房间动词） ----

  @doc """
  房间级动词注册（对应 LPC add_action/2）

  把自定义动词绑定到房间实例，玩家输入时优先匹配房间动词。
  `verbs` 为 `%{verb_name => {module, function, args}}` 或
  `%{verb_name => {module, function, args, :help_text}}`。

  返回更新后的 room（将 verbs 存入 `dynamic_exits[:verbs]` 兼容字段）。
  """
  def add_action(room, verbs) when is_map(verbs) do
    existing = Map.get(room.dynamic_exits, :verbs, %{})
    %{room | dynamic_exits: Map.merge(existing, verbs)}
  end

  @doc """
  解析房间动词（P5-1b）：在 UCL 加载的 `actions` 映射里查找玩家输入的 verb。

  `actions` 是 `%{verb => handler_fn_name}`（handler 为 LPC 函数名字符串，
  如 `%{"move" => "do_move"}`，由 P5-1a2 回填）。本函数只做**查找**，不执行；
  真正的执行由对象级 verb 分发路由（P5-1b-2）通过
  `Kantele.World.RoomActionHandlers.lookup/1` 把 handler 名解析为 Elixir
  `{module, function}` 后完成。

  返回 `{:ok, handler}` | `{:error, :no_such_action}`。verb **大小写敏感**
  （LPC 动词区分大小写，玩家输入与 UCL 键原样匹配）。
  """
  def resolve_action(%__MODULE__{actions: actions}, verb) when is_binary(verb) do
    case Map.get(actions, verb) do
      nil -> {:error, :no_such_action}
      handler when is_binary(handler) -> {:ok, handler}
    end
  end

  def resolve_action(_room, _verb), do: {:error, :no_such_action}

  @doc """
  兼容旧契约的房间动词入口（P5-1b 起改为委托 `resolve_action/2`）。

  旧实现从 `dynamic_exits[:verbs]` 读取 `{module, fun, args}` 元组并直接 `apply`，
  但转换后的 UCL 数据落在 `actions` 字段（handler 为字符串），且本函数当前无调用方。
  现改为：查到返回 `{:ok, handler}`（字符串，交由上层路由解析执行），查不到返回
  `{:error, :no_such_verb}`。`context`/`args` 保留为签名兼容，供未来 Kalevala.Verb
  路由接入。
  """
  def resolve_verb(room, verb_name, _context, _args) do
    case resolve_action(room, verb_name) do
      {:ok, handler} -> {:ok, handler}
      {:error, :no_such_action} -> {:error, :no_such_verb}
    end
  end

  @doc """
  按 room_id 取房间的 `actions` 映射（P5-1b-2 运行时取数）。

  引擎不会把房间塞进 `conn.private.room`（恒为 nil），而 `snapshot/1` 返回的精简
  map 也不含 `actions` 字段；本函数直接查房间进程的 `state.data`（即加载后的
  `Kantele.World.Room` 结构体，含 `actions`），提取 verb→handler 映射。房间进程
  不存在时返回 `%{}`（安全降级，调用方仍走 `:not_handled` 放行全局命令）。
  """
  def actions_by_id(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        data = state.data || %{}
        Map.get(data, :actions, %{})

      _ ->
        %{}
    end
  end

  def actions_by_id(_), do: %{}

  @doc """
  按 room_id 取房间的 `action_config`（数据驱动的动词配置，UCL `action_config`）。

  与 `actions_by_id/1` 同源：直接查房间进程 `state.data`（加载后的 `Room` 结构体），
  取其 `action_config` 字段。房间进程不存在 / 未配置时返回 `%{}`（消费方按
  「未配置 → `:not_handled`」降级）。
  """
  def action_config_by_id(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        data = state.data || %{}
        Map.get(data, :action_config) || %{}

      _ ->
        %{}
    end
  end

  def action_config_by_id(_), do: %{}

  @doc """
  按 room_id 取房间内角色（含 NPC 与玩家）的裁剪快照列表（P5-1c-2 运行时取数）。

  与 `actions_by_id/1` 同源：引擎不会把房间塞进 `conn.private.room`（恒为 nil），
  故 `NpcActionDispatcher` 需要从房间进程直接取 `state.private.characters`。这些
  条目是经 `Meta.trim` 裁剪过的 `Kalevala.Character` 快照（含 `:init`，见
  `Kantele.Character.NonPlayerMeta.Trim`），`meta.init.add_actions` 即 NPC 私有动词表。

  房间进程不存在时返回 `[]`（安全降级，调用方仍走 `:not_handled` 放行全局命令）。
  """
  def npc_characters_by_id(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        private = state.private || %{}
        Map.get(private, :characters) || []

      _ ->
        []
    end
  end

  def npc_characters_by_id(_), do: []

  @doc """
  取 `conn` 所在房间的角色快照。

  生产路径走房间进程（`npc_characters_by_id/1`）；单测可直接注入
  `conn.private.room = %{characters: [...]}`（与 `NpcActionDispatcher` 同一约定），
  免得为了「玩家在不在场」造一个真房间进程。
  """
  def characters_for_conn(conn) do
    case Map.get(conn, :private) do
      %{room: room} when is_map(room) ->
        case Map.get(room, :characters) do
          list when is_list(list) and list != [] -> list
          _ -> conn_room_characters(conn)
        end

      _ ->
        conn_room_characters(conn)
    end
  end

  defp conn_room_characters(%{character: %{room_id: room_id}}) when is_binary(room_id) do
    npc_characters_by_id(room_id)
  end

  defp conn_room_characters(_), do: []

  @doc """
  按 room_id 取房间内地面上物品实例（`state.private.item_instances`）。

  同 `npc_characters_by_id/1` 的取数路径，供 NPC 私有动作（如田嫂 `do_yao` 的
  `present("baozi", environment())`）判断「房间地上是否已有某物」。房间进程不存在
  时返回 `[]`（安全降级）。
  """
  def item_instances_by_id(room_id) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        private = state.private || %{}
        Map.get(private, :item_instances) || []

      _ ->
        []
    end
  end

  def item_instances_by_id(_), do: []

  # ---- 房间物品增删（对应 LPC move_object/2 / destruct_object） ----

  @doc """
  将物品实例放入房间（对应 LPC move_object/2）。

  房间物品实例存放在房间进程 `state.private.item_instances` 中，由 `:sys.replace_state/2`
  原位更新，无需 GenServer.call。房间进程不存在时返回 `:error`。
  """
  def add_item(room_id, item_instance) when is_binary(room_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        :sys.replace_state(pid, fn state ->
          private = Map.get(state, :private, %{}) || %{}
          item_instances = Map.get(private, :item_instances, []) || []
          new_private = Map.put(private, :item_instances, [item_instance | item_instances])
          %{state | private: new_private}
        end)

        # #57 LPC d/quanzhen/npc/obj/tie-ling.c::init() call_out("dest", 1800)：
        # 物品模板 meta.despawn_after（秒）在落入房间后定时销毁实例。
        schedule_item_despawn(room_id, item_instance)

        :ok

      _ ->
        :error
    end
  end

  def add_item(_room_id, _item_instance), do: :error

  @doc """
  按物品定义 `meta.despawn_after`（秒）安排实例定时销毁（对应 LPC `call_out("dest", N)`）。

  `seconds_override` 供测试注入短延时；未配置或非法值时不安排定时器。
  """
  def schedule_item_despawn(room_id, item_instance, seconds_override \\ nil)
      when is_binary(room_id) and is_map(item_instance) do
    seconds =
      seconds_override ||
        case load_item(item_instance) do
          %{meta: meta} when is_map(meta) ->
            Map.get(meta, :despawn_after) || Map.get(meta, "despawn_after")

          _ ->
            nil
        end

    if is_integer(seconds) and seconds > 0 do
      :timer.apply_after(seconds * 1000, __MODULE__, :remove_item, [room_id, item_instance.id])
      :scheduled
    else
      :skip
    end
  end

  @doc """
  从房间移除指定 id 的物品实例（对应 LPC destruct_object）。

  房间进程不存在时返回 `:error`；物品不存在时返回 `:ok`（幂等）。
  """
  def remove_item(room_id, item_instance_id)
      when is_binary(room_id) and is_binary(item_instance_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        :sys.replace_state(pid, fn state ->
          private = Map.get(state, :private, %{}) || %{}
          item_instances = Map.get(private, :item_instances, []) || []
          new_items = Enum.reject(item_instances, fn ii -> ii.id == item_instance_id end)
          new_private = Map.put(private, :item_instances, new_items)
          %{state | private: new_private}
        end)

        :ok

      _ ->
        :error
    end
  end

  def remove_item(_room_id, _item_instance_id), do: :error

  @doc """
  按实例 id 读取房间内的**未裁剪**物品实例（对应 LPC `present(id, environment())`）。

  与 `snapshot/1` 的区别：`snapshot/1` 返回列表，`Context.new/1` 会把
  `item_instance.meta` 经 `Meta.trim/1` 裁成空 map（Map 的 Trim 实现返回 `%{}`），
  但**不会**动 `item_instance.item`。因此「尸体容器内装了什么」这类**每实例**状态
  只能存在嵌入的 `item.meta.contents`，并通过本函数读原值。
  """
  def get_item(room_id, item_instance_id)
      when is_binary(room_id) and is_binary(item_instance_id) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        instances = Map.get(state.private || %{}, :item_instances, []) || []

        case Enum.find(instances, &(&1.id == item_instance_id)) do
          nil -> :error
          instance -> {:ok, instance}
        end

      _ ->
        :error
    end
  end

  def get_item(_room_id, _item_instance_id), do: :error

  @doc """
  原位替换房间内某物品实例（对应 LPC 改 `corpse->set_name()` / 腐烂阶段）。

  `fun` 接收旧实例、返回新实例；实例不存在时原样不动并返回 `:error`。
  """
  def update_item(room_id, item_instance_id, fun)
      when is_binary(room_id) and is_binary(item_instance_id) and is_function(fun, 1) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        found =
          :sys.get_state(pid)
          |> Map.get(:private, %{})
          |> Map.get(:item_instances, [])
          |> List.wrap()
          |> Enum.any?(&(&1.id == item_instance_id))

        if found do
          :sys.replace_state(pid, fn state ->
            private = state.private || %{}
            instances = Map.get(private, :item_instances, []) || []

            new_instances =
              Enum.map(instances, fn instance ->
                if instance.id == item_instance_id, do: fun.(instance), else: instance
              end)

            %{state | private: Map.put(private, :item_instances, new_instances)}
          end)

          :ok
        else
          :error
        end

      _ ->
        :error
    end
  end

  def update_item(_room_id, _item_instance_id, _fun), do: :error

  @doc """
  从尸体容器里取出一件物品（对应 LPC `get <item> from <corpse>`）。

  房间进程内部完成「读内容 → 移除该条 → 写回」，返回 `{:ok, item_instance}`；
  尸体不存在 / 物品不在其中返回 `{:error, reason}`。调用方负责把返回的实例
  放进玩家背包（房间 pickup 事件只会从地面取物，处理不了容器内容）。
  """
  def take_corpse_item(room_id, corpse_instance_id, item_instance_id)
      when is_binary(room_id) and is_binary(corpse_instance_id) and is_binary(item_instance_id) do
    case get_item(room_id, corpse_instance_id) do
      {:ok, corpse} ->
        contents = Kantele.World.Corpse.contents(corpse)

        case Enum.find(contents, &(&1.id == item_instance_id)) do
          nil ->
            {:error, :not_found}

          instance ->
            remaining = Enum.reject(contents, &(&1.id == item_instance_id))

            case update_item(room_id, corpse_instance_id, fn c ->
                   Kantele.World.Corpse.put_contents(c, remaining)
                 end) do
              :ok -> {:ok, instance}
              :error -> {:error, :room_gone}
            end
        end

      :error ->
        {:error, :no_corpse}
    end
  end

  def take_corpse_item(_room_id, _corpse_instance_id, _item_instance_id),
    do: {:error, :bad_args}

  @doc """
  从普通容器（房间内实例）里取出一件物品（对应 LPC `get <item> from <容器>`）。

  与 `take_corpse_item/3` 同一骨架，仅内容读写换 `Container` 的双层口径；
  房间进程内部完成「读内容 → 移除该条 → 写回」，返回 `{:ok, instance}`。
  容器不存在 / 物品不在其中返回 `{:error, reason}`。
  """
  def take_container_item(room_id, container_instance_id, item_instance_id)
      when is_binary(room_id) and is_binary(container_instance_id) and
             is_binary(item_instance_id) do
    case get_item(room_id, container_instance_id) do
      {:ok, container} ->
        contents = Kantele.World.Container.contents(container)

        case Enum.find(contents, &(&1.id == item_instance_id)) do
          nil ->
            {:error, :not_found}

          instance ->
            remaining = Enum.reject(contents, &(&1.id == item_instance_id))

            case update_item(room_id, container_instance_id, fn c ->
                   Kantele.World.Container.place_contents(c, remaining)
                 end) do
              :ok -> {:ok, instance}
              :error -> {:error, :room_gone}
            end
        end

      :error ->
        {:error, :no_container}
    end
  end

  def take_container_item(_room_id, _container_instance_id, _item_instance_id),
    do: {:error, :bad_args}

  @doc """
  把一件物品实例放入房间内的容器（对应 LPC `put ... in <房间容器>` 的 `move`）。

  容量判定须在房间进程内以**现行内容**为准（`fun` 接收当前内容列表、
  返回 `{:ok, new_contents}` 放行或 `:full` 拒绝），避免命令层快照
  在并发下过期。容器不存在返回 `{:error, :no_container}`。
  """
  def put_into_room_item(room_id, container_instance_id, add_instances, capacity_fun)
      when is_binary(room_id) and is_binary(container_instance_id) and
             is_list(add_instances) and is_function(capacity_fun, 1) do
    add_instances = List.wrap(add_instances)

    case get_item(room_id, container_instance_id) do
      {:ok, container} ->
        contents = Kantele.World.Container.contents(container)

        case capacity_fun.(contents) do
          :full ->
            {:error, :full}

          {:ok, _} ->
            put_into_room_item_checked(
              room_id,
              container_instance_id,
              add_instances,
              capacity_fun
            )

          _other ->
            {:error, :bad_capacity}
        end

      :error ->
        {:error, :no_container}
    end
  end

  def put_into_room_item(_room_id, _container_instance_id, _add_instance, _capacity_fun),
    do: {:error, :bad_args}

  # 检查与写回必须在同一房间进程内原子完成：外层快照检查只是
  # 快速失败，`update_item` 的替换函数内再以现行内容复查
  # （与预检结果不一致按满拒绝并原样返回，调用方保持背包不动）。
  defp put_into_room_item_checked(room_id, container_instance_id, add_instances, capacity_fun) do
    # update_item 的替换函数在房间进程（:sys.replace_state 的 fun 在宿主进程
    # 执行）上下文运行 —— 跨进程信号不能走调用方进程字典（那是静默失效的
    # 幽灵信号，房间侧写永远读不到）。用一次性 Agent 作跨进程载体：
    # 房间侧写入判定，调用方读回；拒绝时实例原样返回，内容列表不被污染。
    {:ok, result_agent} = Agent.start_link(fn -> :undecided end)

    check = fn instance ->
      contents = Kantele.World.Container.contents(instance)

      case capacity_fun.(contents) do
        {:ok, _} ->
          Agent.update(result_agent, fn _ -> :accepted end)
          Kantele.World.Container.place_contents(instance, contents ++ add_instances)

        _ ->
          Agent.update(result_agent, fn _ -> :refused end)
          instance
      end
    end

    result =
      case update_item(room_id, container_instance_id, check) do
        :ok ->
          if Agent.get(result_agent, & &1) == :accepted, do: :ok, else: {:error, :full}

        :error ->
          {:error, :room_gone}
      end

    _ = Agent.stop(result_agent, :normal, 1000)
    result
  rescue
    _ -> {:error, :room_gone}
  catch
    :exit, _ -> {:error, :room_gone}
  end

  # ---- 运行时动态出口增删（对应 LPC `set/delete("exits/<dir>", ...)`） ----
  #
  # `room.exits` 是 `%Kalevala.World.Exit{}` 列表（loader 加载期构建，
  # `Callbacks.exits/1` 直接返回它、`snapshot/1` 也直接读它）。本组函数在运行期
  # 向房间进程 `state.data.exits` 追加/移除出口 → look 与移动立即生效。
  #
  # P7 安全：仅当 handler 主动调用 `set_exit/delete_exit` 时才改数据；没有调用方
  # 时 `room.exits` 原样不动，对全部既有房间零行为变化。

  @doc "房间 struct 是否有指定方向的出口"
  def has_exit?(room, exit_name) when is_binary(exit_name) do
    room
    |> Map.get(:exits)
    |> List.wrap()
    |> Enum.any?(fn exit -> Map.get(exit, :exit_name) == exit_name end)
  end

  def has_exit?(_room, _exit_name), do: false

  @doc "在房间 struct 上设置（或覆盖同方向）动态出口，返回新 struct"
  def put_exit(room, exit_name, target_room_id) when is_binary(exit_name) do
    exit = %Kalevala.World.Exit{
      id: "#{Map.get(room, :id)}:#{exit_name}",
      exit_name: exit_name,
      start_room_id: Map.get(room, :id),
      end_room_id: target_room_id
    }

    kept =
      room
      |> Map.get(:exits)
      |> List.wrap()
      |> Enum.reject(fn e -> Map.get(e, :exit_name) == exit_name end)

    Map.put(room, :exits, [exit | kept])
  end

  @doc "移除房间 struct 上指定方向的出口，返回新 struct"
  def remove_exit(room, exit_name) when is_binary(exit_name) do
    kept =
      room
      |> Map.get(:exits)
      |> List.wrap()
      |> Enum.reject(fn e -> Map.get(e, :exit_name) == exit_name end)

    Map.put(room, :exits, kept)
  end

  def remove_exit(room, _exit_name), do: room

  @doc """
  运行期：在房间进程上设置动态出口（对应 LPC `set("exits/<dir>", target)`）。

  房间进程不存在时返回 `:error`（安全降级，不崩溃）。
  """
  def set_exit(room_id, exit_name, target_room_id) when is_binary(room_id) do
    update_room_data(room_id, fn room -> put_exit(room, exit_name, target_room_id) end)
  end

  def set_exit(_room_id, _exit_name, _target), do: :error

  @doc "运行期：在房间进程上移除动态出口（对应 LPC `delete(\"exits/<dir>\")`）"
  def delete_exit(room_id, exit_name) when is_binary(room_id) do
    update_room_data(room_id, fn room -> remove_exit(room, exit_name) end)
  end

  def delete_exit(_room_id, _exit_name), do: :error

  @doc """
  运行期：移除房间进程上**全部**出口（对应 LPC `delete("exits")`）。

  #913 枯荣 `close_exit()` 用 `here->delete("exits")` 一次性封死整个房间，
  与逐个方向 `delete_exit/2` 不同（LPC 原文就是整表删除）。
  """
  def clear_exits(room_id) when is_binary(room_id) do
    update_room_data(room_id, fn room -> Map.put(room, :exits, []) end)
  end

  def clear_exits(_room_id), do: :error

  @doc "运行期：房间（进程）是否有指定方向出口；无进程返回 false"
  def has_exit_by_id?(room_id, exit_name) when is_binary(room_id) and is_binary(exit_name) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        has_exit?(state.data || %{}, exit_name)

      _ ->
        false
    end
  end

  def has_exit_by_id?(_room_id, _exit_name), do: false

  @doc """
  运行期：读取房间进程上的临时状态（对应 LPC `query_temp/1`）。

  房间进程不存在时返回 `nil`（安全降级，不崩溃）。LPC 的 `set_temp/query_temp`
  只存在于房间对象生命周期内，本实现同样不落库。
  """
  @doc """
  LPC `set("long", ...)` 等价：房间描述可被运行期覆盖。

  房间 state 的 `"long"` 键优先（`tulong/tulong/boat2.c` 的 `do_dao` 砸断桅杆后
  改写房间描述），缺省回静态 `description`（`nil` 表示没有覆盖）。
  写入侧用 `Room.put_state_by_id(room_id, "long", text)`；`Room.LookEvent`
  在渲染 `look` 时优先读它。
  """
  def long_description(%{state: state}) when is_map(state) do
    case Map.get(state, "long") do
      text when is_binary(text) and text != "" -> text
      _other -> nil
    end
  end

  def long_description(_room), do: nil

  def get_state_by_id(room_id, key) when is_binary(room_id) and is_binary(key) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        state = :sys.get_state(pid)
        data = state.data || %{}
        Map.get(Map.get(data, :state, %{}) || %{}, key)

      _ ->
        nil
    end
  end

  def get_state_by_id(_room_id, _key), do: nil

  @doc """
  运行期：房间是否带某个 flag（对应 LPC `environment(me)->query("<flag>")`）。

  房间 flags 由 UCL 的 `flags = [ "no_fight" ... ]` 声明（loader `parse_flags/1`），
  与 `state`（`set("xxx", N)` 的数值属性）分属两条通道。技能/物品动作在
  `do_effect` 里判 `no_fight` 时走本函数；房间进程不存在时返回 `false`
  （安全降级，与 `get_state_by_id/2` 一致）。
  """
  def flag?(room_id, flag) when is_binary(room_id) and is_binary(flag) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        case Map.get(:sys.get_state(pid), :data) do
          %{flags: flags} when is_list(flags) -> flag in flags
          _ -> false
        end

      _ ->
        false
    end
  end

  def flag?(_room_id, _flag), do: false

  @doc "运行期：设置房间临时状态（对应 LPC `set_temp/2`）；无进程返回 `:error`。"
  def put_state_by_id(room_id, key, value) when is_binary(room_id) and is_binary(key) do
    update_room_data(room_id, fn room ->
      room_state = Map.get(room, :state, %{}) || %{}
      Map.put(room, :state, Map.put(room_state, key, value))
    end)
  end

  def put_state_by_id(_room_id, _key, _value), do: :error

  @doc "运行期：删除房间临时状态（对应 LPC `delete_temp/1`）；无进程返回 `:error`。"
  def delete_state_by_id(room_id, key) when is_binary(room_id) and is_binary(key) do
    update_room_data(room_id, fn room ->
      room_state = Map.get(room, :state, %{}) || %{}
      Map.put(room, :state, Map.delete(room_state, key))
    end)
  end

  def delete_state_by_id(_room_id, _key), do: :error

  @doc """
  运行期更新房间 data（A5 `sa` 管理命令经 `Area.refresh_room/3` 使用）。

  房间进程不存在时返回 `:error`，不抛异常；函数只改展示字段，不碰私有状态。
  """
  def update_data(room_id, fun) when is_binary(room_id) and is_function(fun, 1) do
    update_room_data(room_id, fun)
  end

  def update_data(_, _), do: :error

  defp update_room_data(room_id, fun) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        :sys.replace_state(pid, fn state -> %{state | data: fun.(state.data)} end)
        :ok

      _ ->
        :error
    end
  end

  # ---- 座位/玩家清单（对应 LPC seat/present/living） ----

  @doc "房间座位表（对应 LPC qiyuan2 的 `%{black, white, game}`）"
  def get_seats(room), do: Map.get(room.dynamic_exits, :seats, %{})

  @doc "设置座位（落子/入座/开始对弈）"
  def set_seat(room, seat_name, player_info) do
    seats = get_seats(room)

    %{
      room
      | dynamic_exits: Map.put(room.dynamic_exits, :seats, Map.put(seats, seat_name, player_info))
    }
  end

  @doc "移除座位玩家"
  def clear_seat(room, seat_name) do
    seats = get_seats(room)
    %{room | dynamic_exits: Map.put(room.dynamic_exits, :seats, Map.delete(seats, seat_name))}
  end

  # ---- 跨房间同步完善（对应 LPC sync_room/1） ----

  @doc "跨房间同步动态状态（出口/标记/座位/定时器）到同区域房间"
  def sync_room(room, zone_rooms) do
    Enum.reduce(zone_rooms, room, fn other_room, acc ->
      if other_room.zone_id == room.zone_id and other_room.id != room.id do
        # 广播动态出口/标记/座位变更
        send(
          other_room.pid,
          {:room_sync, room.id,
           %{
             dynamic_exits: room.dynamic_exits,
             flags: room.flags
           }}
        )
      end

      acc
    end)
  end

  @doc "房间内物品移入/移出（对应 LPC move_object/2）"
  def move_object(room, item_instance) do
    # 实际由 World.Items 维护实例位置，此处仅作钩子
    room
  end

  @doc """
  Handle requesting picking up an item

  Used in the `Callbacks` protocol.

  Checks if the item has the verb to pick up in a room before allowing.

  If the instance id is `nil` then the event `item_name` is considered and id
  and searched accordingly before checking for the appropriate verb.
  """
  def item_request_pickup(room, context, event, nil) do
    item_instance =
      Enum.find(context.item_instances, fn item_instance ->
        item_instance.id == event.data.item_name
      end)

    case item_instance != nil do
      true ->
        item_request_pickup(room, context, event, item_instance)

      false ->
        {:abort, event, :no_item, nil}
    end
  end

  def item_request_pickup(_room, _context, event, item_instance) do
    item = load_item(item_instance)

    case Verb.has_matching_verb?(item.verbs, :get, %Verb.Context{location: "room"}) do
      true ->
        {:proceed, event, item_instance}

      false ->
        {:abort, event, :missing_verb, item_instance}
    end
  end

  defimpl Kalevala.World.Room.Callbacks do
    require Logger

    alias Kalevala.World.BasicRoom
    alias Kantele.World.DoorState
    alias Kantele.World.Room

    @impl true
    def init(room), do: room

    @impl true
    def initialized(room), do: Room.initialized(room)

    @impl true
    def event(_room, context, event), do: Room.event(context, event)

    @impl true
    def exits(room), do: room.exits

    defp check_guarders(room, context, mover, room_exit) do
      case weapon_gate(room, context, mover, room_exit) do
        {:deny, _} = deny ->
          deny

        :allow ->
          check_guarders_by_direction(room, context, mover, room_exit)
      end
    end

    # GAP #1028 `d/lingxiao/gate.c::valid_leave`：非凌霄城玩家向北出内门时，
    # 若身上装备兵器且闻万夫在场 → 拦下。UCL：
    #   behavior_config = { weapon_gate = { directions=["north"] npc_names=["闻万夫"]
    #                        family="凌霄城" deny="..." } }
    defp weapon_gate(room, context, mover, room_exit) do
      dir = Map.get(room_exit, :exit_name)
      cfg = Map.get(room, :behavior_config) || %{}
      gate = Map.get(cfg, :weapon_gate)

      cond do
        not is_map(gate) ->
          :allow

        dir not in (Map.get(gate, :directions) || []) ->
          :allow

        mover_family(mover) == Map.get(gate, :family) ->
          :allow

        not npc_present?(context, Map.get(gate, :npc_names) || []) ->
          :allow

        not equipped_weapon?(mover) ->
          :allow

        true ->
          {:deny, Map.get(gate, :deny) || "外人入城不得佩带兵刃。"}
      end
    end

    defp check_guarders_by_direction(room, context, mover, room_exit) do
      case guard_direction(room, room_exit) do
        # 该方向不设卡（LPC 的 valid_leave 对这个方向直接 return 1）
        :skip ->
          :allow

        :guard ->
          # LPC `mumen.c::valid_leave` 仅在 `me->query("family")` 存在时才调用
          # 孙婆婆的 `permit_pass`；无门派者直接走 `::valid_leave`。用
          # `require_family = true` 如实表达这道前置门，避免把无门派玩家误拦。
          cfg = Map.get(room, :behavior_config) || %{}

          if Map.get(cfg, :require_family) in [true, "true"] and is_nil(mover_family(mover)) do
            :allow
          else
            check_guarders_for_dir(room, context, mover)
          end
      end
    end

    # LPC 的守卫不是「所有方向都盘查」，而是每个 valid_leave 显式写的：
    #   baituo/damen.c   if (present("men wei") && dir == "north") return guarder->permit_pass(...)
    #   huashan/buwei1.c  if (dir == "south" || !present(guard)) return ::valid_leave;  // 除 south 外全守
    #   huashan/square.c  if (dir == "northeast" || dir == "east" || dir == "north") ...
    # 所以方向规则必须由数据如实表达，不能一律按「全方向」处理。
    defp guard_direction(room, room_exit) do
      dir = Map.get(room_exit, :exit_name)
      cfg = Map.get(room, :behavior_config) || %{}

      cond do
        dirs = Map.get(cfg, :guard_directions) ->
          if dir in dirs, do: :guard, else: :skip

        exempt = Map.get(cfg, :exempt_directions) ->
          if dir in exempt, do: :skip, else: :guard

        true ->
          # 没有方向信息的老数据：保守不拦（fail-open）
          :skip
      end
    end

    defp mover_family(mover) do
      case Map.get(mover.meta || %{}, :family) do
        family when is_map(family) -> Map.get(family, :name)
        family when is_binary(family) -> family
        _ -> nil
      end
    end

    defp npc_present?(context, names) do
      Enum.any?(context.characters || [], fn c ->
        Map.get(c, :name) in names or
          Enum.any?(Map.get(c.meta || %{}, :aliases) || [], &(&1 in names))
      end)
    end

    defp equipped_weapon?(mover) do
      case Map.get(mover.meta || %{}, :combat) do
        %{equipped: equipped} when is_map(equipped) ->
          Enum.any?(equipped, fn {_slot, snap} ->
            is_map(snap) and Map.get(snap, :skill_type) not in [nil, ""]
          end)

        _ ->
          false
      end
    end

    defp check_guarders_for_dir(room, context, mover) do
      # 找房间里的守卫 NPC（有 guarder 配置且 is_guarder? 为 true）
      guarders =
        Enum.filter(context.characters, fn c ->
          Map.get(c.meta, :guarder) && Guarder.is_guarder?(c)
        end)

      Enum.reduce_while(guarders, :allow, fn guarder, acc ->
        case acc do
          :allow ->
            # 构造 permit_pass 参数
            opts = build_guarder_opts(guarder, mover, context)

            case Guarder.permit_pass(opts) do
              {:allow} ->
                {:cont, :allow}

              # #810 LPC `command("sigh"); command("say 去吧，去吧！...")`：
              # 守卫放行时的动作/口白必须广播，不能只放行不说话。
              {:allow, pass_lines} ->
                announce_guarder_pass(room, guarder, mover, pass_lines)
                {:cont, :allow}

              {:deny, msg} ->
                {:halt, {:deny, msg}}
            end

          {:deny, msg} ->
            {:halt, {:deny, msg}}
        end
      end)
    end

    defp build_guarder_opts(guarder, mover, _context) do
      my_family = Map.get(guarder.meta.guarder, :family)
      guest_family = mover.meta.family && Map.get(mover.meta.family, :name)
      guest_born_family = mover.meta.family && Map.get(mover.meta.family, :born_family)

      # LPC: deep_inventory(ob) 里每个 userp 的 family_name 与本人不同就拒绝
      # （背着他派的人上门）。必须用 Map.get/3 而不是 meta.carrying ——
      # PlayerMeta 根本没有 :carrying 字段，直接点取会抛 KeyError，
      # 房间里一旦有守卫就会让每次移动都崩（与 cc0eead 的 get_in 同一类）。
      carried_families =
        mover.meta
        |> Map.get(:carrying, [])
        |> List.wrap()
        |> Enum.filter(&is_map/1)
        |> Enum.map(&Map.get(Map.get(&1, :family) || %{}, :name))
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      msgs = guarder.meta.guarder.msgs || %{}
      stats = Map.get(Map.get(mover, :meta, %{}), :stats) || %{}
      family_meta = Map.get(Map.get(mover, :meta, %{}), :family) || %{}

      %{
        # LPC: if (!living(this_object())) return 1;  守卫倒下就放行。
        # 死亡标记在 meta.combat.dead 上 —— NonPlayerMeta 根本没有 :dead 字段，
        # 写 guarder.meta.dead 会抛 KeyError。这已是同一类错误的第三处
        # （前两处：get_in 读结构体、meta.carrying）。
        living?: not Map.get(Map.get(guarder.meta, :combat) || %{}, :dead, false),
        my_family: my_family,
        guest_family: guest_family,
        guest_born_family: guest_born_family,
        carried_families: carried_families,
        msgs: msgs,
        # #1036 shang_men.c 山东商家出身旁路
        born_family_bypass: Map.get(guarder.meta.guarder, :born_family_bypass),
        # #810 suxingh.c permit_pass 自定义门
        allow_master_ids: Map.get(guarder.meta.guarder, :allow_master_ids),
        min_exp: Map.get(guarder.meta.guarder, :min_exp),
        min_skills: Map.get(guarder.meta.guarder, :min_skills),
        guest_master_id: Map.get(family_meta, :master_id),
        guest_exp: Map.get(stats, :combat_exp, 0),
        guest_skill_levels: Map.get(stats, :skills) || %{}
      }
    end

    defp announce_guarder_pass(room, guarder, mover, pass_lines) do
      npc_name = Map.get(guarder, :name) || "守门人"
      player_name = Map.get(mover, :name) || "你"

      Enum.each(List.wrap(pass_lines), fn line ->
        if is_binary(line) do
          rendered =
            line
            |> String.replace("{npc}", npc_name)
            |> String.replace("{name}", player_name)

          Kantele.World.Room.tell_room(room, String.trim_trailing(rendered) <> "\n")
        end
      end)
    end

    @impl true
    def movement_request(room, context, event, room_exit) do
      # 玩家本人**不在** context.characters 里（那里只有房间生成的 NPC），
      # 必须从事件里取 —— 早期版本用 context.characters 找 mover，玩家恒为 nil，
      # 于是这段（含原有的 guarder 拦截）对玩家从不执行。
      mover =
        Map.get(event.data, :character) ||
          Enum.find(context.characters, &(&1.pid == event.from_pid))

      # A2：`d/city/mudren.c::valid_leave` —— 只有玩家能进华夏地图。
      # 文案逐字对齐 LPC（HIM + NOR，含换行）。
      if area_portal_denied?(room, event, mover) do
        {:abort, event, {:guarder_denied, "\e[1;35m你感觉前方有一种奇异的力场拦住了你的去路。\e[0m\n"}}
      else
        # A2：目标格 Room 按需启动，必须在 Zone.confirm_movement 之前完成，
        # 否则 Movement.Voting 会打到不存在的 room pid。
        if room_exit && Kantele.World.Area.room_id?(room_exit.end_room_id) do
          Kantele.World.Area.ensure_room_started(room_exit.end_room_id)
        end

        # VRM：虚拟迷宫房间（LPC `VIRTUAL_D` 的 `new()`）同理，进门前必须先把
        # 目标房间起起来，否则 `Zone.Movement.handle_voting/1` 的
        # `Room.confirm_movement(event.data.to)` 会 call 到不存在的进程。
        if room_exit && Kantele.World.VirtualMaze.room_id?(room_exit.end_room_id) do
          Kantele.World.VirtualMaze.ensure_room_started(room_exit.end_room_id)
        end

        movement_request_after_area_gate(room, context, event, room_exit, mover)
      end
    end

    defp area_portal_denied?(%{id: "city:mudren"}, %{data: %{exit_name: "enter"}}, mover)
         when is_map(mover) do
      id = to_string(Map.get(mover, :id, ""))
      not String.starts_with?(id, "player:")
    end

    defp area_portal_denied?(_room, _event, _mover), do: false

    defp movement_request_after_area_gate(_room, _context, _event, _room_exit, nil), do: nil

    defp movement_request_after_area_gate(room, context, event, room_exit, mover) do
      guarder_result = check_guarders(room, context, mover, room_exit)

      case guarder_result do
        {:deny, msg} ->
          # 守卫的正文**不在房间数据里**（valid_leave / exit_vetoes 里没有它），
          # 所以角色侧没法像 valid_leave 那样「按房间 id + 方向回查」。
          # Kalevala 的 Movement.handle_request 把 reason 原样塞进 %Voting{},
          # reason 可以是任意项 —— 于是把正文一起带过去。
          {:abort, event, {:guarder_denied, msg || "看来守门的不是打算让你过去。"}}

        :allow ->
          # 带副作用的陷阱（LPC 里那几个不是纯谓词的自定义函数）：
          # 五行迷宫等。判定是纯计算，副作用作为事件下发给角色进程执行。
          case check_traps(room, context, mover, event.data.exit_name) do
            {:block, trap_msg, effects} ->
              dispatch_trap_effects(mover, effects)
              {:abort, event, {:trapped, trap_msg}}

            {:allow, effects} ->
              # 放行**也要下发副作用**：五行迷宫往北是正常移动，但计数 +1
              # 是 LPC valid_leave 的一部分（少下发就会让迷宫永远凑不齐五行）。
              dispatch_trap_effects(mover, effects)
              # 关着的门拦离开（LPC inherit/room.c valid_leave 的继承层
              # 门判定）：在陷阱/守卫之后、veto 之前——6 个覆写
              # valid_leave 且建门的房间全部调 `::valid_leave`，继承层门
              # 检查对每个建门房恒生效，故此处一处收口即全覆盖（顺序
              # 见 §63 二期审计）。判定失败（门表缺失/类型异常）一律放行
              # —— 宁可少拦，不能把玩家锁死在房里（veto 同口径）。
              case check_door(room, event.data.exit_name) do
                {:deny, door_name} ->
                  {:abort, event, {:door_closed, door_name}}

                :allow ->
                  # 阻挡条件（valid_leave）：受 enforce_exit_vetoes 开关灰度，默认关
                  check_vetoes(room, context, mover, room_exit, event)
              end
          end
      end
    end

    # 关门拦截（对应 LPC valid_leave 继承层）：
    #   if (mapp(doors) && !undefinedp(doors[dir]) &&
    #       doors[dir]["status"] & DOOR_CLOSED)
    #       return notify_fail("你必须先把" + doors[dir]["name"] + "打开！\n");
    #
    # **进程内判定**：本回调在房进程内执行，直接读 `room.doors`（loader
    # 播种的运行态门表）；绝不能走 DoorState.doors/1 的 snapshot 读路
    # （`:sys.get_state(self)` 自调死锁）。读异常一律放行（fail-open）。
    defp check_door(room, dir) when is_binary(dir) do
      doors = Map.get(room, :doors, %{})

      case Map.fetch(doors, dir) do
        {:ok, door} when is_map(door) ->
          if DoorState.closed?(door) do
            {:deny, door_plain_name(door)}
          else
            :allow
          end

        _ ->
          :allow
      end
    rescue
      _ -> :allow
    catch
      :exit, _reason -> :allow
    end

    defp check_door(_room, _dir), do: :allow

    # 拦截文案用裸名（角色侧 render 亦会剥色，此处先取裸名双保险）。
    defp door_plain_name(door) when is_map(door) do
      case Map.get(door, :plain_name) do
        name when is_binary(name) and name != "" -> name
        _ -> Map.get(door, :name) || ""
      end
    end

    defp door_plain_name(_door), do: ""

    # valid_leave 那一段（抽成独立函数，好让陷阱能排在它前面）
    defp check_vetoes(room, context, mover, room_exit, event) do
      case check_exit_vetoes(room, context, mover, room_exit.exit_name) do
        {:deny, msg, force_move: target, effects: effects} ->
          # #61 明教迷宫 valid_leave 里自行 move 后 return -1：正文、强制目标与 temp 副作用随 reason 带回
          effects = dispatch_veto_npc_kills(effects, context, mover)
          {:abort, event, {:veto_redirect, msg, target, effects}}

        {:deny, msg, force_move: target} ->
          {:abort, event, {:veto_redirect, msg, target, []}}

        {:deny, msg, effects: effects} ->
          # #62 侠客岛茶室 valid_leave 的 message_vision + 拦阻（无强制位移）
          # #63 屠龙万安寺/岛边守卫的 kill_ob + 拦阻
          effects = dispatch_veto_npc_kills(effects, context, mover)
          {:abort, event, {:veto_text, msg, effects}}

        {:deny, _msg} ->
          # 正文由角色侧回查渲染，理由同 guarder 分支的注释
          {:abort, event, :exit_vetoed}

        {:allow, effects: effects} ->
          effects = dispatch_veto_npc_kills(effects, context, mover)
          dispatch_trap_effects(mover, effects)
          BasicRoom.movement_request(context, event, room_exit)

        :allow ->
          BasicRoom.movement_request(context, event, room_exit)
      end
    end

    # LPC `ob->kill_ob(me)`：由守卫 NPC 进程发起 `combat/attack`（房间进程处理），
    # 与 `Room.CombatEvent` 的其它开战入口完全同构；不把该伪 effect 投给角色进程。
    defp dispatch_veto_npc_kills(effects, context, mover) do
      characters = Map.get(context, :characters) || []

      Enum.each(effects, fn
        {:npc_kill, alias_} ->
          case find_veto_npc(characters, alias_) do
            %{pid: pid} when is_pid(pid) ->
              send(self(), %Kalevala.Event{
                from_pid: pid,
                topic: "combat/attack",
                data: %{name: mover.name, type: "kill"}
              })

            _ ->
              :ok
          end

        _ ->
          :ok
      end)

      Enum.reject(effects, &match?({:npc_kill, _}, &1))
    end

    defp find_veto_npc(characters, alias_) do
      Enum.find(characters, fn char ->
        meta = Map.get(char, :meta) || %{}

        aliases =
          Map.get(meta, :aliases) || Map.get(meta, "aliases") || Map.get(char, :aliases) || []

        alias_ in Enum.map(List.wrap(aliases), &to_string/1) or
          (is_binary(Map.get(char, :name)) and String.downcase(Map.get(char, :name)) == alias_)
      end)
    end

    # ---- 阻挡条件（valid_leave） ----
    #
    # 灰度开关 `config :ex_venture, enforce_exit_vetoes: false`（默认关）。
    # 开启即行为变更：条件为真时拒绝移动并提示 LPC notify_fail 的原文。
    # 求值器无法解析/求值失败一律放行 —— 宁可少拦，不能把玩家锁死在房里。
    # 公开：便于单测直接验证「玩家在场时是否真的被拦」
    @doc """
    valid_leave 阻挡条件判定：返回 `:allow` 或 `{:deny, message}`。

    调用点见 `movement_request/4`。开关 `config :ex_venture, enforce_exit_vetoes`
    （默认关）；条件解析不了/求值失败/方向未限定一律放行。
    """
    # 陷阱：判定纯函数（只读 mover.meta.temp），返回要执行的副作用。
    # 必须放在 check_exit_vetoes **之前** —— 五行迷宫的 west 陷阱在 UCL 里
    # 是一条没有 condition 的 valid_leave（会被 is_nil(condition) 跳过），
    # 而 north 的计数逻辑转换器整段丢了，只能由这里补。
    defp check_traps(room, context, mover, dir) do
      # 房间进程里的 NPC 列表挂在 `context.characters`（Kalevala.World.Room.Private），
      # 不在房间 data struct 上；而守卫类 trap（如 kunming_qinbing_guard /
      # zhongzhou_miaojia_houting）按 `present("...", environment(me))` 需要读在场 NPC。
      # 这里给 trap 一张带 characters 的只读视图，原 room struct 仍供门/出口判定使用。
      trap_room =
        if Map.has_key?(room, :characters) do
          room
        else
          Map.put(room, :characters, Map.get(context, :characters) || [])
        end

      Kantele.World.Trap.dispatch(trap_room, mover, dir)
    end

    # 副作用由角色进程执行 —— meta 只有它能安全地改并落盘
    # （Kantele.Character.Records.save/1）。房间进程只发事件。
    defp dispatch_trap_effects(mover, effects) do
      case {Map.get(mover, :pid), effects} do
        {pid, []} when is_pid(pid) ->
          :ok

        {pid, effects} when is_pid(pid) ->
          send(pid, %Kalevala.Event{
            from_pid: self(),
            topic: "trap/effect",
            data: %{effects: effects}
          })

        _ ->
          Logger.warning("陷阱副作用无法下发：mover 没有 pid（effects=#{inspect(effects)}）")
      end

      :ok
    end

    def check_exit_vetoes(room, context, mover, dir) do
      # #60 衡阳黑沙潭 `d/hengyang/heishatan.c::valid_leave`：
      #   if ((random(dodge) <= 30) && dir=="up") return notify_fail(...);
      #   if ((random(dodge) <= 35) && dir=="up") return notify_fail(...);
      #   if ((random(dodge) <= 40) && dir=="up") return notify_fail(...);
      # LPC 连掷三次 random(dodge)（random(0)==0）；UCL 的三条 valid_leave
      # 只带 message 无 condition，会被 apply_vetoes 跳过，故在此按原序补齐。
      case heishatan_veto(room, mover, dir) do
        {:deny, _} = deny ->
          deny

        :allow ->
          # #56 LPC d/hangzhou/loveroom.c::valid_leave：
          #   if (me->query("id") != query("order_owner")) return 1;
          #   return notify_fail("先用 order end 结束后再走.\n");
          # 依赖房间 state 的 order_owner（非 mover.meta.temp），数据驱动 LpcCondition
          # 无法求值；按房间 id 特化，忠实保留拦阻方向与提示文案。
          case quanzhen_jingxiushi_veto(room, context, mover, dir) do
            {:deny, _} = deny ->
              deny

            :allow ->
              case loveroom_order_veto(room, mover) do
                {:deny, _} = deny ->
                  deny

                :allow ->
                  case kaifeng_vetoes(room, context, mover, dir) do
                    {:deny, _} = deny ->
                      deny

                    :allow ->
                      case jingzhou_vetoes(room, context, mover, dir) do
                        {:deny, _} = deny ->
                          deny

                        :allow ->
                          case mingjiao_vetoes(room, context, mover, dir) do
                            {:deny, _} = deny ->
                              deny

                            :allow ->
                              case xiakedao_vetoes(room, context, mover, dir) do
                                {:deny, _} = deny ->
                                  deny

                                {:allow, _} = allow ->
                                  allow

                                :allow ->
                                  case tulong_vetoes(room, context, mover, dir) do
                                    {:deny, _} = deny ->
                                      deny

                                    {:allow, _} = allow ->
                                      allow

                                    :allow ->
                                      case huashan_vetoes(room, context, mover, dir) do
                                        {:deny, _} = deny ->
                                          deny

                                        {:allow, _} = allow ->
                                          allow

                                        :allow ->
                                          case wudu_vetoes(room, context, mover, dir) do
                                            {:deny, _} = deny ->
                                              deny

                                            {:allow, _} = allow ->
                                              allow

                                            :allow ->
                                              case changan_vetoes(room, context, mover, dir) do
                                                {:deny, _} = deny ->
                                                  deny

                                                {:allow, _} = allow ->
                                                  allow

                                                :allow ->
                                                  case shaolin_vetoes(room, context, mover, dir) do
                                                    {:deny, _} = deny ->
                                                      deny

                                                    {:allow, _} = allow ->
                                                      allow

                                                    :allow ->
                                                      case Application.get_env(
                                                             :ex_venture,
                                                             :enforce_exit_vetoes,
                                                             false
                                                           ) do
                                                        true ->
                                                          vetoes =
                                                            Map.get(room, :exit_vetoes, []) || []

                                                          apply_vetoes(
                                                            vetoes,
                                                            room,
                                                            context,
                                                            mover,
                                                            dir
                                                          )

                                                        _ ->
                                                          :allow
                                                      end

                                                    other ->
                                                      other
                                                  end

                                                other ->
                                                  other
                                              end

                                            other ->
                                              other
                                          end

                                        other ->
                                          other
                                      end

                                    other ->
                                      other
                                  end
                              end
                          end
                      end
                  end
              end
          end
      end
    end

    # #65 五毒教 valid_leave 特化
    defp wudu_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Wudu.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny ->
          deny

        {:allow, _} = allow ->
          allow

        other ->
          other
      end
    rescue
      _ -> :allow
    end

    # #66 长安 valid_leave 特化
    defp changan_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Changan.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny ->
          deny

        {:allow, _} = allow ->
          allow

        other ->
          other
      end
    rescue
      _ -> :allow
    end

    # #67 少林寺 valid_leave 特化
    defp shaolin_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Shaolin.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny ->
          deny

        {:allow, _} = allow ->
          allow

        other ->
          other
      end
    rescue
      _ -> :allow
    end

    # #61 明教 valid_leave 特化（含迷宫传送重定向）。
    defp mingjiao_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Mingjiao.Vetoes.check(room, context, mover, dir) do
        {:redirect, msg, target, effects: effects} ->
          {:deny, msg, force_move: target, effects: effects}

        {:redirect, msg, target} ->
          {:deny, msg, force_move: target}

        other ->
          other
      end
    rescue
      _ -> :allow
    end

    # #62 侠客岛 valid_leave 特化：茶室携食拦阻与密道 out 提示。
    defp xiakedao_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Xiakedao.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny -> deny
        {:allow, _} = allow -> allow
        other -> other
      end
    rescue
      _ -> :allow
    end

    # #63 屠龙 valid_leave 特化：岛边砸船门、万安寺十八金刚/蒙古兵/神箭八雄拦路。
    defp tulong_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Tulong.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny -> deny
        {:allow, _} = allow -> allow
        other -> other
      end
    rescue
      _ -> :allow
    end

    # #64 华山 valid_leave 特化：兵器房竹剑、施戴子守朝阳峰、小筑竹门占位/强制开门、山洞过洞文案。
    defp huashan_vetoes(room, context, mover, dir) do
      case Kantele.World.RoomActions.Huashan.Vetoes.check(room, context, mover, dir) do
        {:deny, _} = deny -> deny
        {:allow, _} = allow -> allow
        other -> other
      end
    rescue
      _ -> :allow
    end

    # #60 黑沙潭向上跃瀑布的三次轻功掷骰（LPC random(dodge) <= 30/35/40）。
    defp heishatan_veto(%{id: "hengyang:heishatan"}, mover, "up") do
      stats = Map.get(Map.get(mover, :meta, %{}), :stats) || %{}
      dodge = Kantele.Character.Stats.skill(stats, "dodge") || 0

      roll = fn -> if dodge > 0, do: :rand.uniform(dodge) - 1, else: 0 end

      cond do
        roll.() <= 30 ->
          {:deny, "你使劲儿一蹦，离瀑布顶还有数丈远就掉了下来，摔的鼻青脸肿。\n"}

        roll.() <= 35 ->
          {:deny, "你奋力一跃，却离瀑布顶还有一丈多远，看来是白费力气。\n"}

        roll.() <= 40 ->
          {:deny, "你纵身而起，离瀑布顶只差一点点了，再加把劲。\n"}

        true ->
          :allow
      end
    end

    defp heishatan_veto(_room, _mover, _dir), do: :allow

    # #59 kaifeng valid_leave vetoes（四个房间的守卫拦截）
    # 分发到各房间的专用 veto 函数，始终生效（不受 enforce_exit_vetoes 开关控制）。
    defp kaifeng_vetoes(room, context, mover, dir) do
      cond do
        Map.get(room, :id) == "kaifeng:hh_damen" and dir == "north" ->
          kaifeng_hh_damen_veto(room, context, mover, dir)

        Map.get(room, :id) == "kaifeng:hh_xiaozhu" and dir == "down" ->
          kaifeng_hh_xiaozhu_veto(room, context, mover, dir)

        Map.get(room, :id) == "kaifeng:hh_zhengting" and dir in ["east", "west", "north"] ->
          kaifeng_hh_zhengting_veto(room, context, mover, dir)

        Map.get(room, :id) == "kaifeng:kaifeng" and dir == "west" ->
          kaifeng_kaifeng_veto(room, context, mover, dir)

        true ->
          :allow
      end
    rescue
      _ -> :allow
    end

    # #59 jingzhou valid_leave vetoes（守门/条件拦截，始终生效）
    # 覆盖：jzyamen south（衙役）、kedian up（店小二 rent_paid）、lcmen east（官兵）、
    # shikuang1/2 southdown/northeast/northup（炸山雷管）、wanghouse north（家丁）、
    # ymzhengting east（凌翰林）、huayuan west/east（管家）、huayuan all dirs（头晕）。
    defp jingzhou_vetoes(room, context, mover, dir) do
      cond do
        Map.get(room, :id) == "jingzhou:jzyamen" and dir == "south" ->
          jingzhou_jzyamen_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:kedian" and dir == "up" ->
          jingzhou_kedian_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:lcmen" and dir == "east" ->
          jingzhou_lcmen_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:shikuang1" and dir in ["southdown", "northeast"] ->
          jingzhou_shikuang1_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:shikuang2" and
            dir in ["southdown", "northeast", "northup"] ->
          jingzhou_shikuang2_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:wanghouse" and dir == "north" ->
          jingzhou_wanghouse_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:ymzhengting" and dir == "east" ->
          jingzhou_ymzhengting_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:huayuan" and dir in ["west", "east"] ->
          jingzhou_huayuan_guarder_veto(room, context, mover, dir)

        Map.get(room, :id) == "jingzhou:huayuan" ->
          jingzhou_huayuan_dizzy_veto(room, context, mover, dir)

        true ->
          :allow
      end
    rescue
      _ -> :allow
    end

    # #59 jingzhou jzyamen south：衙役守门（flat deny，NPC 在场即拦截）
    # LPC d/jingzhou/jzyamen.c::valid_leave：
    #   if (dir == "south" && objectp(present("ya yi", environment(me))))
    #       return notify_fail("衙役齐声喝道：威……武……\n");
    defp jingzhou_jzyamen_veto(%{id: "jingzhou:jzyamen"} = _room, context, _mover, "south") do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "衙役" or "ya yi" in aliases
        end)

      case blocker do
        nil -> :allow
        _ -> {:deny, "衙役齐声喝道：威……武……\n"}
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_jzyamen_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou lcmen east：官兵守门（flat deny）
    # LPC d/jingzhou/lcmen.c::valid_leave：
    #   if (dir == "east" && objectp(present("guan bing", environment(me))))
    #       return notify_fail("官兵一把拦住你，骂道：粮仓重地，岂是你们这些泥腿子随便来得的？\n");
    defp jingzhou_lcmen_veto(%{id: "jingzhou:lcmen"} = _room, context, _mover, "east") do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "官兵" or "guan bing" in aliases
        end)

      case blocker do
        nil -> :allow
        _ -> {:deny, "官兵一把拦住你，骂道：粮仓重地，岂是你们这些泥腿子随便来得的？\n"}
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_lcmen_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou wanghouse north：家丁守门（flat deny）
    # LPC d/jingzhou/wanghouse.c::valid_leave：
    #   if (dir == "north" && objectp(present("jia ding", environment(me))))
    #       return notify_fail("家丁拦住你骂道：什么东西，居然连万老爷的府邸都敢乱闯！\n");
    defp jingzhou_wanghouse_veto(%{id: "jingzhou:wanghouse"} = _room, context, _mover, "north") do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "家丁" or "jia ding" in aliases
        end)

      case blocker do
        nil -> :allow
        _ -> {:deny, "家丁拦住你骂道：什么东西，居然连万老爷的府邸都敢乱闯！\n"}
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_wanghouse_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou ymzhengting east：凌翰林守门（flat deny，非巫师）
    # LPC d/jingzhou/ymzhengting.c::valid_leave：
    #   if (!wizardp(me) && objectp(present("ling tuisi", environment(me))) && dir == "east")
    #       return notify_fail("凌翰林挡住了你：请勿入牢房。\n");
    defp jingzhou_ymzhengting_veto(%{id: "jingzhou:ymzhengting"} = _room, context, _mover, "east") do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "凌翰林" or "ling tuisi" in aliases
        end)

      case blocker do
        nil -> :allow
        _ -> {:deny, "凌翰林挡住了你：请勿入牢房。\n"}
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_ymzhengting_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou huayuan west/east：管家守门（flat deny，非巫师）
    # LPC d/jingzhou/huayuan.c 或 afang.c::valid_leave：
    #   if (!wizardp(me) && objectp(present("guan jia", environment(me))) && (dir == "west" || dir == "east"))
    #       return notify_fail("管家挡住了你：请勿入内宅。\n");
    defp jingzhou_huayuan_guarder_veto(%{id: "jingzhou:huayuan"} = _room, context, _mover, dir)
         when dir in ["west", "east"] do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "管家" or "guan jia" in aliases
        end)

      case blocker do
        nil ->
          # 管家不在场，继续检查头晕（huayuan 所有方向均可能头晕）
          jingzhou_huayuan_dizzy_veto(%{id: "jingzhou:huayuan"}, context, _mover, dir)

        _ ->
          {:deny, "管家挡住了你：请勿入内宅。\n"}
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_huayuan_guarder_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou kedian up：店小二检查 rent_paid（条件拦截）
    # LPC d/jingzhou/kedian.c::valid_leave：
    #   if (! me->query_temp("rent_paid") && dir == "up")
    #       return notify_fail("店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n");
    defp jingzhou_kedian_veto(%{id: "jingzhou:kedian"} = _room, _context, mover, "up") do
      temp = Map.get(Map.get(mover, :meta, %{}), :temp, %{})
      rent_paid = Map.get(temp, "rent_paid")

      cond do
        rent_paid in [nil, false] ->
          {:deny, "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n"}

        true ->
          :allow
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_kedian_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou shikuang1 southdown/northeast：炸山雷管未拔（条件拦截）
    # LPC d/jingzhou/shikuang1.c::valid_leave：
    #   if ((dir == "southdown" || dir == "northeast") && me->query("zha/山") == 1)
    #       return notify_fail("你的雷管还插在那里，想留下来害人吗？\n");
    defp jingzhou_shikuang1_veto(%{id: "jingzhou:shikuang1"} = _room, _context, mover, dir)
         when dir in ["southdown", "northeast"] do
      temp = Map.get(Map.get(mover, :meta, %{}), :temp, %{})
      zha = Map.get(temp, "zha/山")

      cond do
        zha in ["1", 1] -> {:deny, "你的雷管还插在那里，想留下来害人吗？\n"}
        true -> :allow
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_shikuang1_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou shikuang2 southdown/northeast/northup：炸山雷管未拔（条件拦截）
    # LPC d/jingzhou/shikuang2.c::valid_leave：
    #   if ((dir == "southdown" || dir == "northeast") && me->query("zha/山") == 1)
    #   if (dir == "northup" && me->query_temp("zha/山") == 1)
    defp jingzhou_shikuang2_veto(%{id: "jingzhou:shikuang2"} = _room, _context, mover, dir)
         when dir in ["southdown", "northeast"] do
      temp = Map.get(Map.get(mover, :meta, %{}), :temp, %{})
      zha = Map.get(temp, "zha/山")

      cond do
        zha in ["1", 1] -> {:deny, "你的雷管还插在那里，想留下来害人吗？\n"}
        true -> :allow
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_shikuang2_veto(%{id: "jingzhou:shikuang2"} = _room, _context, mover, "northup") do
      temp = Map.get(Map.get(mover, :meta, %{}), :temp, %{})
      zha = Map.get(temp, "zha/山")

      cond do
        zha in ["1", 1] -> {:deny, "你的雷管还插在那里，想留下来害人吗？\n"}
        true -> :allow
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_shikuang2_veto(_room, _context, _mover, _dir), do: :allow

    # #59 jingzhou huayuan all dirs：花园头晕（条件拦截，未喝金波旬花）
    # LPC d/jingzhou/huayuan.c::valid_leave：
    #   if (!(me->query_temp("jinboxunhua")) && !wizardp(me) && userp(me))
    #       message_vision(...摔倒...);
    defp jingzhou_huayuan_dizzy_veto(%{id: "jingzhou:huayuan"} = _room, _context, mover, _dir) do
      temp = Map.get(Map.get(mover, :meta, %{}), :temp, %{})
      jinboxunhua = Map.get(temp, "jinboxunhua")

      cond do
        jinboxunhua in [nil, false] ->
          {:deny, "你突然头晕目旋摔倒在地。\n"}

        true ->
          :allow
      end
    rescue
      _ -> :allow
    end

    defp jingzhou_huayuan_dizzy_veto(_room, _context, _mover, _dir), do: :allow

    # #59 kaifeng hh_damen north：杨成协/蒋四根守门
    # LPC d/kaifeng/hh_damen.c::valid_leave：
    #   if (dir != "north" || !present("yang chengxie") && !present("jiang sigen"))
    #       return ::valid_leave(me, dir);
    #   return guard->permit_pass(me, dir);
    defp kaifeng_hh_damen_veto(%{id: "kaifeng:hh_damen"} = room, context, mover, "north") do
      guarder =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []

          name == "杨成协" or "yang chengxie" in aliases or
            name == "蒋四根" or "jiang sigen" in aliases
        end)

      case guarder do
        nil ->
          :allow

        guarder ->
          opts = build_kaifeng_guarder_opts(guarder, mover)

          case Guarder.permit_pass(opts) do
            {:allow} ->
              :allow

            {:allow, pass_lines} ->
              announce_guarder_pass(room, guarder, mover, pass_lines)
              :allow

            {:deny, msg} ->
              {:deny, msg}
          end
      end
    rescue
      _ -> :allow
    end

    defp kaifeng_hh_damen_veto(_room, _context, _mover, _dir), do: :allow

    # #59 kaifeng hh_xiaozhu down：余鱼同守门（动态 down 出口，由 do_move 创建）
    # LPC d/kaifeng/hh_xiaozhu.c::valid_leave：
    #   if (dir != "down" || !objectp(yu = present("yu yutong", this_object())))
    #       return ::valid_leave(me, dir);
    #   return yu->permit_pass(me, dir);
    defp kaifeng_hh_xiaozhu_veto(%{id: "kaifeng:hh_xiaozhu"} = room, context, mover, "down") do
      guarder =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "余鱼同" or "yu yutong" in aliases
        end)

      case guarder do
        nil ->
          :allow

        guarder ->
          opts = build_kaifeng_guarder_opts(guarder, mover)

          case Guarder.permit_pass(opts) do
            {:allow} ->
              :allow

            {:allow, pass_lines} ->
              announce_guarder_pass(room, guarder, mover, pass_lines)
              :allow

            {:deny, msg} ->
              {:deny, msg}
          end
      end
    rescue
      _ -> :allow
    end

    defp kaifeng_hh_xiaozhu_veto(_room, _context, _mover, _dir), do: :allow

    # #59 kaifeng hh_zhengting east/west/north：文泰来守门
    # LPC d/kaifeng/hh_zhengting.c::valid_leave：
    #   if (dir != "east" && dir != "west" && dir != "north" || !present("wen tailai"))
    #       return ::valid_leave(me, dir);
    #   return wen->permit_pass(me, dir);
    defp kaifeng_hh_zhengting_veto(%{id: "kaifeng:hh_zhengting"} = room, context, mover, dir)
         when dir in ["east", "west", "north"] do
      guarder =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          name == "文泰来" or "wen tailai" in aliases
        end)

      case guarder do
        nil ->
          :allow

        guarder ->
          opts = build_kaifeng_guarder_opts(guarder, mover)

          case Guarder.permit_pass(opts) do
            {:allow} ->
              :allow

            {:allow, pass_lines} ->
              announce_guarder_pass(room, guarder, mover, pass_lines)
              :allow

            {:deny, msg} ->
              {:deny, msg}
          end
      end
    rescue
      _ -> :allow
    end

    defp kaifeng_hh_zhengting_veto(_room, _context, _mover, _dir), do: :allow

    # #59 kaifeng west：张龙/赵虎 flat deny，不调用 permit_pass
    # LPC d/kaifeng/kaifeng.c::valid_leave：
    #   if (dir == "west" && present("zhang long") && living(ob))
    #       return notify_fail("张龙一把拦住你，喝道：衙门重地，怎由闲杂人等随便进出。\n");
    #   if (dir == "west" && present("zhao hu") && living(ob))
    #       return notify_fail("赵虎一把拦住你，喝道：衙门重地，怎由闲杂人等随便进出。\n");
    defp kaifeng_kaifeng_veto(%{id: "kaifeng:kaifeng"}, context, _mover, "west") do
      blocker =
        Enum.find(context.characters || [], fn c ->
          name = Map.get(c, :name)
          aliases = Map.get(Map.get(c, :meta, %{}), :aliases) || []
          living? = not Map.get(Map.get(Map.get(c, :meta, %{}), :combat, %{}), :dead, false)

          living? and
            (name == "张龙" or "zhang long" in aliases or
               name == "赵虎" or "zhao hu" in aliases)
        end)

      case blocker do
        nil ->
          :allow

        guarder ->
          name = Map.get(guarder, :name) || "守门人"
          {:deny, "#{name}一把拦住你，喝道：衙门重地，怎由闲杂人等随便进出。\n"}
      end
    rescue
      _ -> :allow
    end

    defp kaifeng_kaifeng_veto(_room, _context, _mover, _dir), do: :allow

    # 构造 kaifeng 守卫的 permit_pass 参数（hardcode my_family = "红花会"，
    # 因 clone_lib.ucl 中四名 Honghua 守卫均无 meta.guarder.family 配置）。
    defp build_kaifeng_guarder_opts(guarder, mover) do
      guarder_meta = Map.get(guarder, :meta, %{})
      guarder_cfg = Map.get(guarder_meta, :guarder, %{})
      guarder_combat = Map.get(guarder_meta, :combat, %{})

      guest_family =
        case Map.get(Map.get(mover, :meta, %{}), :family) do
          nil -> nil
          fam -> Map.get(fam, :name)
        end

      guest_born_family =
        case Map.get(Map.get(mover, :meta, %{}), :family) do
          nil -> nil
          fam -> Map.get(fam, :born_family)
        end

      carried_families =
        Map.get(mover, :meta, %{})
        |> Map.get(:carrying, [])
        |> List.wrap()
        |> Enum.filter(&is_map/1)
        |> Enum.map(&Map.get(Map.get(&1, :family) || %{}, :name))
        |> Enum.reject(&is_nil/1)
        |> Enum.uniq()

      msgs = Map.get(guarder_cfg, :msgs) || %{}
      stats = Map.get(Map.get(mover, :meta, %{}), :stats) || %{}
      family_meta = Map.get(Map.get(mover, :meta, %{}), :family) || %{}

      %{
        living?: not Map.get(guarder_combat, :dead, false),
        my_family: "红花会",
        guest_family: guest_family,
        guest_born_family: guest_born_family,
        carried_families: carried_families,
        msgs: msgs,
        born_family_bypass: Map.get(guarder_cfg, :born_family_bypass),
        allow_master_ids: Map.get(guarder_cfg, :allow_master_ids),
        min_exp: Map.get(guarder_cfg, :min_exp),
        min_skills: Map.get(guarder_cfg, :min_skills),
        guest_master_id: Map.get(family_meta, :master_id),
        guest_exp: Map.get(stats, :combat_exp, 0),
        guest_skill_levels: Map.get(stats, :skills) || %{}
      }
    end

    # #57 LPC d/quanzhen/jingxiushi.c::valid_leave：
    #   if (! (fam = me->query("family")) || fam["family_name"] != "全真教")
    #       if ((ob = present("liu chuxuan", environment(me))) && living(ob) && dir == "east")
    #           return notify_fail("刘处玄伸手拦住你道：后面是本教祖师清修之地，请止步。\n");
    # 门派判定不在 LpcCondition 支持范围内，按房间 id + 方向特化落地。
    defp quanzhen_jingxiushi_veto(%{id: "quanzhen:jingxiushi"}, context, mover, "east") do
      fam_name =
        case Map.get(mover.meta || %{}, :family) do
          %{name: name} -> name
          name when is_binary(name) -> name
          _ -> nil
        end

      liu_present? =
        Enum.any?(context.characters || [], fn c ->
          Map.get(c, :name) == "刘处玄" or
            "liu chuxuan" in (Map.get(c.meta || %{}, :aliases) || [])
        end)

      if fam_name != "全真教" and liu_present? do
        {:deny, "刘处玄伸手拦住你道：后面是本教祖师清修之地，请止步。\n"}
      else
        :allow
      end
    rescue
      _ -> :allow
    end

    defp quanzhen_jingxiushi_veto(_room, _context, _mover, _dir), do: :allow

    defp loveroom_order_veto(%{id: "hangzhou:loveroom"}, mover) do
      owner = Kantele.World.RoomActions.Hangzhou.Loveroom.Order.owner("hangzhou:loveroom")
      player_id = Map.get(mover, :id)

      if is_binary(owner) and owner == player_id do
        {:deny, "先用 order end 结束后再走.\n"}
      else
        :allow
      end
    rescue
      _ -> :allow
    end

    defp loveroom_order_veto(_room, _mover), do: :allow

    defp apply_vetoes([], _room, _context, _mover, _dir), do: :allow

    defp apply_vetoes([veto | rest], room, context, mover, dir) do
      # direction = "*" 表示不挑方向
      applies? =
        case Map.get(veto, :direction) do
          nil -> true
          "*" -> true
          ^dir -> true
          _ -> false
        end

      all_dirs? = Map.get(veto, :all_dirs) == true

      cond do
        not applies? ->
          apply_vetoes(rest, room, context, mover, dir)

        # 条件缺失 -> 跳过
        is_nil(Map.get(veto, :condition)) ->
          apply_vetoes(rest, room, context, mover, dir)

        # LPC 里本来就拦所有方向（数据侧标了 all_dirs = true）-> 正常执行。
        # 例：厨房里端着汤、妓院里嫖客，都不许离开，与方向无关。
        all_dirs? ->
          evaluate_veto(veto, room, context, mover, dir, rest)

        # 条件不限定方向、又没有 all_dirs 标记 -> 疑似转换器丢了外层守卫。
        # 照此执行会把该房所有出口都拦掉、把人锁死，所以跳过。
        # 见 Kantele.World.LpcCondition.direction_scoped?/1 与
        # scripts/audit_exit_veto_locks.py
        not Kantele.World.LpcCondition.direction_scoped?(Map.get(veto, :condition)) ->
          apply_vetoes(rest, room, context, mover, dir)

        # 条件依赖运行时不存在的数据（如玩家性别）-> 同样不执行，
        # 否则 gender 比较恒真会把人永久拦住
        not Kantele.World.LpcCondition.supported?(Map.get(veto, :condition)) ->
          apply_vetoes(rest, room, context, mover, dir)

        not Kantele.World.LpcCondition.enforceable?(Map.get(veto, :condition)) ->
          # 求值器不支持的形态 -> 跳过这一条，继续看下一条
          apply_vetoes(rest, room, context, mover, dir)

        true ->
          evaluate_veto(veto, room, context, mover, dir, rest)
      end
    end

    defp evaluate_veto(veto, room, context, mover, dir, rest) do
      ctx =
        Kantele.World.ExitVetoContext.build(
          dir: dir,
          me: mover,
          room: room,
          context: context
        )

      case Kantele.World.LpcCondition.check(veto, ctx) do
        {:block, msg} ->
          {:deny, msg || "过不去。"}

        :allow ->
          apply_vetoes(rest, room, context, mover, dir)
      end
    end

    @impl true
    def confirm_movement(_room, context, event),
      do: BasicRoom.confirm_movement(context, event)

    @impl true
    def item_request_drop(_room, context, event, item_instance),
      do: BasicRoom.item_request_drop(context, event, item_instance)

    @impl true
    def load_item(_room, item_instance), do: Room.load_item(item_instance)

    @impl true
    def item_request_pickup(room, context, event, item_instance),
      do: Room.item_request_pickup(room, context, event, item_instance)
  end
end

defmodule Kantele.World.Room.Events do
  @moduledoc false

  use Kalevala.Event.Router

  scope(Kantele.World.Room) do
    module(ContextEvent) do
      event("context/lookup", :call)
    end

    module(CombatEvent) do
      event("combat/attack", :call)
      event("combat/touxi", :call)
      event("combat/aggressive", :call)
      event("skills/learn", :call)
    end

    module(ForwardEvent) do
      event("characters/emote", :call)
      event("characters/move", :call)
      event("commands/delayed", :call)
      event("inventory/list", :call)
    end

    module(LookEvent) do
      event("room/look", :call)
      event("room/item_desc", :call)
    end

    module(HintsEvent) do
      event("room/hints", :call)
    end

    module(MapEvent) do
      event("zone-map/look", :call)
    end

    module(RandomExitEvent) do
      event("room/flee", :call)
      event("room/wander", :call)
    end

    module(SayEvent) do
      event("say/send", :call)
    end

    module(TellEvent) do
      event("tell/send", :call)
    end

    module(ShopRequestEvent) do
      event("shop/list", :call)
      event("shop/buy", :call)
    end

    module(AskRequestEvent) do
      event("characters/ask", :call)
    end

    module(ApprenticeRequestEvent) do
      event("family/apprentice", :call)
    end

    module(DetachRequestEvent) do
      event("family/detach", :call)
    end

    module(ExpellRequestEvent) do
      event("family/expell", :call)
    end

    module(QuestAskRequestEvent) do
      event("quest/ask", :call)
    end

    module(QuestCancelRequestEvent) do
      event("quest/cancel", :call)
    end

    module(GiveRequestEvent) do
      event("room/give", :call)
    end

    module(GiveCharacterRequestEvent) do
      event("room/give_character", :call)
    end

    # 背着的非活体角色交给 NPC（LPC give.c 的角色对象分支）
    module(GiveCarriedCharacterRequestEvent) do
      event("room/give_carried_character", :call)
    end

    module(ForgeAnswerRequestEvent) do
      event("room/forge_answer", :call)
    end

    module(CutRequestEvent) do
      event("room/cut", :call)
    end

    module(FollowRequestEvent) do
      event("room/follow", :call)
    end

    module(WhisperEvent) do
      event("whisper/send", :call)
    end

    module(TeamRequestEvent) do
      event("team/invite", :call)
      event("team/attack", :call)
    end

    module(TeamSwearEvent) do
      event("team_swear/start", :call)
      event("team_swear/answer", :call)
      event("team_swear/finalize", :call)
      event("team_swear/cancel", :call)
    end

    module(AssistRequestEvent) do
      event("assist/request", :call)
    end

    module(FeedRequestEvent) do
      event("room/feed", :call)
    end

    module(StealRequestEvent) do
      event("steal/attempt", :call)
    end

    module(BegRequestEvent) do
      event("beg/attempt", :call)
    end

    module(GuardRequestEvent) do
      event("guard/guard", :call)
      event("guard/cancel", :call)
    end

    module(CheckRequestEvent) do
      event("check/request", :call)
    end

    module(SwearRequestEvent) do
      event("swear/request", :call)
    end

    module(SwearAnswerEvent) do
      event("swear/answer", :call)
      event("swear/cancel", :call)
    end

    module(BrothersBreakEvent) do
      event("brothers/break", :call)
    end

    module(SmashStrikeEvent) do
      event("smash/strike", :call)
    end

    module(EngageRequestEvent) do
      event("engage/request", :call)
    end

    module(EngageAnswerEvent) do
      event("engage/answer", :call)
      event("engage/cancel", :call)
    end

    module(SearchRequestEvent) do
      event("search/attempt", :call)
    end
  end
end

defmodule Kantele.World.Room.NameMatch do
  @moduledoc """
  房间转发用角色名匹配：全名精确或首个词前缀

  双语名（如"店小二 Xiaoer"）允许玩家只输入中文名"店小二"；
  与 Kalevala.Character.matches?/2 的全名精确匹配不同。
  """

  def matches?(character, keyword) when is_binary(keyword) do
    keyword = keyword |> String.downcase() |> String.trim()
    name = character.name |> to_string() |> String.downcase()

    name == keyword or String.starts_with?(name, "#{keyword} ")
  end

  def matches?(_character, _keyword), do: false
end

defmodule Kantele.World.Room.ShopRequestEvent do
  @moduledoc """
  商店请求转发（A10/N2）

  把 `list`/`buy` 转给房间内的 NPC：指名则只找该角色，未指名则广播给
  全场非玩家，由带 goods 的商人应答。

  注：`Context.new/1` 只清空 `inventory`，`meta` 是**完整保留**的（早先这里
  写的「角色被 Trimmed，无法直接看 meta」不成立）。之所以仍用广播而不是
  由房间按 goods 挑人：挑人需要在房间侧复刻 `NpcShopEvent` 的物品名匹配
  （`Item.matches?` + 物品注册表查询），会把「谁卖什么」的判定分散到两处。
  代价是未指名的 `buy` 会被多个商人各答一次，故此处按「一次命令」生成
  `request_id` 透传下去，玩家侧据此只成交一次。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.Combat.StatusTracker

  def call(context, %{topic: topic, data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      requester ->
        # 一次命令一个 request_id，广播给多个商人时共用：玩家侧据此只成交一次
        # （否则同房间两个卖同样货的商人会各扣一次钱，见 taishan:tianjie）。
        data = Map.put(data, :request_id, System.unique_integer([:positive]))
        forward(context, topic, data, requester)
    end
  end

  defp forward(context, topic, %{name: name} = data, requester)
       when is_binary(name) and name != "" do
    Enum.reduce(context.characters, context, fn character, acc ->
      if target?(character, requester) &&
           Kantele.World.Room.NameMatch.matches?(character, name) do
        event(acc, character.pid, self(), topic, %{
          reply_to: requester.pid,
          buyer_id: requester.id,
          buyer_name: requester.name,
          # 与下方广播分支保持同一载荷形状：指名购买时 NPC 侧
          # NpcShopEvent.buy/2 严格匹配 item_name，缺键会 FunctionClauseError
          item_name: Map.get(data, :item_name),
          quantity: Map.get(data, :quantity, 1),
          request_id: Map.get(data, :request_id)
        })
      else
        acc
      end
    end)
  end

  defp forward(context, topic, data, requester) do
    player_ids = MapSet.new(Kantele.Character.Presence.characters(), & &1.id)

    Enum.reduce(context.characters, context, fn character, acc ->
      if target?(character, requester) &&
           not MapSet.member?(player_ids, character.id) do
        event(acc, character.pid, self(), topic, %{
          reply_to: requester.pid,
          buyer_id: requester.id,
          buyer_name: requester.name,
          item_name: Map.get(data, :item_name),
          quantity: Map.get(data, :quantity, 1),
          request_id: Map.get(data, :request_id)
        })
      else
        acc
      end
    end)
  end

  defp target?(character, requester) do
    character.pid != requester.pid and not dead?(character)
  end

  defp dead?(%{status: status, id: id}) when is_binary(status) do
    String.contains?(status, "尸体") or StatusTracker.dead?(id)
  end

  defp dead?(%{id: id}), do: StatusTracker.dead?(id)
  defp dead?(_), do: false
end

defmodule Kantele.World.Room.AskRequestEvent do
  @moduledoc """
  问询转发（A10/N4）：把 `问 <人> <关键词>` 转给对应 NPC
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name, keyword: keyword}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, true} ->
        Enum.reduce(context.characters, context, fn character, acc ->
          if character.pid != requester.pid and
               Kantele.World.Room.NameMatch.matches?(character, name) do
            event(acc, character.pid, self(), "characters/ask", %{
              reply_to: requester.pid,
              asker_id: requester.id,
              asker_name: requester.name,
              # #807 无崖子 ask_zhihuan：LPC 用 environment() 找信物持有者；
              # 房间快照是 ex 唯一能同时看到提问者/其他角色/地面物品的入口，
              # 故把提问者背包随 ask 事件带给 NPC 进程（纯增量字段）。
              asker_inventory: requester.inventory,
              asker_family: Map.get(requester.meta || %{}, :family),
              keyword: keyword
            })
          else
            acc
          end
        end)

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要问谁？\n"})
    end
  end
end

defmodule Kantele.World.Room.ApprenticeRequestEvent do
  @moduledoc """
  拜师转发（A11/N5）：把 `apprentice <人>` 转给对应 NPC，
  是否收徒由 NPC 的 teach 配置决定（NPC 侧应答）。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, true} ->
        Enum.reduce(context.characters, context, fn character, acc ->
          if character.pid != requester.pid and
               Kantele.World.Room.NameMatch.matches?(character, name) do
            event(acc, character.pid, self(), "family/apprentice", %{
              reply_to: requester.pid,
              student_id: requester.id,
              student_name: requester.name,
              # #1044 无名的同门/异门双分支拒绝、地藏王的 born 双分支拒绝：
              # NPC 侧需要玩家的门派/出身，随事件带过去（不查进程状态）。
              student_family: Map.get(requester.meta || %{}, :family),
              student_born_family:
                case Map.get(requester.meta || %{}, :env) do
                  env when is_map(env) ->
                    Map.get(env, :born_family) || Map.get(env, "born_family")

                  _ ->
                    nil
                end
            })
          else
            acc
          end
        end)

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要拜谁为师？\n"})
    end
  end
end

defmodule Kantele.World.Room.DetachRequestEvent do
  @moduledoc """
  叛师转发（A11/N5 + §65 首个匹配改造）：把 `detach <师父>` 转给同房
  **首个**匹配 NPC（对应 LPC `present/2` 只命中一个；旧口径转给全部
  匹配者会产生多回执竞态），是否确为嫡传与惩罚由玩家侧据 NPC 回执
  判定（玩家侧校验）。

  未命中/自指/目标已死时直接向请求者进程发 `family/detach-outcome`
  回执（kind 分流，文案由玩家侧 `DetachEvent.detach_outcome/2` 渲染）；
  命中则转 `family/detach` 给目标进程（NPC 侧回 `family/detach-result`）。

  角色判定：`is_character()` 在 EX 以 meta 形态分发——target 进程为
  玩家/NPC 角色进程时其 meta 含 vitals 或 teach/family 配置——房间
  快照只判 name/id 匹配与存活（快照 vitals 可得时），is_character
  的最终判定由目标进程侧（NpcFamilyEvent 需 teach 或 family 字段）
  与玩家侧 outcome 的 `:no_family` 分支承接。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.DetachCommand

  def call(context, %{data: %{name: name}} = event) do
    requester = Enum.find(context.characters, &(&1.pid == event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {_requester, false} ->
        outcome(context, requester, :not_found, nil)

      {requester, true} ->
        dispatch(context, requester, name)
    end
  end

  defp dispatch(context, requester, name) do
    target =
      context.characters
      |> Enum.reject(&(&1.pid == requester.pid))
      |> Enum.find(&Kantele.World.Room.NameMatch.matches?(&1, name))

    case target do
      nil ->
        # present 落空（含自指被排除后无他者命中）：LPC present(arg) 命中
        # 自己时走 ob==me 分支——请求者自名不在 context.characters 他者
        # 集合内，此处以名字==请求者名补 self 分支
        if self_named?(requester, name) do
          outcome(context, requester, :self, requester)
        else
          outcome(context, requester, :not_found, nil)
        end

      target ->
        if living?(target) do
          event(context, target.pid, self(), "family/detach", %{
            reply_to: requester.pid,
            student_id: requester.id,
            student_name: requester.name
          })
        else
          outcome(context, requester, :dead, target)
        end
    end
  end

  defp self_named?(requester, name) do
    Kantele.World.Room.NameMatch.matches?(requester, name)
  end

  # living 快判定：快照 vitals 可得时判死；不可得（NPC Trim 快照无
  # vitals 字段时）不拦，由回执路径兜底。
  defp living?(%{meta: %{vitals: %{qi: qi, jing: jing}}})
       when is_integer(qi) and is_integer(jing),
       do: qi > 0 or jing > 0

  defp living?(_target), do: true

  defp outcome(context, requester, kind, target) do
    send(requester.pid, %Kalevala.Event{
      from_pid: self(),
      topic: "family/detach-outcome",
      data: %{
        kind: kind,
        target_name: if(target, do: target.name, else: ""),
        target_family: target_family(target)
      }
    })

    context
  end

  # 无 teach 的 NPC family_name 按 LPC query("family/family_name")：
  # NonPlayerMeta.family（框架字段）或 teach.family 皆可得。
  defp target_family(nil), do: nil

  defp target_family(%{meta: meta}) do
    teach_family = get_in(meta, [Access.key(:teach), Access.key(:family)])
    direct = Map.get(meta, :family)

    cond do
      is_binary(teach_family) -> %{name: teach_family}
      is_map(direct) -> direct
      true -> nil
    end
  end

  defp target_family(_target), do: nil

  # 供 DetachEvent 复用：两 family map 门派名相等判定（见 DetachCommand）。
  @doc false
  def same_family_name?(a, b), do: DetachCommand.same_family_name?(a, b)
end

defmodule Kantele.World.Room.ExpellRequestEvent do
  @moduledoc """
  逐出师门转发（LPC `cmds/skill/expell.c`）：师父（玩家）在当前房间指定弟子。

  LPC 四道门依次为「目标存在 / 是生物 / 是玩家 / 是我的弟子」。房间上下文
  只含角色（无独立物品对象）：目标不存在对应首门，NPC 对应「不是玩家」门；
  「不是生物」在本层不可达。校验通过后广播两种文案之一（取决于弟子是否已有
  `pending/detach`），再把惩罚事件投递到弟子自己的角色进程。
  `tell_object(ob, ...)` 由玩家侧 `ExpellEvent` 渲染，房间层不重复投递通知。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room.NameMatch

  def call(context, %Kalevala.Event{from_pid: from_pid, data: %{name: name}}) do
    requester = Enum.find(context.characters, &(&1.pid == from_pid))

    cond do
      is_nil(requester) ->
        context

      not is_binary(name) or name == "" ->
        render(context, requester.pid, CommandView, "text", %{
          text: "你要将谁逐出师门？\n"
        })

      true ->
        target =
          Enum.find(context.characters, fn character ->
            character.pid != requester.pid and NameMatch.matches?(character, name)
          end)

        resolve_target(context, requester, target)
    end
  end

  def call(context, _event), do: context

  defp resolve_target(context, requester, nil) do
    # LPC `!arg || !ob = present(arg, environment(me))` 共用同一句 notify_fail。
    render(context, requester.pid, CommandView, "text", %{
      text: "你要将谁逐出师门？\n"
    })
  end

  defp resolve_target(context, requester, target) do
    cond do
      not match?(%PlayerMeta{}, target.meta) ->
        # LPC: NPC 通过 is_character 门，但过不了 userp 门。房间快照不保证带
        # :is_npc 字段，按 PlayerMeta/NonPlayerMeta 判定才是本项目真实契约。
        render(context, requester.pid, CommandView, "text", %{
          text: "你只能开除玩家所扮演的人物。\n"
        })

      not Family.is_apprentice_of?(requester.meta.family, target.meta.family) ->
        render(context, requester.pid, CommandView, "text", %{
          text: "这个人不是你的弟子。\n"
        })

      true ->
        master_family = Family.name(requester.meta.family)
        student_family = Family.name(target.meta.family)
        pending_detach? = truthy?(Map.get(target.meta.temp || %{}, "pending/detach"))

        template =
          if pending_detach? do
            "\n$N痛心的对$n说：唉！你若能呆在我#{student_family}，何等有前途？罢了！罢了！\n"
          else
            "\n$N对着$n说道：从今天起，你再也不是我#{master_family}的弟子了，你走吧！\n"
          end

        context
        |> broadcast(requester, target, template)
        |> event(target.pid, self(), "family/expell-apply", %{
          family_name: student_family,
          master_name: requester.name,
          pending_detach: pending_detach?
        })
    end
  end

  # message_vision 的 $N/$n 分流：行动者看「你 $n」，目标看「$N 你」，旁观者看姓名。
  defp broadcast(context, requester, target, template) do
    Enum.reduce(context.characters, context, fn character, acc ->
      n = if character.pid == requester.pid, do: "你", else: requester.name
      m = if character.pid == target.pid, do: "你", else: target.name

      text =
        template
        |> String.replace("$N", n)
        |> String.replace("$n", m)

      render(acc, character.pid, CommandView, "text", %{text: text})
    end)
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true
end

defmodule Kantele.World.Room.QuestAskRequestEvent do
  @moduledoc """
  请求任务转发：把 `ask_quest <人>` 转给对应 NPC，
  NPC 侧按 quest 配置决定是否发布任务。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, true} ->
        Enum.reduce(context.characters, context, fn character, acc ->
          if character.pid != requester.pid and
               Kantele.World.Room.NameMatch.matches?(character, name) do
            event(acc, character.pid, self(), "quest/ask", %{
              reply_to: requester.pid,
              asker_id: requester.id,
              asker_name: requester.name
            })
          else
            acc
          end
        end)

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要向谁请求任务？\n"})
    end
  end
end

defmodule Kantele.World.Room.QuestCancelRequestEvent do
  @moduledoc """
  取消任务转发：把 `cancel_quest <人>` 转给对应 NPC，
  NPC 侧取消该 NPC 发布的任务。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, true} ->
        Enum.reduce(context.characters, context, fn character, acc ->
          if character.pid != requester.pid and
               Kantele.World.Room.NameMatch.matches?(character, name) do
            event(acc, character.pid, self(), "quest/cancel", %{
              reply_to: requester.pid,
              asker_id: requester.id,
              asker_name: requester.name
            })
          else
            acc
          end
        end)

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要向谁取消任务？\n"})
    end
  end
end

defmodule Kantele.World.Room.GiveRequestEvent do
  @moduledoc """
  赠送转发（Batch 5）：把 `give` 的 `room/give` 事件中的目标按名字解析，
  向目标进程发 `characters/give` 并回带赠与人信息；目标找不到时直接提示。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))
    target_name = Map.get(data, :target)

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要给谁什么东西？\n"})

      {requester, true} ->
        case find_target(context, requester, target_name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

          target ->
            event(context, target.pid, self(), "characters/give", %{
              item_instance: data.item_instance,
              item_name: data.item_name,
              from_id: data.from_id,
              from_name: data.from_name,
              # #54 阿凡提 accept_object：score < 100 才加江湖阅历
              from_score: Map.get(Map.get(requester.meta, :stats) || %{}, :score, 0),
              # #56 杭州监工 accept_object：欠货赔款门（job/hz_cuprum_ore）
              from_job_hz_cuprum_ore:
                Map.get(Map.get(requester.meta, :marks) || %{}, "job/hz_cuprum_ore", 0),
              # #57 全真小贩 accept_object：问药临时标记（tmark/药）
              from_temp_tmark_yao: Map.get(Map.get(requester.meta, :temp) || %{}, "tmark/药"),
              # #992 洪七公 accept_object：透传赠予者性氏/帮派/情侣/已学标记
              from_gender: Map.get(data, :from_gender),
              from_family_name: Map.get(data, :from_family_name),
              from_couple_id: Map.get(data, :from_couple_id),
              from_can_learn_hong_xiaoyaoyou: Map.get(data, :from_can_learn_hong_xiaoyaoyou) || 0,
              # #995 简长老破布升袋：赠予者帮派等级/贡献/临时标记（缺则 Gate 4 恒拒）
              from_family_beggarlvl: Map.get(data, :from_family_beggarlvl) || 0,
              from_gongxian: Map.get(data, :from_gongxian) || 0,
              from_temp_have_cloth: Map.get(data, :from_temp_have_cloth) || 0,
              from_temp_newtitle: Map.get(data, :from_temp_newtitle),
              # 血刀老祖/其它 accept：赠予者师父 id（缺则嫡传分台词恒走非嫡传）
              from_master_id: Map.get(data, :from_master_id),
              # 玩家背包扩展格数（乾坤石判定「升级」还是「报价」用）
              bag_extra: Map.get(data, :bag_extra) || 0,
              # 巫师打造折扣（LPC moye.c wizardp 分支）
              wizard: Map.get(data, :wizard) || false,
              # #64 华山李铁嘴 accept_object：marks/李[234] 伪造书信状态机
              from_temp_marks_li: Map.get(data, :from_temp_marks_li) || 0,
              from_temp_marks_li2: Map.get(data, :from_temp_marks_li2) || 0,
              from_temp_marks_li3: Map.get(data, :from_temp_marks_li3) || 0,
              from_temp_marks_li4: Map.get(data, :from_temp_marks_li4) || 0,
              reply_to: requester.pid
            })
        end
    end
  end

  defp find_target(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end
end

defmodule Kantele.World.Room.GiveCharacterRequestEvent do
  @moduledoc """
  跟随者转让转发（Task #1297）：把 `give` 的 `room/give_character` 事件中的目标
  按名字解析，向目标进程发 `characters/give_character` 并回带跟随者与赠与人
  信息；目标找不到时直接提示。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))
    target_name = Map.get(data, :target)

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要给谁什么东西？\n"})

      {requester, true} ->
        case find_target(context, requester, target_name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

          target ->
            event(context, target.pid, self(), "characters/give_character", %{
              follower: data.follower,
              from_id: data.from_id,
              from_name: data.from_name,
              reply_to: requester.pid
            })
        end
    end
  end

  defp find_target(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end
end

defmodule Kantele.World.Room.GiveCarriedCharacterRequestEvent do
  @moduledoc """
  把**背着的非活体角色**交给 NPC（对应 LPC `cmds/std/give.c::do_give` 里
  `obj` 是角色对象的那条路径）。

  LPC 原文：

      if (living(obj))
      {
          tell_object(me, "天哪！你怎么连活人生意也做？\\n");
          return 0;
      }
      ...
      message_vision("$N拿出" + obj->short() + "给$n。\\n", me, who);
      r = who->accept_object(me, obj);

  与 `GiveCharacterRequestEvent`（跟随者转让，Task #1297）的区别：
  后者传的是 `meta.followers` 里的跟随者（人不离身，只换领袖），本事件
  传的是 `meta.carrying` 里被背着的人（要真正转移环境）。

  目标 NPC 必须是**活体**（LPC `give.c` 早退：`if (!living(who)) return
  notify_fail("你还是得等人家醒了再说吧。\\n")`）。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.Carry
  alias Kantele.Character.CommandView

  def call(context, %{data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))
    target_name = Map.get(data, :target)

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要给谁什么东西？\n"})

      {requester, true} ->
        case find_target(context, requester, target_name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

          target ->
            event(context, target.pid, self(), "characters/accept_character", %{
              carried: data.carried,
              from_id: data.from_id,
              from_name: data.from_name,
              reply_to: requester.pid
            })
        end
    end
  end

  # LPC `present(target, environment(me))` + `living(who)`：
  # 排除请求者自己、排除非活体、排除正被别人背着的人。
  defp find_target(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Carry.living?(character) and
        not Carry.carried?(Map.get(character, :id)) and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end
end

defmodule Kantele.World.Room.ForgeAnswerRequestEvent do
  @moduledoc """
  forge 品类选择转发：把 `answer` 命令的 `room/forge_answer` 事件中的目标
  （莫邪）按名字解析，向目标进程发 `forge/answer` 并回带玩家信息；目标找不到时
  直接提示。对应 LPC moye.c `do_answer` 作为 moye 的 `answer` 动作。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))
    target_name = Map.get(data, :target)

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要回答谁？\n"})

      {requester, true} ->
        case find_target(context, requester, target_name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{
              text: "这里没有这个人。\n"
            })

          target ->
            event(context, target.pid, self(), "forge/answer", %{
              type: data.type,
              from_id: data.from_id,
              from_name: data.from_name,
              reply_to: requester.pid
            })
        end
    end
  end

  defp find_target(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end
end

defmodule Kantele.World.Room.FeedRequestEvent do
  @moduledoc """
  喂养转发：把 `feed` 的 `room/feed` 事件中的目标按名字解析，
  向目标NPC发 `characters/feed`。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: data} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))
    target_name = Map.get(data, :name)

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你要喂养谁？\n"})

      {requester, true} ->
        case find_target(context, requester, target_name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

          target ->
            event(context, target.pid, self(), "characters/feed", %{
              feeder_id: requester.id,
              feeder_name: requester.name,
              reply_to: requester.pid
            })
        end
    end
  end

  defp find_target(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end
end

defmodule Kantele.World.Room.CutRequestEvent do
  @moduledoc """
  解剖转发（`cmds/std/cut.c`）：把 `cut` 的 `room/cut` 事件按名字解析目标：

  - 角色型尸体：应用 cut.c 前置守卫（割自己 / 活人），把 `characters/cut`
    转给尸体进程做 do_cut（部位校验 + 产物入包）；
  - 物品型可割物（猪尸 pigdie / 再割产物 / 物品尸体）：房间内本地执行
    `Cutable.outcome`，回写 been_cut 后经 `cut/result` 回执玩家
    （统一口径：产物入包 / 落地面由玩家侧 CutEvent 处置）。

  角色目标优先；无角色命中才找物品（二者同名时 LPC present 先角色后物）。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat.StatusTracker
  alias Kantele.Item.Cutable
  alias Kantele.World.Room.NameMatch

  def call(context, %{data: data} = event) do
    requester = Enum.find(context.characters, &(&1.pid == event.from_pid))
    name = Map.get(data, :name)

    cond do
      requester == nil -> context
      not is_binary(name) or name == "" -> not_found(context, requester)
      true -> dispatch(context, requester, name, data)
    end
  end

  defp not_found(context, requester) do
    render(context, requester.pid, CommandView, "text", %{text: "你附近没有这样东西。\n"})
  end

  defp dispatch(context, requester, name, data) do
    case find_target(context.characters, name) do
      nil -> dispatch_item(context, requester, name, data)
      target -> guarded_character(context, requester, target, data)
    end
  end

  defp guarded_character(context, requester, target, data) do
    cond do
      target.pid == requester.pid ->
        render(context, requester.pid, CommandView, "text", %{text: "割自己？你有毛病啊？\n"})

      not dead?(target) ->
        render(context, requester.pid, CommandView, "text", %{text: "活人你也敢割，找打么。\n"})

      true ->
        event(context, target.pid, self(), "characters/cut", %{
          part: Map.get(data, :part),
          name: target.name,
          id: target.id,
          requester_id: requester.id,
          requester_name: requester.name,
          weapon_skill_type: Map.get(data, :weapon_skill_type),
          weapon_name: Map.get(data, :weapon_name),
          skills: Map.get(data, :skills),
          force: Map.get(data, :force),
          auto_get: Map.get(data, :auto_get) == true,
          reply_to: requester.pid
        })
    end
  end

  # ---- 物品型可割物：房间内本地 do_cut ----

  defp dispatch_item(context, requester, name, data) do
    case find_cut_item(context, name) do
      nil -> not_found(context, requester)
      instance -> cut_item(context, requester, instance, data)
    end
  end

  # 物品目标定位：先取可割来源（无 parts 的物品跳过），再按物品定义名/
  # 来源名做 NameMatch 口径匹配（切勿误中普通地面物品）。
  defp find_cut_item(context, name) do
    Enum.find(context.item_instances, fn instance ->
      case Kantele.World.Corpse.cut_source(instance) do
        nil -> false
        source -> cut_name_matches?(source.name, name) or cut_item_matches?(instance, name)
      end
    end)
  end

  defp cut_item_matches?(instance, name) do
    item = Kantele.World.Item.fetch(instance.item_id)
    Kantele.World.Item.matches?(item, name)
  end

  defp cut_name_matches?(source_name, name) when is_binary(source_name) do
    keyword = name |> String.downcase() |> String.trim()
    lowered = String.downcase(source_name)
    lowered == keyword or String.starts_with?(lowered, "#{keyword} ")
  end

  defp cut_name_matches?(_, _), do: false

  defp cut_item(context, requester, instance, data) do
    cut_part = Map.get(data, :part)
    source = Kantele.World.Corpse.cut_source(instance)

    cond do
      cut_part == "?" ->
        item_list_message(context, requester, source)

      true ->
        item_do_cut(context, requester, instance, source, cut_part, data)
    end
  end

  defp item_opts(requester, source, data) do
    %{
      requester_name: requester.name,
      source_name: source.name,
      source_id: source.id,
      default_clone: source.default_clone,
      no_cut: source.no_cut,
      weapon_skill_type: Map.get(data, :weapon_skill_type),
      weapon_name: Map.get(data, :weapon_name),
      skill: Map.get(data, :skills) || %{},
      force: Map.get(data, :force) || 0
    }
  end

  defp item_do_cut(context, requester, instance, source, part_id, data) do
    opts = item_opts(requester, source, data)

    case Cutable.outcome(source.parts, source.been_cut, part_id, opts) do
      {:grant, grant} ->
        item_grant(context, requester, instance, source, grant, data)

      {:error, text} ->
        item_reply(context, requester, text)

      {:error_force, part_name} ->
        text =
          "\e[37m#{requester.name}\e[37m举起手来，对着#{source.name}\e[37m的#{part_name}\e[37m一掌砍了下去，结果被震的「哇哇」怪叫了两声。\n\e[0m"

        context
        |> broadcast_scene(requester.name, source.name, text)
        |> item_reply(requester, "\e[1;33m好好练练内功再来吧。\n\e[0m")
    end
  end

  defp item_grant(context, requester, instance, source, grant, data) do
    auto_get = Map.get(data, :auto_get) == true

    # 原地回写 context 快照（事件处理结束后框架保存房间 state）：与
    # decayed/update_item 同路径，无跨进程自锁风险。
    context = append_cut_been_cut(context, instance, grant.source_cut)

    context =
      context
      |> broadcast_scene(requester.name, source.name, grant.scene)
      |> maybe_broadcast_pickup(requester, grant, auto_get)

    event(context, requester.pid, self(), "cut/result", %{
      kind: :grant,
      scene: grant.scene,
      item_id: grant.item_id,
      unit: grant.unit,
      part_name: grant.part_name,
      auto_get: auto_get,
      product_meta: grant.product_meta
    })
  end

  defp maybe_broadcast_pickup(context, requester, grant, true) do
    broadcast_scene(
      context,
      requester.name,
      nil,
      "#{requester.name}拣起一#{grant.unit}#{grant.part_name}。\n"
    )
  end

  defp maybe_broadcast_pickup(context, _requester, _grant, _), do: context

  defp append_cut_been_cut(context, instance, source_cut) do
    new_instances =
      Enum.map(context.item_instances, fn current ->
        if current.id == instance.id,
          do: Kantele.World.Corpse.cut_append_been_cut(current, source_cut),
          else: current
      end)

    # 框架 handle_info 只保存 context.data，不保存 item_instances；
    # 必须经 {:update_items, _} 通道回写房间进程状态（独立进程发送，
    # GenServer 循环内处理，避免 self() 内 :sys.replace_state 自锁）。
    room_pid = self()

    spawn(fn ->
      try do
        Kalevala.World.Room.update_items(room_pid, new_instances)
      rescue
        _ -> :ok
      end
    end)

    context
  end

  defp item_reply(context, requester, text) do
    event(context, requester.pid, self(), "cut/result", %{kind: :text, text: text})
  end

  defp item_list_message(context, requester, source) do
    ids = Cutable.available_parts(source.parts, source.been_cut, source.no_cut)

    text =
      case ids do
        [] ->
          "#{source.name}已经没什么可以下刀的地方了。\n"

        ids ->
          rows =
            Enum.map_join(ids, "", fn id ->
              name = Cutable.part_name(Map.get(source.parts, id)) || id
              String.pad_trailing(name, 20) <> "(#{id})\n"
            end)

          "#{source.name}有以下部位可以割下来。\n#{rows}"
      end

    item_reply(context, requester, text)
  end

  # message_vision 三视角：$N/$n 已预替换为具体姓名（施术者看「你…」），
  # 物品型来源无自身视角。文本含空白前缀时保持 LPC 原样（逐角色同发）。
  defp broadcast_scene(context, requester_name, source_name, text) do
    Enum.reduce(context.characters, context, fn character, acc ->
      seen =
        if character.name == requester_name,
          do: replace_actor(text, requester_name),
          else: text

      seen = if source_name, do: replace_source(seen, source_name), else: seen
      render(acc, character.pid, CommandView, "text", %{text: seen})
    end)
  end

  defp replace_actor(text, name) do
    String.replace(text, name, "你", global: false)
  end

  defp replace_source(text, name) do
    String.replace(text, name, "你", global: false)
  end

  defp find_target(characters, name) when is_binary(name) and name != "" do
    Enum.find(characters, fn character ->
      Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end

  defp find_target(_characters, _name), do: nil

  defp dead?(%{status: status, id: id}) when is_binary(status) do
    String.contains?(status, "尸体") or StatusTracker.dead?(id)
  end

  defp dead?(%{id: id}), do: StatusTracker.dead?(id)
  defp dead?(_), do: false
end

defmodule Kantele.World.Room.FollowRequestEvent do
  @moduledoc """
  跟随转发（Batch 5）：把 `follow` 的 `room/follow` 事件中的目标按名字解析。
  找到后同时通知目标（登记跟随者）与请求者（设置 leader），找不到时提示。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{
          text: "指令格式：follow <某人>|none。\n"
        })

      {requester, true} ->
        case find_target(context, requester, name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有 #{name}。\n"})

          target ->
            context
            |> event(target.pid, self(), "follow/register", %{
              follower: %{id: requester.id, pid: requester.pid, name: requester.name},
              reply_to: requester.pid
            })
            |> event(requester.pid, self(), "follow/set-leader", %{
              leader: %{id: target.id, pid: target.pid, name: target.name}
            })
        end
    end
  end

  defp find_target(context, requester, name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.TeamRequestEvent do
  @moduledoc """
  队伍房间转发（Batch 6）：

  - `team/invite`：把组队邀请按名字解析到同房目标，向目标发 `team/invite-request`
  - `team/attack`：队长全队攻击，为每位队员与目标建立战斗
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: target_name, team: team}} = event) do
    requester = Enum.find(context.characters, &(&1.pid == event.from_pid))

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {_requester, false} ->
        context

      {requester, true} ->
        # LPC team/kill.c：过滤出同房间、存活且在线的队员（能听到队长号令者）
        audible =
          Enum.filter(team, fn member ->
            Enum.any?(context.characters, fn c -> c.pid == member.pid end)
          end)

        cond do
          # 没人能听号令
          Enum.empty?(audible) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "你这个队伍中现在没有人能够听你的号令，还是靠自己吧。\n"
            })

          # 房间禁止动手（flags 含 "no_fight"）
          no_fight?(context) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "这里不能战斗。\n"
            })

          true ->
            target =
              Enum.find(context.characters, fn character ->
                character.pid != requester.pid and
                  Kantele.World.Room.NameMatch.matches?(character, target_name)
              end)

            cond do
              is_nil(target) ->
                render(context, requester.pid, CommandView, "text", %{
                  text: "你想攻击谁？\n"
                })

              not living_character?(target) or dead?(target) ->
                render(context, requester.pid, CommandView, "text", %{
                  text: "看清楚了，那不是活人！\n"
                })

              target.pid == requester.pid ->
                render(context, requester.pid, CommandView, "text", %{
                  text: "什么？你要自杀也不要叫上这么多人啊！\n"
                })

              teammate?(team, target) ->
                render(context, requester.pid, CommandView, "text", %{
                  text: "你想攻击队伍中的人？好像没人会听你的话。\n"
                })

              true ->
                do_team_attack(context, requester, target, audible)
            end
        end
    end
  end

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你想和谁成为伙伴？\n"})

      {requester, true} ->
        case find_target(context, requester, name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有 #{name}。\n"})

          target ->
            context
            |> event(target.pid, self(), "team/invite-request", %{
              leader: %{id: requester.id, pid: requester.pid, name: requester.name}
            })
            |> render(requester.pid, CommandView, "text", %{text: "你邀请#{target.name}加入你的队伍。\n"})
        end
    end
  end

  # LPC team/kill.c：全队协同攻击。message_vision 喊杀 + 战斗宣言 + 双方互记
  # 敌人（kill 语义，触发 Combat.enemies 与 PK 标记 want_kill/killer）。
  defp do_team_attack(context, requester, target, audible) do
    # 1. message_vision 喊杀（随机 3 种台词，全房间可见）
    context = team_kill_shout(context, requester, target)

    # 2. 战斗宣言：全队成员（除领袖外）看到「你和大家一起跟着…冲了上去」
    Enum.each(audible, fn member ->
      if member.pid != requester.pid do
        render(context, member.pid, CommandView, "text", %{
          text: "你和大家一起跟着#{requester.name}冲了上去，围着#{target.name}就是一顿乱砍。\n"
        })
      end
    end)

    # 3. 双方互记为敌人，以 "kill" 语义开战 → Combat.enemies + PK 标记
    Enum.reduce(audible, context, fn member, acc ->
      acc
      |> team_start_combat(member, target, "kill")
      |> team_start_combat(target, member, "kill")
    end)
  end

  # GAP #912：`rude` 一并下传。LPC `feature/coagent.c` 的「好个<rude>！你也来添乱？」
  # 用 `RANK_D->query_rude(ob)` 现算，而帮手进程只拿得到 ref（无 gender/class/age），
  # 故在房间侧（持有发起方完整快照）先算好随 ref 带走。
  defp team_start_combat(context, initiator, target, type) do
    event(context, target.pid, self(), "combat/start", %{
      enemy: Map.put(ref(initiator), :rude, Kantele.World.NpcActions.Helpers.rude(initiator)),
      initiator_id: initiator.id,
      type: type
    })
  end

  defp team_kill_shout(context, requester, target) do
    requester_name = requester.name
    target_name = target.name
    rude = Kantele.World.NpcActions.Helpers.rude(requester)

    {tmpl, has_target_slot} =
      if Map.get(target.attributes || %{}, "can_speak") == true and
           Map.get(target.attributes || %{}, "not_living") != true do
        if :rand.uniform(3) > 1 do
          {
            "\n$N大声喊道：“大家上啊，对付$n这种人不必讲究什么江湖道义！”\n\n",
            true
          }
        else
          {
            "\n$N扯着嗓子喊道：“大家并肩子上啊！一起除掉$n这#{rude}！”\n\n",
            true
          }
        end
      else
        {
          "\n$N一挥手，喝道：“灭了这畜生！”\n\n",
          false
        }
      end

    # message_vision：按收信人替换 $N / $n（你/对方名字），再广播全房间
    Enum.reduce(context.characters, context, fn char, acc ->
      text =
        cond do
          char.pid == requester.pid ->
            if has_target_slot do
              String.replace(String.replace(tmpl, "$N", "你"), "$n", target_name)
            else
              String.replace(tmpl, "$N", "你")
            end

          char.pid == target.pid and has_target_slot ->
            String.replace(String.replace(tmpl, "$N", requester_name), "$n", "你")

          true ->
            if has_target_slot do
              String.replace(String.replace(tmpl, "$N", requester_name), "$n", target_name)
            else
              String.replace(tmpl, "$N", requester_name)
            end
        end

      render(acc, char.pid, CommandView, "text", %{text: text})
    end)
  end

  defp living_character?(character) do
    meta = character.meta || %{}

    match?(%Kantele.Character.PlayerMeta{}, meta) or
      match?(%Kantele.Character.NonPlayerMeta{}, meta)
  end

  defp dead?(character) do
    case character.status do
      nil -> false
      status when is_binary(status) -> String.contains?(status, "尸体")
      _ -> false
    end
  end

  defp teammate?(team, target) do
    Enum.any?(team, fn member -> member.id == target.id or member.pid == target.pid end)
  end

  # 房间是否禁止动手（flags 含 "no_fight"）
  defp no_fight?(context) do
    case context.data do
      %{flags: flags} when is_list(flags) -> "no_fight" in flags
      _ -> false
    end
  end

  defp ref(character),
    do: %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}

  defp find_target(context, requester, name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.TeamSwearEvent do
  @moduledoc """
  队伍结义（LPC `cmds/std/team/swear.c` 全量移植）。

  跨角色状态机放房间层，accept 列表存队长 `meta.temp`（忠实 LPC
  `ob->query_temp("pending/team_swear/accept")`）：

  - `team_swear/start`（队长）：全队合法性校验（同房间/living/playerp/
    not fighting/无 league）→ message_vision 提议 → 给队长发 pending、
    给每个成员发 request（提示 right/refuse）
  - `team_swear/answer`（成员 right/refuse）：ob 在场/living 校验 →
    同意文案随机 8 种 / 拒绝文案 message_vision → 转发队长累积 accept
  - `team_swear/finalize`（队长，全员同意后）：二次校验 + base 计算 +
    create_league + rumor 广播 + 全员 joined
  - `team_swear/cancel`（队长）：取消喊话 + 全员清 pending

  EX 与 LPC 差异：LPC 用 `pending/answer/<id>/right|refuse` 绑定回调，
  EX 走 `right/refuse` 命令 + `team_swear/answer` 房间事件转发。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.League

  # ---- start（队长发起）----

  def call(context, %{from_pid: from_pid, data: %{phase: "start", name: name, members: members}})
      when is_binary(name) and is_list(members) do
    requester = Enum.find(context.characters, &(&1.pid == from_pid))

    case requester do
      nil ->
        context

      _ ->
        # LPC `t -= ({0})` 已在命令层剔除 nil；房间层按 pid 比对快照。
        present = Enum.map(members, &Map.put(&1, :present, in_room?(context, &1.pid)))

        cond do
          length(members) < 2 ->
            render(context, requester.pid, CommandView, "text", %{
              text: "你这个队伍中现在没有别人，结什么义？\n"
            })

          Enum.any?(present, &(not &1.present)) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "现在你队伍中的人还没有到齐呢。\n"
            })

          Enum.any?(present, &(not living?(context, &1.pid))) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "现在你队伍中还有人昏迷不醒呢。\n"
            })

          Enum.any?(present, &(not player?(context, &1.pid))) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "你想结义，只怕对方不答应。\n"
            })

          Enum.any?(present, &fighting?(context, &1.pid)) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "现在你队伍中有人正忙着打架呢。\n"
            })

          Enum.any?(present, &in_league?(context, &1.pid)) ->
            render(context, requester.pid, CommandView, "text", %{
              text: "现在你队伍中有人已经加入别的同盟了。\n"
            })

          true ->
            do_start(context, requester, name, members)
        end
    end
  end

  # ---- answer（成员 right/refuse）----

  def call(context, %{from_pid: from_pid, data: %{answer: answer, target_name: leader_name}})
      when answer in ["right", "refuse"] do
    answerer = Enum.find(context.characters, &(&1.pid == from_pid))

    case answerer do
      nil ->
        context

      _ ->
        leader =
          Enum.find(context.characters, &(name_matches?(&1, leader_name) and &1.pid != from_pid))

        cond do
          is_nil(leader) ->
            render(context, answerer.pid, CommandView, "text", %{
              text: "可惜啊，人家已经不在这儿了。\n"
            })

          not living?(context, leader.pid) ->
            render(context, answerer.pid, CommandView, "text", %{
              text: "人家现在听不到你说的话，还是算了吧。\n"
            })

          answer == "right" ->
            do_right(context, answerer, leader)

          true ->
            do_refuse(context, answerer, leader)
        end
    end
  end

  # ---- finalize（队长，全员同意后）----

  def call(context, %{
        from_pid: from_pid,
        data: %{phase: "finalize", name: name, members: members}
      })
      when is_binary(name) and is_list(members) do
    requester = Enum.find(context.characters, &(&1.pid == from_pid))

    case requester do
      nil ->
        context

      _ ->
        refs = Enum.map(members, & &1.pid)

        cond do
          Enum.any?(refs, &(not in_room?(context, &1))) ->
            vision_fail(context, requester, "虽然大家都同意了，可惜现在有人不在，$N的提议只好作罢。\n")

          Enum.any?(refs, &(not living?(context, &1) or fighting?(context, &1))) ->
            vision_fail(
              context,
              requester,
              "虽然大家都同意了，可惜现在有人没法和大家一同结义，$N的提议只好作罢。\n"
            )

          Enum.any?(refs, &in_league?(context, &1)) ->
            league_name =
              context.characters
              |> Enum.find(&(&1.pid == Enum.find(refs, fn pid -> in_league?(context, pid) end)))
              |> case do
                nil -> "某人"
                char -> char.name
              end

            vision_fail(
              context,
              requester,
              "虽然大家都同意了，可惜#{league_name}已经加入了别的同盟了，$N的提议只好作罢。\n"
            )

          true ->
            do_finalize(context, requester, name, refs)
        end
    end
  end

  # ---- cancel（队长取消）----

  def call(context, %{from_pid: from_pid, data: data}) when is_map(data) do
    requester = Enum.find(context.characters, &(&1.pid == from_pid))

    case requester do
      nil ->
        context

      _ ->
        text = "#{requester.name}取消了大家一同结义的倡议。\n"

        context
        |> broadcast_text(text)
        |> event(requester.pid, self(), "team_swear/cancelled", %{})
    end
  end

  # ---- 私有：start ----

  defp do_start(context, requester, name, members) do
    # LPC message_vision 提议（$N=队长）
    template = "$N大声提议道：“我们众兄弟情投意合，今日为何不结拜，共创『#{name}』”？\n"

    context = vision(context, requester, nil, template)

    # 队长：存 pending（member/name/accept=[me]/doing），交给角色事件层落盘
    context =
      event(context, requester.pid, self(), "team_swear/pending", %{
        name: name,
        members: members
      })

    # 成员：发 request（队长 ref + 名字），提示 right/refuse
    leader_ref = %{id: requester.id, pid: requester.pid, name: requester.name}

    Enum.reduce(members, context, fn member, acc ->
      if member.pid == requester.pid do
        acc
      else
        event(acc, member.pid, self(), "team_swear/request", %{
          leader: leader_ref,
          name: name
        })
      end
    end)
  end

  # ---- 私有：answer ----

  defp do_right(context, answerer, leader) do
    # LPC random(8) 同意文案，$l=ob->name(1)=队长名
    template =
      Enum.at(
        [
          "点点头，看了看大家，郑重道：“我没有意见，我同意！”\n",
          "大喜，拍掌大笑道：“正合我意！来！来来！”\n",
          "哈哈大笑，大声道：“很好！很好！真是不错！”\n",
          "只是热泪盈眶，道：“甚好！他日行走江湖，那是何等的威风？”\n",
          "点头颔首，伸出一指点点大家，道：“天下豪杰，尽皆于此，可喜啊！”\n",
          "一声长叹，道：“$l此言极是，道出我心中多年之愿！”\n",
          "环顾四方，豪气顿发，道：“$l之言我谨随无异！”\n",
          "喝道：“早有今日之事，江湖怎会忒多争端？此举甚妙！”\n"
        ],
        :rand.uniform(8) - 1
      )

    context = vision(context, answerer, leader, template)

    event(context, leader.pid, self(), "team_swear/right", %{
      answerer: %{id: answerer.id, pid: answerer.pid, name: answerer.name}
    })
  end

  defp do_refuse(context, answerer, leader) do
    template = "摇了摇头，对$n道：“你们的事情我不管，但是我没有兴趣。”\n"
    context = vision(context, answerer, leader, template)

    broadcast_text(
      context,
      "#{answerer.name}拒绝了#{leader.name}的结义提议。\n"
    )
    |> event(leader.pid, self(), "team_swear/refuse", %{
      answerer: %{id: answerer.id, pid: answerer.pid, name: answerer.name}
    })
  end

  # ---- 私有：finalize ----

  defp do_finalize(context, requester, name, refs) do
    members =
      Enum.map(refs, fn pid ->
        char = Enum.find(context.characters, &(&1.pid == pid))
        weiwang = Map.get(Map.get(char.meta, :stats) || %{}, :weiwang, 0) || 0
        %{id: char.id, pid: char.pid, name: char.name, weiwang: weiwang}
      end)

    base = 10000 + Enum.sum(Enum.map(members, & &1.weiwang))
    names = Enum.map_join(members, "、", & &1.name)

    # LPC create_league(name, base, t)：EX 需显式 add_member + 各角色写 meta.league
    leader_ref = %{id: requester.id, pid: requester.pid, name: requester.name}

    :ok = League.create_league(name, base, requester, requester.id, requester.name)

    Enum.each(members, fn m ->
      if m.id != requester.id, do: League.add_member_into_league(name, m.id)
    end)

    rumor = rumor_text(names, name)
    Kantele.Communication.announce("rumor", rumor)

    joined_data = %{name: name, leader_id: requester.id, leader_name: requester.name}

    Enum.reduce(members, context, fn m, acc ->
      event(acc, m.pid, self(), "team_swear/joined", joined_data)
    end)
  end

  defp rumor_text(names, name) do
    body =
      case :rand.uniform(3) do
        1 -> "听说#{names}结成 「#{name}」，纵横江湖！"
        2 -> "据闻#{names}近日聚义，组成了 「#{name}」，震动江湖。"
        _ -> "传说#{names}情投意合，结义成盟，共创 「#{name}」。"
      end

    # LPC sort_string(msg, 64, ...)[0..<2]：按字节截到 62（UTF-8 安全）
    truncate_utf8(body, 62)
  end

  defp truncate_utf8(text, max_bytes) do
    text
    |> String.graphemes()
    |> Enum.reduce_while("", fn g, acc ->
      if byte_size(acc) + byte_size(g) > max_bytes,
        do: {:halt, acc},
        else: {:cont, acc <> g}
    end)
  end

  # ---- 校验 helper（房间快照）----

  defp in_room?(context, pid), do: Enum.any?(context.characters, &(&1.pid == pid))

  defp living?(context, pid) do
    case Enum.find(context.characters, &(&1.pid == pid)) do
      nil ->
        false

      char ->
        status = Map.get(char, :status)
        not (is_binary(status) and String.contains?(status, "尸体"))
    end
  end

  defp player?(context, pid) do
    case Enum.find(context.characters, &(&1.pid == pid)) do
      nil -> false
      # 玩家 meta 为 PlayerMeta（房间快照 trim 保留 struct）；NPC 为
      # NonPlayerMeta。与 room.ex 阶段 2 living_character?/1 同口径。
      char -> match?(%Kantele.Character.PlayerMeta{}, char.meta)
    end
  end

  defp fighting?(context, pid) do
    case Enum.find(context.characters, &(&1.pid == pid)) do
      nil -> false
      char -> Combat.fighting?(Map.get(char.meta || %{}, :combat) || Combat.new())
    end
  end

  defp in_league?(context, pid) do
    case Enum.find(context.characters, &(&1.pid == pid)) do
      nil -> false
      char -> not is_nil(Map.get(char.meta || %{}, :league))
    end
  end

  defp name_matches?(char, name), do: Kantele.World.Room.NameMatch.matches?(char, name)

  # ---- 文案广播 ----

  defp vision_fail(context, requester, template) do
    context = vision(context, requester, nil, template)

    Enum.reduce(context.characters, context, fn char, acc ->
      event(acc, char.pid, self(), "team_swear/declined", %{})
    end)
  end

  # LPC message_vision：$N/$n/$l 按收信人视角替换（$N 对发言者显示「你」）
  defp vision(context, actor, ob, template) do
    Enum.reduce(context.characters, context, fn char, acc ->
      actor_text = if char.pid == actor.pid, do: "你", else: actor.name

      ob_text =
        cond do
          is_nil(ob) -> ""
          char.pid == ob.pid -> "你"
          true -> ob.name
        end

      text =
        template
        |> String.replace("$N", actor_text)
        |> String.replace("$n", ob_text)
        |> String.replace("$l", if(is_nil(ob), do: "", else: ob.name))

      render(acc, char.pid, CommandView, "text", %{text: text})
    end)
  end

  defp broadcast_text(context, text) do
    Enum.reduce(context.characters, context, fn char, acc ->
      render(acc, char.pid, CommandView, "text", %{text: text})
    end)
  end
end

defmodule Kantele.World.Room.AssistRequestEvent do
  @moduledoc """
  协助请求转发：把 `assist <玩家>` 按名字解析到同房目标，
  向目标发 `assist/request` 事件。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{name: name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(name) and name != ""} do
      {nil, _} ->
        context

      {_requester, false} ->
        render(context, requester.pid, CommandView, "text", %{text: "你想协助谁？\n"})

      {requester, true} ->
        case find_target(context, requester, name) do
          nil ->
            render(context, requester.pid, CommandView, "text", %{text: "这里没有 #{name}。\n"})

          target ->
            context
            |> event(target.pid, self(), "assist/request", %{
              from_id: requester.id,
              from_name: requester.name
            })
            |> render(requester.pid, CommandView, "text", %{
              text: "你向 #{target.name} 发出了协助请求，等待对方回应。\n"
            })
        end
    end
  end

  defp find_target(context, requester, name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.StealRequestEvent do
  @moduledoc """
  偷窃请求处理：转发 steal/attempt，完成偷窃判定并延时返回结果。

  成功率 = stealing_skill * 5 vs victim's jing * 2 + item_weight / 25
  偷窃成功：转移物品，技能提升，阅历+1，精-10，忙2
  偷窃失败：被发现，忙3，精-15~25，若目标为NPC则进入战斗
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.World.Items

  def call(context, %{data: %{item: item_name, target: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {_requester, false} ->
        context

      {requester, true} ->
        # flag 判定走 Room.has_flag?/2：这三个 key 都不在 Room 结构体里
        # （Room 只有 flags 列表），原来直读 context.data.no_steal 等字段
        # 每次必抛 KeyError（R6）。no_steal/no_fight 有真实数据，
        # skybook 当前数据为 0（保留判定，与 LPC steal.c 语义对齐）。
        flags = Map.get(context.data, :flags, []) || []

        cond do
          "skybook" in flags ->
            render(context, requester.pid, CommandView, "text", %{text: "这里禁止行窃。\n"})

          "no_fight" in flags ->
            render(context, requester.pid, CommandView, "text", %{text: "这里禁止行窃。\n"})

          "no_steal" in flags ->
            render(context, requester.pid, CommandView, "text", %{text: "这里禁止行窃。\n"})

          true ->
            target =
              Enum.find(context.characters, fn character ->
                character.pid != requester.pid and
                  Kantele.World.Room.NameMatch.matches?(character, target_name)
              end)

            case target do
              nil ->
                render(context, requester.pid, CommandView, "text", %{text: "你想行窃的对象不在这里。\n"})

              _target when target.id == requester.id ->
                context

              _target ->
                if !target.is_character do
                  render(context, requester.pid, CommandView, "text", %{text: "你看清楚了，那不是活人！"})
                else
                  process_steal(context, requester, target, item_name)
                end
            end
        end
    end
  end

  defp process_steal(context, requester, target, item_name) do
    victim = target

    stolen_item =
      case find_item_on_character(victim, item_name) do
        nil ->
          inv = victim.inventory
          if length(inv) > 0, do: Enum.random(inv), else: nil

        item ->
          item
      end

    if !stolen_item do
      render(context, requester.pid, CommandView, "text", %{
        text: "#{victim.name}身上看起来没有什么值钱的东西好偷。\n"
      })
    else
      stealing_skill = requester.meta.stats.skills["stealing"] || 0
      thief = requester.attributes["thief"] || 0

      sp = stealing_skill * 5 - thief * 20

      family_name =
        case requester.attributes["family"] do
          %{family_name: fn_name} -> fn_name
          _ -> nil
        end

      sp = if family_name == "丐帮", do: stealing_skill * 10 - thief * 20, else: sp
      sp = if sp < 1, do: 1, else: sp

      victim_jing = victim.attributes["jing"] || 1
      item_weight = 1

      dp = victim_jing * 2 + div(item_weight, 25)

      context =
        context
        |> render(requester.pid, CommandView, "text", %{
          text: "\n你不动声色地慢慢靠近#{victim.name}，等待机会下手……\n\n"
        })

      if :rand.uniform(sp + dp) > dp do
        handle_steal_success(context, requester, victim, stolen_item)
      else
        handle_steal_failure(context, requester, victim, stolen_item)
      end
    end
  end

  defp handle_steal_success(context, requester, victim, stolen_item) do
    updated_victim = %{
      victim
      | inventory: Enum.reject(victim.inventory, &(&1.id == stolen_item.id))
    }

    updated_requester = %{requester | inventory: [stolen_item | requester.inventory]}

    context =
      context
      |> update_character(victim.id, updated_victim)
      |> update_character(requester.id, updated_requester)

    context
    |> render(requester.pid, CommandView, "text", %{
      text: "得手了，你成功地偷到一#{stolen_item.name || "东西"}。\n\n"
    })
    |> render(victim.pid, CommandView, "text", %{
      text: "你发现#{requester.name}偷走了你的#{stolen_item.name || "东西"}！\n"
    })
  end

  defp handle_steal_failure(context, requester, victim, _stolen_item) do
    jing_loss = 15 + :rand.uniform(10)

    context =
      context
      |> render(requester.pid, CommandView, "text", %{
        text:
          "糟糕！你失手了！\n\n#{victim.name}一回头，正好发现你的手正抓在自己的#{_stolen_item.name || "东西"}之上。\n\n#{victim.name}喝道：小贼，干什么！\n"
      })

    if victim.is_npc do
      context
      |> event(victim.pid, self(), "combat/attack", %{name: requester.name, type: "kill"})
      |> render(victim.pid, CommandView, "text", %{
        text: "#{requester.name}喝道：小贼，干什么！\n"
      })
    else
      context
      |> render(victim.pid, CommandView, "text", %{
        text: "#{requester.name}狠狠地敲着你的头，痛得你呜呜直叫。\n"
      })
    end
  end

  defp find_item_on_character(character, item_name) do
    Enum.find(character.inventory, fn inst ->
      case Items.get(inst.item_id) do
        {:ok, item} -> item.name =~ item_name
        _ -> false
      end
    end)
  end

  defp update_character(context, char_id, updated_character) do
    %{
      context
      | characters:
          Enum.map(context.characters, fn c ->
            if c.id == char_id, do: updated_character, else: c
          end)
    }
  end
end

defmodule Kantele.World.Room.BegRequestEvent do
  @moduledoc """
  乞讨请求处理：转发 beg/attempt，完成乞讨判定并跨进程结算。

  对应 LPC cmds/std/beg.c。仅 丐帮 可乞讨（命令层已拦）。房间进程解析 victim、
  广播 vision、裁定成败，再分别向 victim → `beg/debit`、beggar → `beg/credit`
  发跨进程事件（与 casino/payout 同款：房间事件不回写 context.characters，
  跨角色改币必须在角色进程落盘）。

  ## 与 LPC 差异
  - LPC 钱是 4 个独立钱物对象，`beg.c` 取 victim 面值最大的那个、转移其 amount/5
    （至少 1）；本引擎 `meta.coins` 是单一扁平整数池，故转移 victim 整池 1/5。
  - LPC `beg.c:66` 的「equipped 或 no_drop → 这是那人的随身家伙」门作用在该钱物
    对象上；LPC 四种钱物定义（clone/money/*.c）根本没有 no_drop/equipped 标记，
    该门恒不触发——EX 扁平模型下等价省略（P0-5 审计确认，非简化）。
  - LPC 用 `call_out("compelete_beg", 3, ...)` 做 3 秒延迟；本引擎房间定时器不可用，
    且裁定同步进行（无异步窗口），故 `query_temp("begging")` 并发闸门一并省略。
  - LPC `dp = victim.jing + ob.value()/5`，扁平模型无钱物 value，取 `dp = victim.jing`。
  - LPC `RANK_D->query_respect(victim)` 敬称简化为固定「这位大侠」。
  """
  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.World.NpcActions.Helpers

  def call(context, %{data: %{target: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case {requester, is_binary(target_name) and target_name != ""} do
      {nil, _} ->
        context

      {_requester, false} ->
        context

      {requester, true} ->
        target =
          Enum.find(context.characters, fn character ->
            character.pid != requester.pid and
              Kantele.World.Room.NameMatch.matches?(character, target_name)
          end)

        case target do
          nil ->
            render(context, requester.pid, CommandView, "text", %{
              text: "你想乞讨的对象不在这里。\n"
            })

          _target when target.id == requester.id ->
            render(context, requester.pid, CommandView, "text", %{
              text: "你想乞讨的对象不在这里。\n"
            })

          target ->
            process_beg(context, requester, target)
        end
    end
  end

  defp process_beg(context, requester, victim) do
    cond do
      not victim.is_character ->
        render(context, requester.pid, CommandView, "text", %{text: "你要向谁乞讨？\n"})

      Helpers.family_name(victim) == "丐帮" ->
        render(context, requester.pid, CommandView, "text", %{
          text: "那家伙也是乞丐，乞讨不出什么。\n"
        })

      victim_fighting?(victim) ->
        render(context, requester.pid, CommandView, "text", %{
          text: "#{victim.name}正在打架，没空理你。\n"
        })

      victim_coins(victim) <= 0 ->
        render(context, requester.pid, CommandView, "text", %{
          text: "看起来#{victim.name}身上没有什么让你感兴趣的东西。\n"
        })

      true ->
        resolve(context, requester, victim)
    end
  end

  defp resolve(context, requester, victim) do
    context = broadcast_beg_vision(context, requester, victim)

    begging = Map.get((requester.meta.stats || %{}).skills || %{}, "begging", 0)
    sp = max(1, trunc(:math.pow(begging, 3) / 10))
    victim_jing = victim.attributes["jing"] || 1
    dp = victim_jing

    victim_coins = victim_coins(victim)
    bcount = max(1, div(victim_coins, 5))

    if :rand.uniform(sp + dp) > dp do
      context = broadcast_result_vision(context, requester, victim, :success)

      context
      |> event(victim.pid, self(), "beg/debit", %{amount: bcount})
      |> event(requester.pid, self(), "beg/credit", %{result: :success, amount: bcount})
    else
      kind = if :rand.uniform(sp) > div(dp, 2), do: :fail_roll, else: :fail_ignore
      context = broadcast_result_vision(context, requester, victim, kind)

      event(context, requester.pid, self(), "beg/credit", %{result: kind, amount: 0})
    end
  end

  # ---- vision 广播：按接收者替换 $N(行乞者) / $n(被乞者) ----
  defp broadcast_beg_vision(context, beggar, victim) do
    broadcast(context, beggar, victim, "$N可怜巴巴地向$n伸手说道：这位大侠，行行好，赏我点钱吧。\n")
  end

  defp broadcast_result_vision(context, beggar, victim, kind) do
    template =
      case kind do
        :success -> "$n皱了皱眉，接着叹了口气，摸出些铜钱扔给$N。\n"
        :fail_roll -> "$n狠狠地瞪了$N一眼，喝道：滚开。$N只好灰溜溜地走开了。\n"
        :fail_ignore -> "$n扭过头去，冷哼一声，对$N理都不理。\n"
      end

    broadcast(context, beggar, victim, template)
  end

  defp broadcast(context, beggar, victim, template) do
    Enum.reduce(context.characters, context, fn char, acc ->
      text =
        substitute(
          template,
          char.pid == beggar.pid,
          char.pid == victim.pid,
          beggar.name,
          victim.name
        )

      render(acc, char.pid, CommandView, "text", %{text: text})
    end)
  end

  defp substitute(template, true, _is_victim, _beggar_name, victim_name),
    do: String.replace(String.replace(template, "$N", "你"), "$n", victim_name)

  defp substitute(template, _is_beggar, true, beggar_name, _victim_name),
    do: String.replace(String.replace(template, "$N", beggar_name), "$n", "你")

  defp substitute(template, _is_beggar, _is_victim, beggar_name, victim_name),
    do: String.replace(String.replace(template, "$N", beggar_name), "$n", victim_name)

  defp victim_coins(victim), do: victim.meta.coins || 0

  defp victim_fighting?(victim) do
    combat = victim.meta.combat || %Combat{}
    Combat.fighting?(combat)
  end
end

defmodule Kantele.World.Room.GuardRequestEvent do
  @moduledoc false
  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{topic: "guard/guard", data: %{target: target}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    if requester && target && target != "" do
      target_char = find_target_in_room(context, requester, target)

      case target_char do
        nil ->
          render(context, requester.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

        target_char when target_char.id == requester.id ->
          render(context, requester.pid, CommandView, "text", %{text: "不能守护自己。\n"})

        target_char ->
          # 在目标的 meta.temp.guarded 中加入请求者
          new_temp =
            Map.update(target_char.meta.temp, "guarded", [requester.id], fn list ->
              if requester.id in list, do: list, else: [requester.id | list]
            end)

          new_target = %{target_char | meta: Map.put(target_char.meta, :temp, new_temp)}
          context = update_character_in_context(context, target_char.id, new_target)

          render(context, requester.pid, CommandView, "text", %{
            text: "你开始守护#{target_char.name}。\n"
          })
      end
    else
      context
    end
  end

  def call(context, %{topic: "guard/cancel", data: %{}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    if requester do
      # 从所有角色的 guarded 列表中移除请求者
      context =
        Enum.reduce(context.characters, context, fn character, acc ->
          guarded = character.meta.temp["guarded"] || []

          if requester.id in guarded do
            new_guarded = List.delete(guarded, requester.id)
            new_temp = Map.put(character.meta.temp, "guarded", new_guarded)
            new_char = %{character | meta: Map.put(character.meta, :temp, new_temp)}
            update_character_in_context(acc, character.id, new_char)
          else
            acc
          end
        end)

      render(context, requester.pid, CommandView, "text", %{text: "你不再守护任何人。\n"})
    else
      context
    end
  end

  # 房间内按名字查找目标（复用 NameMatch）
  defp find_target_in_room(context, requester, target_name) do
    Enum.find(context.characters, fn character ->
      character.pid != requester.pid and
        Kantele.World.Room.NameMatch.matches?(character, target_name)
    end)
  end

  # 更新 context 中的角色
  defp update_character_in_context(context, char_id, updated_character) do
    %{
      context
      | characters:
          Enum.map(context.characters, fn c ->
            if c.id == char_id, do: updated_character, else: c
          end)
    }
  end
end

defmodule Kantele.World.Room.CheckRequestEvent do
  @moduledoc """
  查探请求处理：对应 LPC check.c 的完整逻辑。

  前置条件：
  - 请求者必须是丐帮成员
  - 请求者的 checking 技能等级 >= 30
  - 房间中必须有可交谈的 NPC

  成功率 = (checking_skill * 10 + jing * 3) vs (target_jing * 2)
  成功时向请求者显示目标的一个随机技能。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{target_name: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        process_check(context, requester, target_name)
    end
  end

  defp process_check(context, requester, target_name) do
    # 1. 找可交谈的 NPC
    npc =
      Enum.find(context.characters, fn c ->
        c.is_character && !c.is_player && can_speak?(c) && !is_nil(c.name)
      end)

    if !npc do
      render(context, requester.pid, CommandView, "text", %{text: "你周围又没人，没办法打听。\n"})
    else
      # 2. 在房间内找目标玩家
      target = find_target_in_room(context, requester.pid, target_name)

      cond do
        is_nil(target) ->
          render(context, requester.pid, CommandView, "text", %{text: "你要打听谁的技能？\n"})

        target.id == requester.id ->
          render(context, requester.pid, CommandView, "text", %{text: "不至于吧，要别人告诉你自己的技能？\n"})

        true ->
          do_check(context, requester, npc, target)
      end
    end
  end

  defp do_check(context, requester, npc, target) do
    # 检查帝王特殊技能
    if has_emperor_skill?(target) do
      render(context, requester.pid, CommandView, "text", %{text: "此人乃真命天子，无法探知其属性。\n"})
    else
      # 计算精消耗
      checking_skill = requester.meta.stats.skills["checking"] || 0
      sklvl = div(checking_skill, 10)
      cost = div(Map.get(requester.attributes, "max_jing", 100), max(sklvl, 1)) - 10
      cost = if cost < 40, do: 30 + :rand.uniform(10), else: cost

      jing = Map.get(requester.attributes, "jing", 0)

      if jing < cost do
        render(context, requester.pid, CommandView, "text", %{text: "现在你太累了，无法去打听别人的技能。\n"})
      else
        # 扣除精
        updated_requester = put_in(requester.attributes["jing"], jing - cost)
        context = update_character_in_context(context, requester.id, updated_requester)

        # 显示查探过程
        context =
          context
          |> render(requester.pid, CommandView, "text", %{
            text: "\n你走上前去，小心翼翼地向#{npc.name}打听关于#{target.name}的情况。\n"
          })
          |> render_to_room_except(requester.pid, CommandView, "text", %{
            text: "只见#{requester.name}陪着笑脸，跟#{npc.name}说着话，好像在打听些什么。\n"
          })

        # 计算成功率
        sp = checking_skill * 10 + jing * 3
        dp = (Map.get(target.attributes, "jing", 1) || 1) * 2

        if :rand.uniform(sp + dp) < :rand.uniform(dp) do
          render(context, requester.pid, CommandView, "text", %{
            text: "#{npc.name}皱着眉道：那#{target.name}比你强多了，你没事去招惹他做甚？\n"
          })
        else
          # 查探成功，显示目标的一个随机技能
          skills = target.skills

          if map_size(skills) == 0 do
            render(context, requester.pid, CommandView, "text", %{
              text: "#{npc.name}悄悄告诉你：#{target.name}啥都不会，打听他干嘛？\n"
            })
          else
            skill_names = Map.keys(skills)
            skill_name = Enum.random(skill_names)
            skill_level = Map.get(skills, skill_name, 0)

            # 精确度：1000 / checking_level
            precise = div(1000, max(div(checking_skill, 10), 1))
            lvl = div(skill_level + div(precise, 2), precise) * precise

            chinese_skill_name = skill_name
            level_text = chinese_number(lvl)

            context
            |> render(requester.pid, CommandView, "text", %{
              text:
                "#{npc.name}悄悄告诉你：#{target.name}修炼过#{chinese_skill_name}，估计修炼到#{level_text}级了吧。\n"
            })
          end
        end
      end
    end
  end

  defp can_speak?(character) do
    character.attributes["can_speak"] == true && character.attributes["not_living"] != true
  end

  defp has_emperor_skill?(character) do
    Map.get(character.attributes, "special_skills", %{})["emperor"] == true
  end

  defp find_target_in_room(context, requester_pid, target_name) do
    Enum.find(context.characters, fn c ->
      c.pid != requester_pid && Kantele.World.Room.NameMatch.matches?(c, target_name)
    end)
  end

  defp update_character_in_context(context, char_id, updated_character) do
    %{
      context
      | characters:
          Enum.map(context.characters, fn c ->
            if c.id == char_id, do: %{c | attributes: updated_character}, else: c
          end)
    }
  end

  defp render_to_room_except(exclude_pid, context, view, template, data) do
    Enum.reduce(
      context.characters -- Enum.filter(context.characters, fn c -> c.pid == exclude_pid end),
      context,
      fn character, acc ->
        render(acc, character.pid, view, template, data)
      end
    )
  end

  defp chinese_number(n) when n > 0 do
    Integer.to_string(n)
  end
end

defmodule Kantele.World.Room.SearchRequestEvent do
  @moduledoc """
  搜寻请求处理：对应 LPC search.c 的简化逻辑。

  消耗 30 气 + 30 精，根据积分随机获取物品。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        # 同 R6：Room 无 :no_search 字段，原来 `context.data.no_search` 每次
        # 搜索必抛 KeyError。LPC 侧 no_search 是 quest explore 的 set_temp 映射表，
        # UCL 当前无数据 → 本分支休眠；将来若回填 flag 即刻生效。
        if Kantele.World.Room.has_flag?(context.data, "no_search") do
          render(context, requester.pid, CommandView, "text", %{text: "这里不允许搜寻。\n"})
        else
          qi = Map.get(requester.attributes, "qi", 0)
          jing = Map.get(requester.attributes, "jing", 0)

          if qi < 30 || jing < 30 do
            render(context, requester.pid, CommandView, "text", %{text: "你的气或精不足，无法进行搜寻。\n"})
          else
            updated_requester = %{
              requester
              | attributes:
                  Map.merge(requester.attributes, %{
                    "qi" => qi - 30,
                    "jing" => jing - 30
                  })
            }

            context = update_char_in_ctx(context, requester.id, updated_requester)

            # 根据积分计算发现概率
            score = Map.get(requester.attributes, "score", 0)
            probability = min(30, div(score, 7))

            if :rand.uniform(100) < probability do
              # 发现物品，从默认物品表中随机选一个
              item_id = get_default_item(score)
              item = Kantele.World.Item.fetch(item_id)

              context
              |> render(requester.pid, CommandView, "text", %{
                text: "你东张西望，发现了地上一个#{item.name}。\n"
              })
            else
              context
              |> render(requester.pid, CommandView, "text", %{
                text: "你东张西望，什么也没找到。\n"
              })
            end
          end
        end
    end
  end

  defp get_default_item(score) do
    cond do
      score < 100 -> "coin"
      score < 400 -> "silver"
      score < 2000 -> "jinchuang"
      score < 10000 -> "dagger"
      true -> "sword"
    end
  end

  defp update_char_in_ctx(context, char_id, updated_character) do
    %{
      context
      | characters:
          Enum.map(context.characters, fn c ->
            if c.id == char_id, do: updated_character, else: c
          end)
    }
  end
end

defmodule Kantele.World.Room.SwearRequestEvent do
  @moduledoc """
  结拜请求处理：转发 swear/request，在同房间寻找目标玩家并转发结拜请求。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  def call(context, %{data: %{target_name: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        target =
          Enum.find(context.characters, fn c ->
            c.pid != requester.pid and
              Kantele.World.Room.NameMatch.matches?(c, target_name)
          end)

        check_target(context, requester, target)
    end
  end

  defp check_target(context, requester, nil) do
    render(context, requester.pid, CommandView, "text", %{text: "这里没有你要找的人。\n"})
  end

  defp check_target(context, requester, target) do
    requester_brothers = PlayerMeta.brothers(requester.meta)

    cond do
      target.id == requester.id ->
        render(context, requester.pid, CommandView, "text", %{text: "你不能和自己结拜。\n"})

      (requester.attributes["age"] || 0) < 18 ->
        render(context, requester.pid, CommandView, "text", %{text: "小毛孩子捣什么乱？一边玩去！\n"})

      (target.attributes["age"] || 0) < 18 ->
        render(context, requester.pid, CommandView, "text", %{
          text: "#{target.name}还是一个小毛孩子，你就省省吧，别逗人家了。\n"
        })

      not target.attributes["can_speak"] ->
        render(context, requester.pid, CommandView, "text", %{text: "你看清楚了，那不是活人！\n"})

      Enum.any?(requester_brothers, &(&1.id == target.id)) ->
        render(context, requester.pid, CommandView, "text", %{text: "你已经和#{target.name}结义了。\n"})

      length(requester_brothers) > 12 ->
        render(context, requester.pid, CommandView, "text", %{text: "你结义的兄弟也太多了，连你自己都快记不清楚了。\n"})

      true ->
        # 通知请求方：建立 pending/swear 状态
        context =
          event(context, requester.pid, self(), "swear/pending", %{
            target_id: target.id,
            target_name: target.name
          })

        # 通知被邀方：建立 pending/answer 状态并提示回答
        context
        |> event(target.pid, self(), "swear/request", %{
          from_id: requester.id,
          from_name: requester.name
        })
        |> render(requester.pid, CommandView, "text", %{
          text: "你向#{target.name}提出结拜请求，等待对方回应...\n"
        })
    end
  end
end

defmodule Kantele.World.Room.BrothersBreakEvent do
  @moduledoc """
  断义事件：在同房间寻找被断义方，转发 brothers/broken 让其更新内存名单。

  对应 LPC brothers.c 中「兄弟在场则 message_vision」的逻辑；若对方不在同房间，
  则由 BrothersCommand 直接改其持久化 Metadata.brothers（离线亦可）。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(
        context,
        %{data: %{partner_name: partner_name, breaker_id: breaker_id, breaker_name: breaker_name}} =
          _event
      ) do
    breaker = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case breaker do
      nil ->
        context

      _ ->
        partner =
          Enum.find(context.characters, fn c ->
            c.pid != breaker.pid and
              Kantele.World.Room.NameMatch.matches?(c, partner_name)
          end)

        case partner do
          nil ->
            context

          _ ->
            event(context, partner.pid, self(), "brothers/broken", %{
              breaker_id: breaker_id,
              breaker_name: breaker_name
            })
        end
    end
  end
end

defmodule Kantele.World.Room.SmashStrikeEvent do
  @moduledoc """
  雷劈事件：在同房间按名字找目标，转发 `character/smitten` 让目标自己结算死亡。

  对应 LPC `cmds/arch/smash.c` 的 `present(arg, environment(me))` 分支。
  LPC 在 `wiz_level(me) < wiz_level(ob)` 时给出「身上冒着缕缕青烟，却没有
  半点事情」的无伤回执；本端口在转发前做同一比较，等级不足则不转发。
  与 `brothers/break` 同构的 2-hop 转发（房间找人 → 角色进程自己结算）。

  与 LPC 的已知差异：本端口只查同房间（LPC 还会 `find_player`/`find_living`/
  `find_object` 跨房间找），且无 `query_site_privilege("smash")` 的 npc/all 分档。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Admin.Access

  def call(context, %{data: data} = event) do
    smiter = Enum.find(context.characters, &(&1.pid == event.from_pid))

    case smiter do
      nil -> maybe_strike(context, nil, data)
      _ -> maybe_strike(context, smiter, data)
    end
  end

  def call(context, _event), do: context

  defp maybe_strike(context, _smiter, %{target_name: target_name} = data)
       when is_binary(target_name) do
    # LPC `present(arg, environment(me))` 包含施法者自己，故不自排除（可自劈）
    target =
      Enum.find(context.characters, fn c ->
        Kantele.World.Room.NameMatch.matches?(c, target_name)
      end)

    case target do
      nil ->
        context

      _ ->
        smiter_level = Map.get(data, :smiter_level, 0)
        target_level = Access.wiz_level(target)

        if smiter_level < target_level do
          context
        else
          event(context, target.pid, self(), "character/smitten", %{
            smiter_name: data[:smiter_name] || "某人",
            die_reason: data[:die_reason] || "被雷劈死了"
          })
        end
    end
  end

  defp maybe_strike(context, _smiter, _data), do: context
end

defmodule Kantele.World.Room.SwearAnswerEvent do
  @moduledoc """
  结拜应答处理：把 right/refuse 事件转给请求方，并完成结拜记录。

  - `right`：把双方写入对方结义名单（swear/joined），双方各自落盘
  - `refuse`：通知请求方被拒绝
  - `swear/cancel`：请求方取消，清除被邀方的待处理状态
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def call(context, %{data: %{answer: "right", target_name: target_name}} = _event) do
    answerer = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case answerer do
      nil ->
        context

      _ ->
        requester = lookup_requester(context, answerer, target_name)

        case requester do
          nil ->
            render(context, answerer.pid, CommandView, "text", %{text: "这里没有你要找的人。\n"})

          _ ->
            context
            |> event(requester.pid, self(), "swear/joined", %{
              partner_id: answerer.id,
              partner_name: answerer.name
            })
            |> event(answerer.pid, self(), "swear/joined", %{
              partner_id: requester.id,
              partner_name: requester.name
            })
            |> render(requester.pid, CommandView, "text", %{
              text: "你和#{answerer.name}结拜成异姓兄弟了！\n"
            })
            |> render(answerer.pid, CommandView, "text", %{
              text: "你看着#{requester.name}，笑道：「好！从今往后，我与你结为异姓兄弟！」\n"
            })
        end
    end
  end

  def call(context, %{data: %{answer: "refuse", target_name: target_name}} = _event) do
    answerer = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case answerer do
      nil ->
        context

      _ ->
        requester = lookup_requester(context, answerer, target_name)
        from = if requester, do: requester.pid, else: answerer.pid

        render(context, from, CommandView, "text", %{
          text: if(requester, do: "#{answerer.name}拒绝了你的结拜请求。", else: "这人没有向你提出什么要求啊？") <> "\n"
        })
    end
  end

  def call(context, %{data: %{target_name: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        target = lookup_requester(context, requester, target_name)

        if target do
          event(context, target.pid, self(), "swear/cancelled", %{from_id: requester.id})
        else
          context
        end
    end
  end

  defp lookup_requester(context, answerer, name) do
    Enum.find(context.characters, fn c ->
      c.pid != answerer.pid and
        Kantele.World.Room.NameMatch.matches?(c, name)
    end)
  end
end

defmodule Kantele.World.Room.EngageRequestEvent do
  @moduledoc """
  求婚请求处理：转发 engage/pending 与 engage/propose，在同房间寻找目标玩家。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  def call(context, %{data: %{target_name: target_name, promise: promise}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        target =
          Enum.find(context.characters, fn c ->
            c.pid != requester.pid and
              Kantele.World.Room.NameMatch.matches?(c, target_name)
          end)

        check_target(context, requester, target, promise)
    end
  end

  defp check_target(context, requester, nil, _promise) do
    render(context, requester.pid, CommandView, "text", %{text: "这里没有你要找的人。\n"})
  end

  defp check_target(context, requester, target, promise) do
    cond do
      target.id == requester.id ->
        render(context, requester.pid, CommandView, "text", %{text: "你要和自己结婚？\n"})

      PlayerMeta.spouse(requester.meta) != nil ->
        render(context, requester.pid, CommandView, "text", %{
          text: "你可要稳住！根据泥潭法典第九十九条，重婚者打入地狱！\n"
        })

      PlayerMeta.spouse(target.meta) != nil ->
        render(context, requester.pid, CommandView, "text", %{
          text: "你怎么也得等人家离婚了再说吧？\n"
        })

      not target.attributes["can_speak"] ->
        render(context, requester.pid, CommandView, "text", %{text: "你看清楚了，那不是活人！\n"})

      true ->
        context =
          event(context, requester.pid, self(), "engage/pending", %{
            target_id: target.id,
            target_name: target.name,
            promise: promise
          })

        context
        |> event(target.pid, self(), "engage/propose", %{
          from_id: requester.id,
          from_name: requester.name,
          promise: promise
        })
        |> render(requester.pid, CommandView, "text", %{
          text: "你向#{target.name}求婚，承诺是「#{promise}」，等待对方回应...\n"
        })
    end
  end
end

defmodule Kantele.World.Room.EngageAnswerEvent do
  @moduledoc """
  求婚应答处理：把 accede 事件转给求婚方，并完成婚约（双写 meta.spouse）。

  - `engage/answer`（应婚）：双方互写 spouse（engage/joined）
  - `engage/cancel`（求婚方取消）：清除被求婚方的待处理状态
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta

  def call(context, %{topic: "engage/answer", data: %{target_name: target_name}} = _event) do
    answerer = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case answerer do
      nil ->
        context

      _ ->
        requester = lookup_requester(context, answerer, target_name)

        case requester do
          nil ->
            render(context, answerer.pid, CommandView, "text", %{text: "这里没有你要找的人。\n"})

          _ ->
            complete_marriage(context, requester, answerer)
        end
    end
  end

  def call(context, %{topic: "engage/cancel", data: %{target_name: target_name}} = _event) do
    requester = Enum.find(context.characters, &(&1.pid == _event.from_pid))

    case requester do
      nil ->
        context

      _ ->
        target = lookup_requester(context, requester, target_name)

        if target do
          event(context, target.pid, self(), "engage/cancelled", %{from_id: requester.id})
        else
          context
        end
    end
  end

  defp complete_marriage(context, requester, answerer) do
    cond do
      PlayerMeta.spouse(requester.meta) != nil ->
        render(context, answerer.pid, CommandView, "text", %{
          text: "人家已经结婚了，你还是不要去趟混水了！\n"
        })

      PlayerMeta.spouse(answerer.meta) != nil ->
        render(context, answerer.pid, CommandView, "text", %{
          text: "你可要稳住！根据泥潭法典第九十九条，重婚者打入地狱！\n"
        })

      true ->
        context
        |> event(requester.pid, self(), "engage/joined", %{
          partner_id: answerer.id,
          partner_name: answerer.name
        })
        |> event(answerer.pid, self(), "engage/joined", %{
          partner_id: requester.id,
          partner_name: requester.name
        })
        |> render(requester.pid, CommandView, "text", %{
          text: "你和#{answerer.name}私定终身，结为夫妻，恭喜恭喜！\n"
        })
        |> render(answerer.pid, CommandView, "text", %{
          text: "你欣然应允，与#{requester.name}私定终身，结为夫妻！\n"
        })
    end
  end

  defp lookup_requester(context, answerer, name) do
    Enum.find(context.characters, fn c ->
      c.pid != answerer.pid and
        Kantele.World.Room.NameMatch.matches?(c, name)
    end)
  end
end

defmodule Kantele.World.Room.ForwardEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    event(context, event.from_pid, self(), event.topic, event.data)
  end
end

defmodule Kantele.World.Room.RandomExitEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    exits =
      Enum.map(context.data.exits, fn room_exit ->
        room_exit.exit_name
      end)

    event(context, event.from_pid, self(), event.topic, %{exits: exits})
  end
end

defmodule Kantele.World.Room.LookEvent do
  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat.StatusTracker
  alias Kantele.Character.LookView
  alias Kantele.World.InteractionHints
  alias Kantele.World.Items
  alias Kantele.World.ZoneCache

  # look <关键词> 查看墙上器物/菜单（LPC set("item_desc", ...)）
  def call(context, %{data: %{keyword: keyword}} = event)
      when is_binary(keyword) and keyword != "" do
    requester = Enum.find(context.characters, &(&1.pid == event.from_pid))

    case {requester, Kantele.World.Room.item_desc_entry(context.data, keyword)} do
      {nil, _} ->
        context

      {_requester, nil} ->
        render(context, event.from_pid, CommandView, "text", %{
          text: "这里没有这个东西。\n"
        })

      {_requester, {:static, text}} ->
        render(context, event.from_pid, CommandView, "text", %{text: text <> "\n"})

      {requester, {:dynamic, config}} ->
        case Kantele.World.ItemDescHandlers.lookup(context.data.id, config["kind"]) do
          {:ok, {module, function}} ->
            apply(module, function, [
              context,
              requester,
              %{keyword: keyword, room_id: context.data.id, config: config}
            ])

          {:unimplemented, _kind} ->
            render(context, event.from_pid, CommandView, "text", %{
              text: "这里没有这个东西。\n"
            })
        end
    end
  end

  def call(context, event) do
    x = context.data.x
    y = context.data.y
    z = context.data.z

    characters =
      Enum.reject(context.characters, fn character ->
        character.id == event.acting_character.id or dead?(character) or carried_away?(character)
      end)

    item_instances =
      Enum.map(context.item_instances, fn item_instance ->
        %{item_instance | item: Kantele.World.Item.instance_item(item_instance)}
      end)

    context =
      context
      |> assign(:room, with_long_description(context.data, characters))
      |> assign(:characters, characters)
      |> assign(:item_instances, item_instances)
      # LPC `QUEST_D->hasQuest(this_player(), ob)` 需要当前查看者；LookView 用它
      # 决定可在该 NPC 接任务时给短名加「！」前缀。
      |> assign(:viewer, event.acting_character)
      |> render(event.from_pid, LookView, "look")

    # LPC `option/map_hidden`（cmds/usr/option.c + mudcore/inherit/area/map.c:760）
    # 只影响 look 自动带出的地图；显式 `map` 命令走 MapEvent，不受此开关影响。
    # 隐藏时连 ZoneCache.mini_map 都不算，省掉 MiniMap.display 的整图构建。
    # A2 area 格是虚拟 Room，x/y/z 为 nil（不是 zone.mini_map 的房间）。
    # 没有坐标时不能拿 nil 去 zoom/display，否则整数比较会抛 ArgumentError。
    context =
      cond do
        map_hidden?(event) ->
          context

        Kantele.World.Area.room_id?(context.data.id) ->
          # LPC `map.c::do_look` 的即时地图部分。长描述/出口/对象已由 LookView
          # 基于格 Room 渲染，这里补上同一套 option 位掩码生成的动态地图。
          case Kantele.World.Area.find_by_room_id(context.data.id) do
            {:ok, area, ax, ay} ->
              options = area_look_options(event)

              text =
                Kantele.World.Area.show_area(
                  area,
                  ax,
                  ay,
                  Kantele.World.Area.map_type(options),
                  options
                )

              render(context, event.from_pid, CommandView, "text", %{text: text})

            _ ->
              context
          end

        not is_integer(x) or not is_integer(y) or not is_integer(z) ->
          context

        true ->
          {:ok, mini_map} = ZoneCache.mini_map(context.data.zone_id, {x, y, z})

          context
          |> assign(:mini_map, mini_map)
          |> render(event.from_pid, LookView, "mini_map")
      end

    context = render(context, event.from_pid, LookView, "look.extra")

    # 进入房间自动带出的交互提示（EX 增强，LPC 无此机制）。
    # 所有看房间的入口（移动 / 登录 / spawn / 传送 / 裸 look）都汇到本事件，
    # 因此一处接线即可覆盖全部路径。`option hints_hidden 1` 可关闭。
    if hints_hidden?(event) do
      context
    else
      lines =
        context.data
        |> InteractionHints.build(characters, item_instances)
        |> InteractionHints.lines()

      case lines do
        [] -> context
        _ -> render(context, event.from_pid, LookView, "hints", %{lines: lines})
      end
    end
  end

  # 选项按角色保存在 meta.option（字符串键，值由 OptionCommand 解析：
  # "0" 会被删键，其余为整数或字符串）。LPC 语义是「非零即隐藏」。
  defp map_hidden?(%{acting_character: %{meta: meta}}) when is_map(meta) do
    case Map.get(meta, :option) do
      options when is_map(options) ->
        # 落盘 jsonb / OptionCommand 写入是字符串键；也兼容代码里直接构造的原子键。
        # 不能用 `||` 兜底：Elixir 里 0 是真值，会把「0=不隐藏」错误短路。
        case Map.fetch(options, "map_hidden") do
          {:ok, value} -> truthy?(value)
          :error -> truthy?(Map.get(options, :map_hidden))
        end

      _ ->
        false
    end
  end

  defp map_hidden?(_event), do: false

  # A6：area 即时地图 option 表；沿用 map_hidden?/1 的键形态，兼容字符串/原子。
  defp area_look_options(%{acting_character: %{meta: meta}}) when is_map(meta) do
    Map.get(meta, :option) || Map.get(meta, "option") || %{}
  end

  defp area_look_options(_event), do: %{}

  # `option hints_hidden 1` 隐藏进入房间时的交互提示。
  # 用「反向键」而非 `hints 0`：OptionCommand 把 "0" 解析为 nil 并**删键**，
  # 若默认开启则「设为 0」反而等于开启，语义会反。与 map_hidden 保持一致。
  defp hints_hidden?(%{acting_character: %{meta: meta}}) when is_map(meta) do
    case Map.get(meta, :option) do
      options when is_map(options) ->
        case Map.fetch(options, "hints_hidden") do
          {:ok, value} -> truthy?(value)
          :error -> truthy?(Map.get(options, :hints_hidden))
        end

      _ ->
        false
    end
  end

  defp hints_hidden?(_event), do: false

  defp truthy?(value) when value in [nil, false, 0, "0", ""], do: false
  defp truthy?(_value), do: true

  # 运行期房述覆盖（对应 LPC `set("long", ...)`）。**仅当存在覆盖时才替换**：
  # `long_description/1` 无覆盖返回 nil，而无条件写 `description: nil` 会让
  # `LookView` 把 nil 混进文本列表 → `Kalevala.Output.Tags.parse_string(nil, ...)`
  # FunctionClauseError（任何一次 look 都崩，websocket 连接进程直接退出）。
  #
  # `characters` 为房间内角色快照，供依赖 `present(<npc>, this_object())`
  # 的动态 long() 使用（如逍遥青草坪的 zhenlong / 杜若 / 段誉 分支）。
  defp with_long_description(room, characters) do
    base =
      case Kantele.World.Room.long_description(room) do
        text when is_binary(text) and text != "" -> text
        _other -> Map.get(room, :description, "")
      end

    description = dynamic_long(base, room, characters)

    %{room | description: description}
  end

  # LPC room `long()` 动态分支：按 room id + 场内角色追加文字。
  # LookView 与 look2 文字版共用本入口（#58 起开放供 look2 调用）。
  def dynamic_long(base, room, characters) do
    cond do
      # 逍遥·青草坪：long() 按 zhenlong 状态与在场 NPC 分叉
      String.contains?(room.id || "", "qingcaop") ->
        qingcaop_long(base, room, characters)

      # #58 大理·泸水沿岸：黄裳（huang shang）在场时按是否开战追加描述
      room.id == "dali:lushui" ->
        lushui_long(base, characters)

      # #62 侠客岛·竹屋：南海神尼在场时按是否开战追加描述，并过 sort_string(msg, 64, 4)
      room.id == "xiakedao:zhuwu2" ->
        zhuwu2_long(base, characters)

      # #64 华山·山洞：独孤求败在场时按是否开战追加描述，并过 sort_string(msg, 64, 4)
      room.id == "huashan:shandong" ->
        shandong_long(base, characters)

      # #65 五毒教·洞穴：火把点燃后 recreate() 切换为平整石壁描述
      room.id == "wudu:dongxue" ->
        if Kantele.World.Room.get_state_by_id("wudu:dongxue", "lit") == 1 do
          Kantele.World.RoomActions.Wudu.Dongxue.lit_description()
        else
          base
        end

      true ->
        base
    end
  end

  # LPC d/huashan/shandong.c::long()：
  #   ob = present("dugu qiubai", this_object());
  #   if (!objectp(ob)) return sort_string(msg, 64, 4);
  #   if (!ob->is_fighting()) msg += "只见一人坐在地上，手中抱着一柄竹剑，翻了复去的看，也不知道在研究什么。\n";
  #   else msg += "只见一人正在与" + (ob->is_fighting(this_player()) ? "你" : "人") +
  #               "激战，竹剑施展开来竟然有诺大的威力，真是匪夷所思。\n";
  #   return sort_string(msg, 64, 4);
  defp shandong_long(base, characters) do
    msg =
      case Enum.find(List.wrap(characters), &character_present?([&1], "dugu qiubai", "独孤求败")) do
        nil ->
          base

        dugu ->
          if fighting?(dugu) do
            target = if fighting?(dugu, :player), do: "你", else: "人"
            base <> "只见一人正在与" <> target <> "激战，竹剑施展开来竟然有诺大的威力，真是匪夷所思。\n"
          else
            base <> "只见一人坐在地上，手中抱着一柄竹剑，翻了复去的看，也不知道在研究什么。\n"
          end
      end

    sort_string(msg, 64, 4)
  end

  # LPC d/dali/lushui.c::long()：
  #   if (!objectp(ob = present("huang shang", this_object()))) return sort_string(msg, 64, 4);
  #   if (!ob->is_fighting()) msg += "有一人沿江来回踱步，时而低头冥思，时而举头远望，似乎在想什么要紧的问题。";
  #   else msg += "只见一人正在与" + (ob->is_fighting(this_player()) ? "你" : "人") + "激战，进退之间，干净利索，没有一点花巧。";
  defp lushui_long(base, characters) do
    case Enum.find(List.wrap(characters), &character_present?([&1], "huang shang", "黄裳")) do
      nil ->
        base

      huang ->
        if fighting?(huang) do
          target = if fighting?(huang, :player), do: "你", else: "人"
          base <> "只见一人正在与" <> target <> "激战，进退之间，干净利索，没有一点花巧。"
        else
          base <>
            "有一人沿江来回踱步，时而低头冥思，时而举头远望，似乎在想什么要紧的问题。"
        end
    end
  end

  defp fighting?(character) do
    case Map.get(Map.get(character, :meta) || %{}, :combat) do
      %Kantele.Character.Combat{enemies: enemies} when is_list(enemies) -> enemies != []
      _ -> false
    end
  end

  defp fighting?(character, :player) do
    case Map.get(Map.get(character, :meta) || %{}, :combat) do
      %Kantele.Character.Combat{enemies: enemies} when is_list(enemies) ->
        Enum.any?(enemies, fn enemy ->
          is_map(enemy) and is_binary(Map.get(enemy, :id)) and
            String.starts_with?(Map.get(enemy, :id), "player:")
        end)

      _ ->
        false
    end
  end

  # LPC d/xiakedao/zhuwu2.c::long()：
  #   msg = query("long");
  #   if (!objectp(ob = present("nanhai shenni", this_object()))) return sort_string(msg, 64, 4);
  #   if (!ob->is_fighting()) msg += "一青衫老尼盘腿而坐，任由面前古灯闪烁，对你的来到视若无物。";
  #   else msg += "只见一人正在与" + (ob->is_fighting(this_player()) ? "你" : "人") +
  #               "激战，层层气浪震得竹屋摇摇欲坠。";
  #   return sort_string(msg, 64, 4);
  defp zhuwu2_long(base, characters) do
    msg =
      case Enum.find(List.wrap(characters), &character_present?([&1], "nanhai shenni", "南海神尼")) do
        nil ->
          base

        shenni ->
          if fighting?(shenni) do
            target = if fighting?(shenni, :player), do: "你", else: "人"
            base <> "只见一人正在与" <> target <> "激战，层层气浪震得竹屋摇摇欲坠。"
          else
            base <> "一青衫老尼盘腿而坐，任由面前古灯闪烁，对你的来到视若无物。"
          end
      end

    sort_string(msg, 64, 4)
  end

  # LPC simul_efun sort_string(input, width, prefix)：按中文显示宽度（非 ASCII 占 2 列）
  # 折行，行首 len 以 prefix 起步；标点/空格不换行（不重置 len）。
  @zhuwu2_no_break [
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
    "!",
    "'",
    ")",
    ",",
    ".",
    ":",
    ";",
    "?"
  ]
  defp sort_string(text, width, prefix) do
    {lines, _len, current} =
      String.graphemes(text || "")
      |> Enum.reduce({[], prefix, []}, fn grapheme, {lines, len, acc} ->
        {lines, len, acc} =
          if len >= width and grapheme != "\n" and grapheme not in @zhuwu2_no_break do
            {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
          else
            {lines, len, acc}
          end

        if grapheme == "\n" do
          {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
        else
          width_of = if String.to_charlist(grapheme) |> List.first() > 127, do: 2, else: 1
          {lines, len + width_of, [grapheme | acc]}
        end
      end)

    tail = Enum.reverse(current) |> Enum.join()
    lines = if tail == "", do: lines, else: [tail | lines]
    Enum.join(Enum.reverse(lines), "\n")
  end

  # LPC d/xiaoyao/qingcaop.c long()：
  #   query("zhenlong") 恒为 1（create() 中 set，全库无清除）→ 棋盘段；
  #   present("duan yanqing") → 怪客段（末句随 zhenlong 选「棋盘。」/「众人。」）；
  #   present("duan yu") → 有王语嫣/无王语嫣两段；
  #   最终 `query("long") + sort_string(msg, 54)`（sort_string 仅 54 列折行）。
  # 精确判定在场 NPC：先比中文名，再比 id 与 meta.aliases（含 "duan yu" 等拼音别名）。
  defp qingcaop_long(base, room, characters) do
    zhenlong? = zhenlong?(room_state(room))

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

  # 从 room 结构体中取 state Map（Kalevala.World.Room 结构体的 :state 字段）
  defp room_state(%{state: state}) when is_map(state), do: state
  defp room_state(_), do: %{}

  # LPC create() 中 set("zhenlong", 1) 且全库无清除 → 缺省为真；仅当显式 false/0 时关闭。
  defp zhenlong?(state) do
    case Map.get(state, "zhenlong") || Map.get(state, :zhenlong) do
      nil -> true
      false -> false
      0 -> false
      "0" -> false
      _ -> true
    end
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

  defp dead?(%{status: status, id: id}) when is_binary(status) do
    String.contains?(status, "尸体") or StatusTracker.dead?(id)
  end

  defp dead?(%{id: id}), do: StatusTracker.dead?(id)
  defp dead?(_), do: false

  # LPC `environment(ob)` 已经不是本房间：被 `get` 背走的人不该还站在地上。
  # 反查表见 `Kantele.Character.Carry`（ETS `:kantele_carried`）。
  defp carried_away?(character), do: Kantele.Character.Carry.carried?(Map.get(character, :id))
end

defmodule Kantele.World.Room.HintsEvent do
  @moduledoc """
  `hints` 主动查看当前房间的全部可交互命令（完整版，不做行数截断）。

  与 `LookEvent` 自动带出的简短提示共用 `InteractionHints` 聚合器；
  显式命令不受 `option hints_hidden` 影响（对齐 `map` / `map_hidden` 的关系）。
  """
  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.Character.LookView
  alias Kantele.World.InteractionHints

  def call(context, event) do
    characters =
      Enum.reject(context.characters, fn character ->
        character.id == event.acting_character.id or dead?(character) or carried_away?(character)
      end)

    item_instances =
      Enum.map(context.item_instances, fn item_instance ->
        %{item_instance | item: Kantele.World.Item.instance_item(item_instance)}
      end)

    lines =
      context.data
      |> InteractionHints.build(characters, item_instances, limit: :none)
      |> InteractionHints.lines(full: true)

    case lines do
      [] ->
        render(context, event.from_pid, CommandView, "text", %{
          text: "这里没有可列出的特殊交互。\n"
        })

      _ ->
        render(context, event.from_pid, LookView, "hints", %{lines: lines})
    end
  end

  defp dead?(%{status: status, id: id}) when is_binary(status) do
    String.contains?(status, "尸体") or Kantele.Character.Combat.StatusTracker.dead?(id)
  end

  defp dead?(%{id: id}), do: Kantele.Character.Combat.StatusTracker.dead?(id)
  defp dead?(_), do: false

  # 被背走的人不该出现在交互提示里（与 LookEvent 同一判定）。
  defp carried_away?(character), do: Kantele.Character.Carry.carried?(Map.get(character, :id))
end

defmodule Kantele.World.Room.MapEvent do
  import Kalevala.World.Room.Context

  alias Kantele.Character.MapView
  alias Kantele.World.ZoneCache

  def call(context, event) do
    x = context.data.x
    y = context.data.y
    z = context.data.z

    {:ok, mini_map} = ZoneCache.mini_map(context.data.zone_id, {x, y, z})

    context
    |> assign(:room, context.data)
    |> assign(:mini_map, mini_map)
    |> render(event.from_pid, MapView, "look", %{})
  end
end

defmodule Kantele.World.Room.ContextEvent do
  import Kalevala.World.Room.Context

  alias Kalevala.Verb
  alias Kalevala.World.Item
  alias Kantele.Character.ContextView
  alias Kantele.World.Items

  def call(context, %{from_pid: from_pid, data: %{type: :item, id: id}}) do
    item_instance =
      Enum.find(context.item_instances, fn item_instance ->
        item_instance.id == id
      end)

    case item_instance != nil do
      true ->
        handle_context(context, from_pid, item_instance)

      false ->
        handle_unknown(context, from_pid, id)
    end
  end

  defp handle_unknown(context, from_pid, id) do
    context
    |> assign(:context, "room")
    |> assign(:type, "item")
    |> assign(:id, id)
    |> render(from_pid, ContextView, "unknown")
  end

  defp handle_context(context, from_pid, item_instance) do
    item = Kantele.World.Item.fetch(item_instance.item_id)
    item_instance = %{item_instance | item: item}

    verbs = Item.context_verbs(item, %{location: "room"})
    verbs = Verb.replace_variables(verbs, %{id: item_instance.id})

    context
    |> assign(:context, "room")
    |> assign(:item_instance, item_instance)
    |> assign(:verbs, verbs)
    |> render(from_pid, ContextView, "item")
  end
end

defmodule Kantele.World.Room.SayEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    name = event.data["at"]
    character = find_local_character(context, name)
    data = Map.put(event.data, "at_character", character)
    event(context, event.from_pid, self(), event.topic, data)
  end

  defp find_local_character(context, name) do
    Enum.find(context.characters, fn character ->
      Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.TellEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    name = event.data.name
    character = find_local_character(context, name) || find_player_character(name)
    data = Map.put(event.data, :character, character)
    event(context, event.from_pid, self(), event.topic, data)
  end

  defp find_local_character(context, name) do
    find_character(context.characters, name)
  end

  defp find_player_character(name) do
    characters = Kantele.Character.Presence.characters()
    find_character(characters, name)
  end

  defp find_character(characters, name) do
    Enum.find(characters, fn character ->
      Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.WhisperEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    name = event.data.name
    character = find_local_character(context, name)
    data = Map.put(event.data, :character, character)
    event(context, event.from_pid, self(), event.topic, data)
  end

  defp find_local_character(context, name) do
    Enum.find(context.characters, fn character ->
      Kantele.World.Room.NameMatch.matches?(character, name)
    end)
  end
end

defmodule Kantele.World.Room.NotifyEvent do
  import Kalevala.World.Room.Context

  def call(context, event) do
    Enum.reduce(context.characters, context, fn character, context ->
      event(context, character.pid, event.from_pid, event.topic, event.data)
    end)
  end
end

defmodule Kantele.World.Room.CombatEvent do
  @moduledoc """
  房间侧战斗解析（对应 combatd.c 的环境职责）

  - `combat/attack`：按名字找到目标，向双方发 `combat/start`
  - `combat/strike`：校验双方同场后跑命中管线，广播文案并结算受击方
  - `combat/aggressive`：aggressive NPC 挑选在场玩家开战
  - `skills/learn`：找到师父 NPC 并转发授艺请求
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CharacterView
  alias Kantele.Character.Combat
  alias Kantele.Character.Combat.StatusTracker
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Npc.Attitude
  alias Kantele.Npc.EngageRule
  alias Kantele.Npc.Guarder
  alias Kantele.World.NpcActions.Helpers

  def call(context, event) do
    attacker = Enum.find(context.characters, &(&1.pid == event.from_pid))

    case attacker do
      nil -> context
      attacker -> dispatch(context, event, attacker)
    end
  end

  # ---- 开战请求 ----

  defp dispatch(context, %{topic: "combat/attack", data: %{name: name}} = event, attacker) do
    target =
      Enum.find(context.characters, fn character ->
        character.pid != attacker.pid &&
          safe_matches?(character, name)
      end)

    type = Map.get(event.data, :type, "fight")

    # ---- LPC fight.c 前置检查：qi 体力门槛 / 已在战斗（仅 fight 类型） ----
    context = fight_pre_check(context, attacker, target, type)

    case context do
      {:halt, ctx} ->
        ctx

      {:ok, ctx} ->
        # ---- LPC fight.c：can_speak=false 的目标，跳过挑战，直接 kill 语义开战 ----
        if type == "fight" and not is_nil(target) and not fight_can_speak?(target) do
          ctx = trigger_guarded_allies(ctx, attacker, target, "kill")
          engage(ctx, attacker, target, "kill")
        else
          # ---- LPC fight.c：广播挑战文案（仅 fight 类型，can_speak=true 时） ----
          ctx =
            if type == "fight" and not is_nil(target) do
              fight_challenge_broadcast(ctx, attacker, target)
            else
              ctx
            end

          # ---- LPC user.c accept_fight：玩家对玩家双向确认 ----
          # 仅 fight 类型 + 可说话目标 + 目标是玩家 时才需要双向确认；
          # NPC 目标走 EngageRule + Attitude 决策（已有）。
          ctx = fight_player_confirm(ctx, attacker, target, type)

          case ctx do
            {:halt, ctx} ->
              ctx

            {:ok, ctx} ->
              cond do
                no_fight?(ctx) ->
                  render(
                    ctx,
                    attacker.pid,
                    CommandView,
                    "text",
                    %{text: "此处乃习武清修之地，不可动手。\n"}
                  )

                is_nil(name) or name == "" ->
                  render(ctx, attacker.pid, CommandView, "text", %{text: "你要跟谁动手？\n"})

                name == attacker.name ->
                  render(ctx, attacker.pid, CommandView, "text", %{text: "你不能攻击自己。\n"})

                is_nil(target) ->
                  render(
                    ctx,
                    attacker.pid,
                    CharacterView,
                    "not-found",
                    %{name: name}
                  )

                dead?(target) or dead?(attacker) ->
                  render(
                    ctx,
                    attacker.pid,
                    CommandView,
                    "text",
                    %{text: "对方已经倒下了，刀剑无眼，何必赶尽杀绝。\n"}
                  )

                guarded_deny?(target, attacker, event) ->
                  # 被守护者拒绝被守护者杀害
                  msg = "你正在守护着#{target.name}，不能杀他！\n"
                  render(ctx, attacker.pid, CommandView, "text", %{text: msg})

                guarder_refuse?(target, attacker, event) ->
                  # LPC feature/guarder.c check_enemy：外门派 fight / 同门 fight 都 return 0
                  render(ctx, attacker.pid, CommandView, "text", %{
                    text: "#{target.name}#{guarder_refuse_msg(target, type)}"
                  })

                guarder_counter_kill?(target, attacker, event) ->
                  # LPC check_enemy 的 kill_ob 分支：守卫直接反击
                  # （外门派 hit/kill、同门 hit/kill）
                  engage(ctx, target, attacker, "kill")

                # 动态 handler 的判定可能有副作用（#816 阿紫给鼎会 set("swmuding", 0)），
                # 必须只算一次并把同一个 {:deny, msg} 用于渲染：旧代码这里再调一次
                # 静态 decide/3，既会 MatchError（动态拒绝但静态 accept=true），也会
                # 在第二次调用时把副作用重复执行。
                (deny = engage_rule_deny?(target, attacker, event)) != false ->
                  {_decision, msg} = deny

                  if is_binary(msg) and String.trim(msg) != "" do
                    render(ctx, attacker.pid, CommandView, "text", %{text: msg})
                  else
                    ctx
                  end

                true ->
                  # LPC 基类 inherit/char/npc.c 的 accept_fight 默认行为：
                  # 基于 attitude + qi/jing 百分比做动态判定（详见 Attitude.decide_fight/4）
                  case attitude_decision(target, attacker, type) do
                    {:refuse, msg} ->
                      # LPC accept_fight 的拒战分支（气血不足 / friendly / 已在打且非 heroism）
                      render(ctx, attacker.pid, CommandView, "text", %{
                        text: "#{target.name}#{msg}"
                      })

                    {:kill, msg} ->
                      # LPC accept_hit 的翻脸分支：说完直接反杀
                      render(ctx, attacker.pid, CommandView, "text", %{text: msg})

                      engage(ctx, target, attacker, "kill")

                    {:engage, attitude_msg} ->
                      # 正常接战。若 UCL 配了 accept: true + 自定义 msg，优先用 UCL 台词
                      # （LPC NPC 自写 accept_fight 返回 1 + say msg）；否则用态度 msg。
                      final_msg =
                        case engage_rule_allow_msg(target, event) do
                          nil -> attitude_msg
                          :skip -> nil
                          rule_msg when is_binary(rule_msg) -> rule_msg
                        end

                      ctx =
                        if is_binary(final_msg) and String.trim(final_msg) != "" do
                          render(ctx, attacker.pid, CommandView, "text", %{text: final_msg})
                        else
                          ctx
                        end

                      trigger_guarded_allies(ctx, attacker, target, type)
                      engage(ctx, attacker, target, type)
                  end
              end
          end
        end
    end
  end

  # ---- LPC user.c accept_fight：玩家对玩家双向确认 ----
  # 仅 fight 类型 + 目标是玩家 时才需要双向确认；
  # NPC 目标走 EngageRule + Attitude 决策（已有）。
  #
  # pending/fight 存于 context.data["pending/fight"]，形如 %{challenger_id => target_id}，
  # 会话态，随房间状态持久化，跨命令周期可见。
  defp fight_player_confirm(context, attacker, target, type) do
    cond do
      type != "fight" ->
        {:ok, context}

      is_nil(target) ->
        {:ok, context}

      not match?(%Kantele.Character.PlayerMeta{}, target.meta) ->
        # NPC 目标，不需要双向确认
        {:ok, context}

      Map.get(context.data, "pending/fight", %{})[target.id] == attacker.id ->
        # 双向确认通过：清理 attacker 的 pending/fight，继续进入 engage
        pending =
          Map.get(context.data, "pending/fight", %{})
          |> Map.delete(attacker.id)

        {:ok, %{context | data: Map.put(context.data, "pending/fight", pending)}}

      true ->
        # 尚未双向确认：设置 attacker 的 pending/fight，向双方渲染提示，不开战
        pending = Map.get(context.data, "pending/fight", %{})
        old_target_id = pending[attacker.id]

        context =
          if old_target_id && old_target_id != target.id do
            # 通知旧 pending 目标：挑战者取消了和对方比试的念头
            old_target = Enum.find(context.characters, &(&1.id == old_target_id))

            case old_target do
              nil ->
                context

              %{} = ot ->
                render(
                  context,
                  ot.pid,
                  CommandView,
                  "text",
                  %{text: "#{attacker.name}取消了和你比试的念头。\n"}
                )
            end
          else
            context
          end

        pending = Map.put(pending, attacker.id, target.id)
        context = %{context | data: Map.put(context.data, "pending/fight", pending)}

        # 向挑战者提示：必须等对方同意
        context =
          render(
            context,
            attacker.pid,
            CommandView,
            "text",
            %{text: "由于对方是由玩家控制的人物，你必须等对方同意才能进行比试。\n"}
          )

        # 向被挑战方提示：请也对挑战者下一次 fight 指令
        context =
          render(
            context,
            target.pid,
            CommandView,
            "text",
            %{text: "如果你愿意和对方进行比试，请你也对#{attacker.name}下一次 fight 指令。\n"}
          )

        {:halt, context}
    end
  end

  # ---- LPC fight.c L29-30：me->query("qi") < me->query("max_qi") * 3 / 10 ----
  defp fight_qi_insufficient?(attacker) do
    vitals = attacker.meta.vitals || %Kantele.Character.Vitals{}
    qi = Map.get(vitals, :qi) || 0
    max_qi = Map.get(vitals, :max_qi) || 0
    max_qi > 0 and qi < max_qi * 3 / 10
  end

  # ---- LPC fight.c L23-24：obj->is_fighting(me) ----
  defp fight_already_fighting?(nil, _attacker), do: false

  defp fight_already_fighting?(target, attacker) do
    Combat.enemy?(attacker.meta.combat, target.id)
  end

  # ---- LPC fight.c L35：obj->query("can_speak") ----
  defp fight_can_speak?(target) do
    target.attributes["can_speak"] == true and target.attributes["not_living"] != true
  end

  # ---- LPC fight.c L37：message_vision 挑战文案广播 ----
  # "$N对著$n说道：{self}{attacker_name}，领教{respect_title}的高招！"
  defp fight_challenge_broadcast(context, attacker, target) do
    self_title = Helpers.self(attacker)
    respect_title = Helpers.respect(target)
    attacker_name = attacker.name
    target_name = target.name

    template = "\n$N对著$n说道：#{self_title}#{attacker_name}，领教#{respect_title}的高招！\n\n"

    Enum.reduce(context.characters, context, fn char, acc ->
      text =
        cond do
          char.pid == attacker.pid ->
            String.replace(String.replace(template, "$N", "你"), "$n", target_name)

          char.pid == target.pid ->
            String.replace(String.replace(template, "$N", attacker_name), "$n", "你")

          true ->
            String.replace(String.replace(template, "$N", attacker_name), "$n", target_name)
        end

      render(acc, char.pid, CommandView, "text", %{text: text})
    end)
  end

  # ---- LPC fight.c 前置检查入口：qi 体力 / 已在战斗（仅 fight 类型） ----
  # 返回 {:halt, context}（已渲染错误文案，直接返回）或 {:ok, context}（继续）
  defp fight_pre_check(context, attacker, target, type) do
    cond do
      type == "fight" and fight_qi_insufficient?(attacker) ->
        {:halt, render(context, attacker.pid, CommandView, "text", %{text: "你现在没有力气战斗了。\n"})}

      type == "fight" and fight_already_fighting?(target, attacker) ->
        {:halt, render(context, attacker.pid, CommandView, "text", %{text: "加油！加油！加油！\n"})}

      true ->
        {:ok, context}
    end
  end

  # ---- LPC `inherit/char/npc.c` 的 attitude 分支 ----
  #
  # attitude 决定的是「被挑战/攻击/杀时接不接、说什么」，**不决定主动攻击**
  # （后者来自 attack() / 心跳 / chat_msg）。
  #
  # LPC 的优先顺序（npc.c 的 accept_* 开头）：
  #   1. 守卫      -> check_enemy（已由上面的 guarder_* 分支处理）
  #   2. NPC 自写   -> accept_fight/hit/kill（已由 engage_rule_deny? 处理）
  #   3. 否则       -> switch (query("attitude"))  <- 这里
  #
  # 所以只有「不是守卫、且 NPC 没自己写 accept_*、且没被 engage_rule 拒绝」
  # 才会落到 attitude 上。
  defp attitude_decision(target, attacker, type) do
    att = attitude_of(target)
    already_fighting = Combat.enemy?(target.meta.combat, attacker.id)

    case type do
      "kill" ->
        Attitude.decide_kill(att)

      "hit" ->
        Attitude.decide_hit(att, vitals_pct(target, :qi), vitals_pct(target, :jing))

      _ ->
        Attitude.decide_fight(
          att,
          vitals_pct(target, :qi),
          vitals_pct(target, :jing),
          already_fighting
        )
    end
  end

  defp attitude_of(%{meta: %{combat_config: %Kantele.Character.NPCConfig{attitude: att}}})
       when is_binary(att),
       do: att

  defp attitude_of(_), do: nil

  # LPC: `perqi = (int)query("qi") * 100 / query("max_qi")`
  defp vitals_pct(%{meta: %{vitals: vitals}}, key) do
    cur = Map.get(vitals || %{}, key) || 0
    max = Map.get(vitals || %{}, String.to_atom("max_" <> to_string(key))) || 0
    Attitude.pct(cur, max)
  end

  defp vitals_pct(_character, _key), do: 100

  # ---- 偷袭请求 ----

  defp dispatch(context, %{topic: "combat/touxi", data: %{name: name}} = event, attacker) do
    target =
      Enum.find(context.characters, fn character ->
        character.pid != attacker.pid &&
          safe_matches?(character, name)
      end)

    cond do
      no_fight?(context) ->
        render(
          context,
          attacker.pid,
          CommandView,
          "text",
          %{text: "这里禁止战斗。\n"}
        )

      is_nil(name) or name == "" ->
        render(context, attacker.pid, CommandView, "text", %{text: "你想偷袭谁？\n"})

      is_nil(target) ->
        render(context, attacker.pid, CommandView, "text", %{text: "这里没有这个人。\n"})

      !is_character?(target) ->
        render(context, attacker.pid, CommandView, "text", %{text: "看清楚一点，那并不是生物。\n"})

      is_fighting_with?(target, attacker) ->
        render(context, attacker.pid, CommandView, "text", %{text: "你已经在战斗中了，还想偷袭？\n"})

      dead?(target) or dead?(attacker) ->
        render(context, attacker.pid, CommandView, "text", %{text: "对方都已经这样了，你还用得着偷袭吗？\n"})

      target.id == attacker.id ->
        render(context, attacker.pid, CommandView, "text", %{text: "偷袭自己？别这么想不开。\n"})

      true ->
        touxi_messages(context, attacker, target)
        engage_touxi(context, attacker, target)
    end
  end

  defp is_character?(character) do
    Map.has_key?(character, :name)
  end

  defp is_fighting_with?(target, attacker) do
    # Simplified check - in real combat would check target's enemy list
    false
  end

  defp touxi_messages(context, attacker, target) do
    render(context, attacker.pid, CommandView, "text", text: "\n你猛的飞身纵起，直扑#{target.name}而去。\n")

    render(context, target.pid, CommandView, "text", text: "\n#{attacker.name}忽然向你扑来，来势甚为迅猛。\n")

    context
  end

  defp engage_touxi(context, initiator, target) do
    context
    |> start_combat_touxi(target, initiator)
    |> engage(initiator, target)
  end

  defp start_combat_touxi(context, character, touxi_target) do
    event(context, character.pid, self(), "combat/start", %{
      enemy: ref(touxi_target),
      initiator_id: touxi_target.id,
      touxi?: true
    })
  end

  # ---- aggressive NPC ----

  defp dispatch(context, %{topic: "combat/aggressive"} = event, npc) do
    cond do
      dead?(npc) ->
        context

      no_fight?(context) ->
        # 禁斗之地 aggressive NPC 也不主动开战
        context

      true ->
        players = players_in_room(context)

        case players do
          [] ->
            context

          players ->
            # 仇恨优先（A9/P11）：记仇目标在场则优先开战，否则随机
            hated_ids = Map.get(event.data, :hated_ids, [])

            victim = Enum.find(players, &(&1.id in hated_ids)) || Enum.random(players)

            engage(context, npc, victim, Map.get(event.data, :type, "kill"))
        end
    end
  end

  # ---- 学习 ----

  defp dispatch(context, %{topic: "skills/learn"} = event, student) do
    teacher =
      Enum.find(context.characters, fn character ->
        character.pid != student.pid &&
          safe_matches?(character, event.data.name)
      end)

    case teacher do
      nil ->
        render(
          context,
          student.pid,
          CommandView,
          "text",
          %{text: "这里没有这个人。\n"}
        )

      teacher ->
        # 学生属性由命令层随事件携带（房间上下文中的角色是 Trimmed 版本）。
        # 注意：vitals/family/env/spouse/equipped 必须**原样转发**，否则师父侧
        # `valid_learn/2` 的 max_neili 门、SectMaster 门派门与持械门会静默失效
        # （缺字段 → 各技能的防御式读取回落 nil → 门槛被跳过）。
        event(context, teacher.pid, student.pid, "skills/teach", %{
          skill: event.data.skill,
          times: Map.get(event.data, :times, 1),
          student_stats: event.data.student_stats,
          student_vitals: Map.get(event.data, :student_vitals),
          # #925 顾炎武学费门：原样转发学生铜钱，缺字段则学费判定按 0 处理。
          student_coins: Map.get(event.data, :student_coins),
          student_family: Map.get(event.data, :student_family),
          student_env: Map.get(event.data, :student_env),
          student_spouse: Map.get(event.data, :student_spouse),
          # #879 条件 no_teach 解锁：师父侧 SectMaster.teachable?/3 读学生 marks
          # 判定 can_learn/<family>/<skill> 是否已解锁；缺字段 → marks 回落 %{} → 未解锁。
          student_marks: Map.get(event.data, :student_marks),
          student_character: Map.get(event.data, :student_character),
          student_equipped: Map.get(event.data, :student_equipped),
          reply_to: student.pid
        })
    end
  end

  # 防御版匹配：名字缺失/异形时不崩溃
  defp safe_matches?(character, keyword) when is_binary(keyword),
    do: Kantele.World.Room.NameMatch.matches?(character, keyword)

  defp safe_matches?(_character, _other), do: false

  # 房间是否禁止动手（flags 含 "no_fight"，A5/D2）
  defp no_fight?(context) do
    case context.data do
      %{flags: flags} when is_list(flags) -> "no_fight" in flags
      _ -> false
    end
  end

  defp dispatch(context, _event, _attacker), do: context

  # ---- 双方入场 ----

  defp engage(context, initiator, target), do: engage(context, initiator, target, "fight")

  defp engage(context, initiator, target, type) do
    # #968 LPC competition_with(ob)：周伯通 accept_fight 成功后双方互记 competitor
    # 并以 duel 语义开战；普通 fight 仍保持原类型。
    type = if EngageRule.competition?(target.meta, type), do: "duel", else: type

    context
    |> maybe_start_fight(initiator, target, type)
    |> start_combat(target, initiator, type)
    |> start_combat(initiator, target, type)
    |> maybe_summon_coagents(initiator, target, type)
    |> maybe_rescue_allies(initiator, target, type)
    |> maybe_shaolin_promotion(initiator, target, type)
  end

  # #913 LPC kurong.c::start_fight(object me)：
  #
  #   void start_fight(object me)
  #   {
  #       if (!living(this_object())) return;
  #       if (base_name(environment()) != query("startroom") || is_killing(me->query("id")))
  #       { command("say 那就打吧。"); return; }
  #       if (is_fighting()) command("chat 哈哈！...也来添乱？");
  #       else               command("chat 哼！好你个...那就来吧！");
  #       obs = present(names[i]) 中 living 者;
  #       if (msg) command("say " + msg + "，大家一起把这贼子杀了！");
  #       else     command("say 也罢，就由老僧我来超度你吧！");
  #       obs->kill_ob(me); kill_ob(me);
  #       close_exit();
  #       if (random(2) == 1) { 刷鸠摩智; move(environment()); kill_ob(me); say; }
  #   }
  #
  # 语义：被打（hit）/被杀（kill）时，枯荣把牟尼堂里的四僧一起拉进战斗、封门，
  # 并有 50% 概率动态刷出鸠摩智。`fight`（切磋）由 accept=false 直接拒绝，不触发。
  #
  # 配置来自 `meta.engage[:start_fight]`（loader.parse_start_fight/1），
  # 由 UCL `engage.start_fight` 块提供。未配置的 NPC 完全不受影响。
  defp maybe_start_fight(context, initiator, target, type) do
    case start_fight_config(target, type) do
      nil ->
        maybe_delegate_start_fight(context, initiator, target, type)

      cfg ->
        cond do
          dead?(target) ->
            context

          # LPC: environment() != startroom 或 已在追杀此人 → 只说一句「那就打吧。」
          not start_fight_in_startroom?(context, target) or
              start_fight_killing?(target, initiator) ->
            start_fight_say(context, target, cfg.refuse_say)

          true ->
            do_start_fight(context, initiator, target, cfg)
        end
    end
  end

  # #917 LPC ben.h：本寺僧人被 hit/kill 时，若未在杀此人且枯荣在场，先喊一句
  # 「枯荣大师！这<rude>打上门来了！」再 `kr->start_fight(ob)`（把枯荣的
  # start_fight 配置整套执行）。
  defp maybe_delegate_start_fight(context, initiator, target, type) do
    case start_fight_via_config(target, type) do
      nil ->
        context

      %{npc: npc_key, say: say} ->
        cond do
          dead?(target) ->
            context

          start_fight_killing?(target, initiator) ->
            context

          true ->
            case find_ally(context.characters, npc_key, target, MapSet.new([target.pid])) do
              nil ->
                context

              ally ->
                context =
                  if is_binary(say) do
                    start_fight_say(context, target, interpolate(say, initiator))
                  else
                    context
                  end

                case start_fight_config(ally, type) do
                  nil -> context
                  cfg -> do_start_fight(context, initiator, ally, cfg)
                end
            end
        end
    end
  end

  defp start_fight_via_config(%{meta: %{engage: engage}}, type) when is_map(engage) do
    case Map.get(engage, String.to_atom(type)) do
      %{start_fight_via: %{npc: _} = via} -> via
      _ -> nil
    end
  end

  defp start_fight_via_config(_target, _type), do: nil

  defp start_fight_config(%{meta: %{engage: %{start_fight: cfg}}}, type)
       when is_map(cfg) do
    if type in (cfg[:types] || ["hit", "kill"]), do: cfg, else: nil
  end

  defp start_fight_config(_target, _type), do: nil

  # LPC `base_name(environment()) != query("startroom")`：枯荣的 startroom 就是
  # 牟尼堂（room_characters 注入的 spawn_room_id）。
  defp start_fight_in_startroom?(context, target) do
    current = Map.get(context.data, :id) || target.room_id

    startroom =
      case Map.get(target.meta || %{}, :combat_config) do
        %Kantele.Character.NPCConfig{spawn_room_id: id} when is_binary(id) -> id
        _ -> Map.get(target.meta || %{}, :startroom)
      end

    is_nil(startroom) or startroom == current
  end

  # LPC `is_killing(me->query("id"))`：枯荣已经把此人列为追杀对象。
  defp start_fight_killing?(target, initiator) do
    case Map.get(target.meta || %{}, :combat) do
      %Kantele.Character.Combat{enemies: enemies} when is_list(enemies) ->
        Enum.any?(enemies, fn enemy -> Map.get(enemy, :id) == initiator.id end)

      _ ->
        false
    end
  end

  defp do_start_fight(context, initiator, target, cfg) do
    # ① chat：is_fighting() 分支
    context =
      if start_fight_fighting?(target) do
        start_fight_chat(context, target, cfg.chat_fighting, initiator)
      else
        start_fight_chat(context, target, cfg.chat_start, initiator)
      end

    # ② 收集同房间、活着、名字命中的僧人
    {allies, names} = start_fight_allies(context, target, cfg.names)

    # ③ say
    context =
      case names do
        [] ->
          start_fight_say(context, target, cfg.self_say)

        _ ->
          start_fight_say(context, target, Enum.join(names, "、") <> (cfg.ally_say || ""))
      end

    # ④ 众僧 kill_ob(me)：LPC `obs->kill_ob(me)` 只让僧人攻击玩家，不再递归触发
    # 各自的 accept_* / start_fight（否则 ben.h 的委托会无限互相调用）。
    context =
      Enum.reduce(allies, context, fn ally, acc ->
        if not dead?(ally) and ally.pid != initiator.pid do
          acc
          |> start_combat(ally, initiator, "kill")
          |> start_combat(initiator, ally, "kill")
        else
          acc
        end
      end)

    # ⑤ close_exit
    context = start_fight_close_exit(context, target, cfg.close_exit)

    # ⑥ 50% 刷鸠摩智
    start_fight_spawn(context, initiator, cfg.spawn)
  end

  defp start_fight_fighting?(target) do
    case Map.get(target.meta || %{}, :combat) do
      %Kantele.Character.Combat{} = combat -> Kantele.Character.Combat.fighting?(combat)
      _ -> false
    end
  end

  defp start_fight_allies(context, target, names) do
    Enum.reduce(names, {[], []}, fn keyword, {allies, labels} ->
      case find_ally(context.characters, keyword, target, MapSet.new(Enum.map(allies, & &1.pid))) do
        nil ->
          {allies, labels}

        ally ->
          {allies ++ [ally], labels ++ [ally.name]}
      end
    end)
  end

  defp start_fight_chat(context, target, template, initiator) when is_binary(template) do
    Kantele.Communication.announce("chat", "#{target.name}：#{interpolate(template, initiator)}")
    context
  end

  defp start_fight_chat(context, _target, _template, _initiator), do: context

  # LPC `me->query("name")` / `RANK_D->query_rude(me)` 插槽。
  defp interpolate(text, initiator) do
    text
    |> String.replace("{name}", to_string(initiator.name))
    |> String.replace("{rude}", Kantele.World.NpcActions.Helpers.rude(initiator))
  end

  defp start_fight_say(context, target, text) when is_binary(text) do
    room_id = Map.get(context.data, :id) || target.room_id

    if is_binary(room_id) do
      Kantele.World.Room.tell_room(%{id: room_id}, "#{target.name}说道：#{text}\n")
    end

    context
  end

  defp start_fight_say(context, _target, _text), do: context

  # LPC close_exit()：
  #   message_vision("$N劈空一掌，登时将大门闭上。\n", this_object());
  #   here->delete("exits");
  #   message("vision", "忽然“砰”的一下" + room->query("short") + "的大门闭上了。\n", room);
  #   room->delete("exits/south");
  defp start_fight_close_exit(context, target, nil), do: context

  defp start_fight_close_exit(context, target, cfg) do
    here = Map.get(context.data, :id) || target.room_id
    zone_id = here |> to_string() |> String.split(":") |> hd()

    if is_binary(cfg.vision) do
      Kantele.World.Room.tell_room(%{id: here}, String.replace(cfg.vision, "$N", target.name))
    end

    # here->delete("exits")：整表删除
    Kantele.World.Room.clear_exits(here)

    if is_binary(cfg.room) do
      other = "#{zone_id}:#{cfg.room}"

      if is_binary(cfg.room_vision) do
        Kantele.World.Room.tell_room(%{id: other}, cfg.room_vision)
      end

      if is_binary(cfg.room_dir) do
        Kantele.World.Room.delete_exit(other, cfg.room_dir)
      end
    end

    context
  end

  # LPC: if (random(2) == 1) { ob = new(.../jiumozhi.c); ob->move(environment());
  #        ob->kill_ob(me); ob->force_me("say 竟然敢坏法王的好事！"); }
  #
  # #915：CharacterSupervisor.global_name/1 返回 GenServer 的 `{:global, name}`
  # 形式，`:global.whereis_name/1` 要的是内层 name；此前传外层元组恒 nil，
  # 动态刷鸠摩智因此静默失败。统一用 `GenServer.whereis/1`。
  defp start_fight_spawn(context, _initiator, nil), do: context

  defp start_fight_spawn(context, initiator, cfg) do
    chance = cfg[:chance] || 1

    if is_binary(cfg[:npc]) and chance > 0 and :rand.uniform(chance) == 1 do
      spawn_start_fight_npc(context, initiator, cfg)
    else
      context
    end
  end

  defp spawn_start_fight_npc(context, initiator, cfg) do
    room_id = Map.get(context.data, :id)

    with true <- is_binary(room_id),
         %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(cfg.npc),
         zone_id = room_id |> String.split(":") |> hd(),
         sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)),
         npc = clone_start_fight_npc(proto, room_id, zone_id),
         {:ok, pid} <- safe_start_character(npc, sup) do
      if is_binary(cfg[:say]) do
        Kantele.World.Room.tell_room(%{id: room_id}, "#{proto.name}说道：#{cfg[:say]}\n")
      end

      # ob->kill_ob(me)：让新刷出的 NPC 主动攻击玩家
      start_combat(context, %{pid: pid, id: npc.id}, initiator, "kill")
    else
      _ -> context
    end
  end

  defp clone_start_fight_npc(proto, room_id, zone_id) do
    combat_config =
      case Map.get(proto.meta || %{}, :combat_config) do
        %Kantele.Character.NPCConfig{} = cfg ->
          %{cfg | spawn_room_id: room_id}

        _ ->
          %Kantele.Character.NPCConfig{spawn_room_id: room_id}
      end

    %{
      proto
      | id: Kalevala.Character.generate_id(),
        room_id: room_id,
        meta: %{
          proto.meta
          | zone_id: zone_id,
            combat: Kantele.Character.Combat.new(),
            combat_config: combat_config
        }
    }
  end

  defp safe_start_character(npc, supervisor) do
    Kalevala.World.start_character(npc,
      supervisor_name: supervisor,
      communication_module: Kantele.Communication,
      initial_controller: Kantele.Character.SpawnController,
      quit_view: {Kantele.Character.QuitView, "disconnected"}
    )
  rescue
    _ -> :error
  catch
    _, _ -> :error
  end

  # #1027 目标侧群体助战（LPC wenwanfu.c::kill_ob）：
  #
  #     void kill_ob(object ob)
  #     {
  #         set_temp("my_killer", ob);
  #         ::kill_ob(ob);
  #         foreach (ob in all_inventory(environment())) {
  #             if (present("lingxiao dizi", ...) ...
  #                 ob->kill_ob(this_object());
  #         }
  #     }
  #
  # ex 端没有 `my_killer` 临时槽（LPC 用它把「凶手」递给被调用的 kill_ob），
  # 这里直接用本次攻击者，语义等价。只对 `meta.rescue.types` 内的开战类型触发
  # （闻万夫只响应 kill），先按 `rescue.vision` 广播一句助战台词，再让同房间
  # 的 `npc_ids` 各自 engage 攻击者。
  # `rescue` 是 Elixir 保留字，局部变量用 rescue_cfg 代替。
  defp maybe_rescue_allies(context, initiator, target, type) do
    rescue_cfg = Map.get(target.meta || %{}, :rescue)

    if is_map(rescue_cfg) and type in (Map.get(rescue_cfg, :types) || ["kill"]) do
      context = broadcast_rescue_vision(context, target, rescue_cfg)

      (Map.get(rescue_cfg, :npc_ids) || [])
      |> Enum.reduce({context, MapSet.new([target.pid])}, fn keyword, {acc, engaged} ->
        # LPC wenwanfu.c 找 "lingxiao dizi" / "dizi 2" / "dizi 3" 三个**不同**弟子。
        # npc_ids 里同名重复（npc 只能按名字表达「再找一个」），所以已参战者要排除，
        # 否则三个 keyword 会全部命中第一个弟子，只叫来一个帮手。
        ally = find_ally(acc.characters, keyword, target, engaged)

        if ally and not dead?(ally) and ally.pid != initiator.pid do
          engage(acc, ally, initiator, "kill")
          {acc, MapSet.put(engaged, ally.pid)}
        else
          {acc, engaged}
        end
      end)
      |> elem(0)
    else
      context
    end
  end

  # LPC `present("lingxiao dizi", where)` 走的是 NPC 的 id 表（set_name 的第二参数
  # 别名列表），不是显示名。房间侧的 NameMatch 只吃角色 name（中文名），所以这里
  # 同时匹配 name 与 meta.aliases（小写比较），否则 rescue/coagents 永远找不到人。
  defp find_ally(characters, keyword, target, engaged) do
    characters
    |> Enum.reject(&(&1.pid == target.pid or MapSet.member?(engaged, &1.pid)))
    |> Enum.find(fn character ->
      not dead?(character) and ally_matches?(character, keyword)
    end)
  end

  defp ally_matches?(character, keyword) when is_binary(keyword) do
    keyword = String.downcase(String.trim(keyword))

    names =
      [character.name | Map.get(character.meta || %{}, :aliases, [])]
      |> Enum.flat_map(fn
        n when is_binary(n) -> [String.downcase(n)]
        _ -> []
      end)

    name = character.name |> to_string() |> String.downcase()

    name == keyword or String.starts_with?(name, "#{keyword} ") or keyword in names
  end

  defp ally_matches?(_character, _keyword), do: false

  defp broadcast_rescue_vision(context, target, rescue_cfg) do
    vision = Map.get(rescue_cfg, :vision)

    room = %Kantele.World.Room{id: Map.get(context.data, :id) || target.room_id}

    if is_binary(vision) and byte_size(vision) > 0 do
      Kantele.World.Room.tell_room(room, vision)
      context
    else
      context
    end
  end

  # LPC qing/cheng/hui/dao.h 的 `accept_fight(ob)`：开战后 NPC 起 1 拍
  # `call_out("checking", 1, me, ob)` 轮询胜负。ex 的 checking 跑在 NPC 进程，
  # 所以房间在 engage 完成后把规则投递给 NPC，由它自己决定何时发推荐信。
  defp maybe_shaolin_promotion(context, initiator, target, type)
       when type in ["fight", "duel"] do
    rule = Kantele.Npc.EngageRule.engage_rule(target.meta || %{}, "fight")

    if is_map(rule) and Map.get(rule, :kind) == "shaolin_promotion" do
      event(context, target.pid, self(), "shaolin_promotion/accept-fight", %{
        player_id: initiator.id,
        player_name: initiator.name,
        rule: rule
      })
    else
      context
    end
  end

  defp maybe_shaolin_promotion(context, _initiator, _target, _type), do: context

  # LPC feature/attack.c:104-108 —— 唯一的 kill_enemy 调用点：
  #
  #     enemy += ({ ob });
  #     if (this_object()->is_guarder() && is_killing(ob->query("id")))
  #         this_object()->kill_enemy(ob);      // guarder will look for help
  #
  # 两个要点：① 是**攻击方**（this_object()）为守卫时才调，不是被打方；
  # ② 只有「杀」才呼唤帮手，fight/hit 不调。
  defp maybe_summon_coagents(context, initiator, _target, type) do
    if type == "kill" and guarder_config?(initiator) do
      initiator
      |> guarder_coagent_opts(context)
      |> Guarder.kill_enemy()
      |> case do
        {:helpers_notified, helpers} ->
          Enum.reduce(helpers, context, &notify_coagent(&2, &1, initiator))

        # LPC 里 coagents 为空 / 不在 startroom 时**直接 return，一句话都不说**
        _ ->
          context
      end
    else
      context
    end
  end

  defp guarder_coagent_opts(guarder, context) do
    %{
      coagents: Map.get(guarder.meta, :coagents) || [],
      startroom: guarder.meta.combat_config && guarder.meta.combat_config.spawn_room_id,
      current_room: Map.get(context.data, :id) || guarder.room_id,
      enemy_id: nil,
      enemy_name: nil,
      enemy_in_target_room?: true
    }
  end

  # 帮手所在处先广播 LPC 的「大家快来帮忙啊」，再交由 Coagent.start_help 决策。
  defp notify_coagent(context, helper, guarder) do
    case event(context, self(), self(), "coagent/summon", %{
           guarder_id: guarder.id,
           coagent_id: Map.get(helper, :id),
           startroom: Map.get(helper, :startroom),
           target_id: Map.get(helper, :target_id)
         }) do
      ctx -> ctx
    end
  end

  # GAP #912：同 `Kantele.World.Room.TeamRequestEvent.start_combat/3`，
  # 发起方完整快照在此可得，先把 `RANK_D->query_rude` 结果算进 ref 再下发。
  defp start_combat(context, character, initiator, type) do
    event(context, character.pid, self(), "combat/start", %{
      enemy: Map.put(ref(initiator), :rude, Kantele.World.NpcActions.Helpers.rude(initiator)),
      initiator_id: initiator.id,
      type: type
    })
  end

  defp ref(character),
    do: %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}

  # 房间上下文中的角色是 Trimmed 版本（无 combat 标记），
  # 尸体判定依赖 die 时写入的 status 文案
  defp dead?(%{status: status, id: id}) when is_binary(status) do
    String.contains?(status, "尸体") or StatusTracker.dead?(id)
  end

  defp dead?(%{id: id}), do: StatusTracker.dead?(id)
  defp dead?(_), do: false

  # ---- 守卫敌对判定（Guarder.check_enemy 接线） ----

  defp guarder_config?(character) do
    case Map.get(character.meta, :guarder) do
      nil -> false
      guarder -> guarder && Guarder.is_guarder?(character)
    end
  end

  defp guarder_decision(target, attacker, event) do
    Guarder.check_enemy(%{
      my_family: Map.get(target.meta.guarder, :family),
      my_name: target.name,
      enemy_family: Map.get(attacker.meta.family || %{}, :name),
      enemy_name: attacker.name,
      enemy_id: attacker.id,
      type: Map.get(event.data, :type, "fight")
    })
  end

  # LPC feature/guarder.c:142-191 check_enemy 的四种反应，拆成三路：
  # 拒绝交战 / 守卫反击 / 不干预。

  defp guarder_refuse?(target, attacker, event) do
    guarder_config?(target) and
      match?({:refuse, _}, guarder_decision(target, attacker, event))
  end

  defp guarder_counter_kill?(target, attacker, event) do
    guarder_config?(target) and
      match?({:kill, _}, guarder_decision(target, attacker, event))
  end

  # LPC:152 / LPC:184 的拒绝语，可被 guarder.msgs 的 refuse_fight 覆盖
  defp guarder_refuse_msg(target, _type) do
    msgs = target.meta.guarder.msgs || %{}

    Map.get(msgs, :refuse_fight) || "我现在没空。\n"
  end

  # ---- NPC 开战接受规则（accept_fight/hit/kill → engage，见 EngageRule） ----

  # 返回 `{:deny, msg}`（供 cond 直接渲染同一份文案）或 false。
  defp engage_rule_deny?(target, attacker, event) do
    case EngageRule.decide(
           target.meta,
           Map.get(event.data, :type, "fight"),
           target.name,
           target,
           attacker
         ) do
      {:deny, _} = deny -> deny
      _ -> false
    end
  end

  # accept=true 且带台词的规则（LPC NPC 自写 accept_hit/accept_kill 的 say）。
  # 返回 `:skip` 表示「有自写 accept 但台词由 start_fight_via 等其它路径输出」——
  # 用于压掉通用 attitude 台词，且本处不重复渲染。
  defp engage_rule_allow_msg(target, event) do
    type = Map.get(event.data, :type, "fight")

    case EngageRule.engage_rule(target.meta, type) do
      %{accept: true, msg: msg} when is_binary(msg) and msg != "" -> msg
      %{accept: true, start_fight_via: %{npc: _}} -> :skip
      _ -> nil
    end
  end

  defp players_in_room(context) do
    player_ids = MapSet.new(Kantele.Character.Presence.characters(), & &1.id)

    Enum.filter(context.characters, fn character ->
      dead?(character) == false and MapSet.member?(player_ids, character.id)
    end)
  end

  # ---- 玩家守卫联动（F_ATTACK guarded，LPC guard.c）----

  defp guarded_deny?(target, attacker, event) do
    Map.get(event.data, :type) == "kill" and
      attacker.id in (target.meta.temp["guarded"] || [])
  end

  # 触发被守护者的守护者加入战斗
  defp trigger_guarded_allies(context, attacker, target, type) do
    if type != "kill" do
      context
    else
      guarded = target.meta.temp["guarded"] || []

      Enum.reduce(guarded, context, fn guardian_id, acc ->
        guardian = Enum.find(acc.characters, &(&1.id == guardian_id))

        if guardian && not dead?(guardian) and guardian.pid != attacker.pid do
          # 守护者加入战斗攻击攻击者
          engage(acc, guardian, attacker, "kill")
        else
          acc
        end
      end)
    end
  end

  defp players_in_room(context) do
    player_ids = MapSet.new(Kantele.Character.Presence.characters(), & &1.id)

    Enum.filter(context.characters, fn character ->
      dead?(character) == false and MapSet.member?(player_ids, character.id)
    end)
  end

  # ---- 玩家守卫联动（F_ATTACK guarded，LPC guard.c）----

  defp guarded_deny?(target, attacker, event) do
    Map.get(event.data, :type) == "kill" and
      attacker.id in (target.meta.temp["guarded"] || [])
  end

  # 触发被守护者的守护者加入战斗
  defp trigger_guarded_allies(context, attacker, target, type) do
    if type != "kill" do
      context
    else
      guarded = target.meta.temp["guarded"] || []

      Enum.reduce(guarded, context, fn guardian_id, acc ->
        guardian = Enum.find(acc.characters, &(&1.id == guardian_id))

        if guardian && not dead?(guardian) and guardian.pid != attacker.pid do
          # 守护者加入战斗攻击攻击者
          engage(acc, guardian, attacker, "kill")
        else
          acc
        end
      end)
    end
  end

  defp players_in_room(context) do
    player_ids = MapSet.new(Kantele.Character.Presence.characters(), & &1.id)

    Enum.filter(context.characters, fn character ->
      dead?(character) == false and MapSet.member?(player_ids, character.id)
    end)
  end
end
