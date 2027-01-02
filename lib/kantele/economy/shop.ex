defmodule Kantele.Economy.Shop do
  @moduledoc """
  玩家城市店铺状态模型（对应 LPC `adm/daemons/shopd.c` + `inherit/room/shop.c`）

  管理 15 个城市店铺的定义与运行态。店铺不是 NPC 卖货，而是玩家可经营、
  可存档、可分红的经济子系统：

  | 字段 | 含义 |
  |------|------|
  | owner_id | 店主角色 ID，初始 `VOID_SHOP`（无主） |
  | shop_type | 0 = 关闭；非 0 = 营业 |
  | goods | `%{base_name => %{price, num}}` 货物目录与库存 |
  | invite | `%{player_id => discount}` 贵宾折扣表 |
  | ban | `[player_id]` 黑户 ID 列表 |
  | balance | 店铺累计收入，店主离线时累积，`jiezhang` 领取 |
  | vendor_score | 店主商业评价，按非本 IP 交易额 `amount / 10000` 累加 |

  S1 状态模型与默认值；S2 持久化落盘到 Ecto/Repo（`shops` 表），
  ETS 为运行态缓存（与 `Kantele.Economy.Stall` / `Kantele.Economy.Auction`
  同款模式）。接口保持不变，S3+ 直接复用。

  ## 15 个店铺定义（LPC `shopd.c` §1.1）

  id / name / room_id / price（300–800，与 LPC 一致）：

  - yangzhou_shop / 通天阁 / 800（LPC 扬州）
  - changan_shop / 百宝斋 / 500（LPC 长安）
  - luoyang_shop / 天寰阁 / 500（LPC 洛阳）
  - beijing_shop / 聚宝堂 / 500（LPC 北京）
  - dali_shop / 翡翠园 / 500（LPC 大理）
  - kaifeng_shop / 万景庄 / 500（LPC 开封）
  - xiangyang_shop / 聚义堂 / 500（LPC 襄阳）
  - suzhou_shop / 听竹轩 / 500
  - hangzhou_shop / 玉皇阁 / 500（LPC 杭州）
  - foshan_shop / 英雄楼 / 300（LPC 佛山）
  - hengyang_shop / 祝融居 / 300
  - zhongzhou_shop / 百鹤斋 / 300（LPC 中州）
  - fuzhou_shop / 腾龙斋 / 300（LPC 福州）
  - chengdu_shop / 残月楼 / 300（LPC 成都）
  - jingzhou_shop / 五华楼 / 300
  """

  require Logger

  use GenServer

  alias ExVenture.Repo
  alias Kantele.Economy.Shop.Schema

  @table :kantele_shops

  # LPC `VOID_SHOP` —— 无主店铺的占位 owner_id
  @void_shop "<<VOID_SHOP>>"

  # shop_type：0 = 关闭，非 0 = 营业（S3/S6 会用到非 0 值，此处先定义常量）
  @shop_closed 0

  @doc "店铺是否营业中（shop_type 非 0 = 营业）"
  def open?(shop_type), do: shop_type != @shop_closed

  # 15 个店铺定义（常量表，price 保留供 S6 巫师 open/close/reset/owner 使用）
  @shops %{
    "yangzhou_shop" => %{
      id: "yangzhou_shop",
      lpc_id: "扬州",
      name: "通天阁",
      room_id: "yangzhou_shop",
      price: 800
    },
    "changan_shop" => %{
      id: "changan_shop",
      lpc_id: "长安",
      name: "百宝斋",
      room_id: "changan_shop",
      price: 500
    },
    "luoyang_shop" => %{
      id: "luoyang_shop",
      lpc_id: "洛阳",
      name: "天寰阁",
      room_id: "luoyang_shop",
      price: 500
    },
    "beijing_shop" => %{
      id: "beijing_shop",
      lpc_id: "北京",
      name: "聚宝堂",
      room_id: "beijing_shop",
      price: 500
    },
    "dali_shop" => %{
      id: "dali_shop",
      lpc_id: "大理",
      name: "翡翠园",
      room_id: "dali_shop",
      price: 500
    },
    "kaifeng_shop" => %{
      id: "kaifeng_shop",
      lpc_id: "开封",
      name: "万景庄",
      room_id: "kaifeng_shop",
      price: 500
    },
    "xiangyang_shop" => %{
      id: "xiangyang_shop",
      lpc_id: "襄阳",
      name: "聚义堂",
      room_id: "xiangyang_shop",
      price: 500
    },
    "suzhou_shop" => %{
      id: "suzhou_shop",
      lpc_id: "苏州",
      name: "听竹轩",
      room_id: "suzhou_shop",
      price: 500
    },
    "hangzhou_shop" => %{
      id: "hangzhou_shop",
      lpc_id: "杭州",
      name: "玉皇阁",
      room_id: "hangzhou_shop",
      price: 500
    },
    "foshan_shop" => %{
      id: "foshan_shop",
      lpc_id: "佛山",
      name: "英雄楼",
      room_id: "foshan_shop",
      price: 300
    },
    "hengyang_shop" => %{
      id: "hengyang_shop",
      lpc_id: "衡阳",
      name: "祝融居",
      room_id: "hengyang_shop",
      price: 300
    },
    "zhongzhou_shop" => %{
      id: "zhongzhou_shop",
      lpc_id: "中州",
      name: "百鹤斋",
      room_id: "zhongzhou_shop",
      price: 300
    },
    "fuzhou_shop" => %{
      id: "fuzhou_shop",
      lpc_id: "福州",
      name: "腾龙斋",
      room_id: "fuzhou_shop",
      price: 300
    },
    "chengdu_shop" => %{
      id: "chengdu_shop",
      lpc_id: "成都",
      name: "残月楼",
      room_id: "chengdu_shop",
      price: 300
    },
    "jingzhou_shop" => %{
      id: "jingzhou_shop",
      lpc_id: "荆州",
      name: "五华楼",
      room_id: "jingzhou_shop",
      price: 300
    }
  }

  @type shop_state :: %{
          shop_id: String.t(),
          owner_id: String.t(),
          shop_type: 0 | 1,
          goods: map(),
          invite: map(),
          ban: list(),
          balance: integer(),
          vendor_score: integer(),
          waiter: map()
        }

  @type shop_def :: %{
          id: String.t(),
          name: String.t(),
          room_id: String.t(),
          price: integer()
        }

  # ---- GenServer API ----

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  所有店铺定义列表（供 S6 巫师 `shop` 列表命令使用）。
  """
  def shop_definitions do
    Map.values(@shops)
  end

  @doc "按 shop_id 查店铺定义，无则返回 nil"
  def shop_definition(shop_id) when is_binary(shop_id) do
    case Map.get(@shops, shop_id) do
      nil ->
        Enum.find_value(@shops, fn {_id, def} -> if def.lpc_id == shop_id, do: def, else: nil end)

      def ->
        def
    end
  end

  @doc """
  店铺总数（LPC `shopd.c` 固定 15 家）。
  """
  def shop_count do
    map_size(@shops)
  end

  @doc """
  无主店铺占位符（LPC `VOID_SHOP`）。
  """
  def void_shop, do: @void_shop

  @doc """
  店铺是否无主（owner_id == VOID_SHOP）。
  """
  def unowned?(owner_id), do: owner_id == @void_shop

  @doc """
  构造店铺默认运行态（S1 验收：owner=VOID_SHOP、shop_type=0、goods=空）。
  """
  def default_state(shop_id) when is_binary(shop_id) do
    %{
      shop_id: shop_id,
      owner_id: @void_shop,
      shop_type: @shop_closed,
      goods: %{},
      invite: %{},
      ban: [],
      balance: 0,
      vendor_score: 0,
      waiter: %{}
    }
  end

  def default_state(_), do: nil

  # ---- ETS state management (S1 运行态，S2 切 Ecto/Repo) ----

  @doc "启动店铺状态服务，将全部 15 家店铺注册为默认状态"
  def init_shops do
    GenServer.call(__MODULE__, :init_shops)
  end

  @doc """
  清空 ETS 运行态缓存（不删 DB 记录）。

  用于测试隔离：受监督的 Shop 进程跨测试常驻，ETS 不随 sandbox 事务回滚，
  每个测试 setup 清一次缓存即可让 `get_shop/1` 从当例的 DB 事务重新加载。
  不影响生产语义（生产从不主动调用）。
  """
  def clear_cache! do
    GenServer.call(__MODULE__, :clear_cache)
  end

  @doc "按 shop_id 取运行态，无则按 default_state 新建并返回"
  def get_shop(shop_id) when is_binary(shop_id) do
    GenServer.call(__MODULE__, {:get, shop_id})
  end

  @doc "列出全部 15 家店铺的运行态"
  def list_shops do
    GenServer.call(__MODULE__, :list_shops)
  end

  @doc "更新指定店铺的运行态字段（merge 局部更新）"
  def update_shop(shop_id, updates) when is_binary(shop_id) and is_map(updates) do
    GenServer.call(__MODULE__, {:update, shop_id, updates})
  end

  @doc "将指定店铺的运行态落盘（显式持久化，S2）"
  def save_shop(shop_id) when is_binary(shop_id) do
    GenServer.call(__MODULE__, {:save, shop_id})
  end

  @doc "从数据库加载指定店铺的运行态，无记录则返回 :error"
  def load_shop(shop_id) when is_binary(shop_id) do
    GenServer.call(__MODULE__, {:load, shop_id})
  end

  # ---- GenServer callbacks ----

  @impl true
  def init(_opts) do
    table = :ets.new(@table, [:named_table, :set, :public, read_concurrency: true])
    {:ok, %{table: table}}
  end

  @impl true
  def handle_call(:clear_cache, _from, state) do
    :ets.delete_all_objects(state.table)
    {:reply, :ok, state}
  end

  @impl true
  def handle_call(:init_shops, _from, state) do
    Enum.each(@shops, fn {shop_id, _def} ->
      cond do
        # ETS 已有运行态，跳过
        :ets.member(@table, shop_id) ->
          :ok

        # 数据库有记录，加载到 ETS
        true ->
          case load_shop_from_db(shop_id) do
            {:ok, record} ->
              :ets.insert(@table, {shop_id, record})

            :error ->
              record = default_state(shop_id)
              :ets.insert(@table, {shop_id, record})
              save_shop_to_db(shop_id, record)
          end
      end
    end)

    Logger.info("[Shop] #{map_size(@shops)} 家城市店铺状态已初始化（ETS + DB）")
    {:reply, :ok, state}
  end

  @impl true
  def handle_call({:get, shop_id}, _from, state) do
    case :ets.lookup(state.table, shop_id) do
      [{^shop_id, record}] ->
        {:reply, {:ok, record}, state}

      [] ->
        case load_shop_from_db(shop_id) do
          {:ok, record} ->
            :ets.insert(state.table, {shop_id, record})
            {:reply, {:ok, record}, state}

          :error ->
            record = default_state(shop_id)
            :ets.insert(state.table, {shop_id, record})
            save_shop_to_db(shop_id, record)
            {:reply, {:ok, record}, state}
        end
    end
  end

  @impl true
  def handle_call(:list_shops, _from, state) do
    records =
      :ets.tab2list(state.table)
      |> Enum.map(fn {_shop_id, record} -> record end)
      |> Enum.sort_by(& &1.shop_id)

    {:reply, {:ok, records}, state}
  end

  @impl true
  def handle_call({:update, shop_id, updates}, _from, state) do
    case :ets.lookup(state.table, shop_id) do
      [{^shop_id, record}] ->
        updated = Map.merge(record, updates)
        :ets.insert(state.table, {shop_id, updated})
        save_shop_to_db(shop_id, updated)
        {:reply, {:ok, updated}, state}

      [] ->
        {:reply, {:error, :not_found}, state}
    end
  end

  @impl true
  def handle_call({:save, shop_id}, _from, state) do
    case :ets.lookup(state.table, shop_id) do
      [{^shop_id, record}] ->
        save_shop_to_db(shop_id, record)
        {:reply, :ok, state}

      [] ->
        {:reply, {:error, :not_found}, state}
    end
  end

  @impl true
  def handle_call({:load, shop_id}, _from, state) do
    case load_shop_from_db(shop_id) do
      {:ok, record} ->
        :ets.insert(state.table, {shop_id, record})
        {:reply, {:ok, record}, state}

      :error ->
        {:reply, {:error, :not_found}, state}
    end
  end

  # ---- 私有 DB 持久化（S2）----
  # DB 兜底（同 BoardService/AnalectaService/NewsService 范式）：缺表/连接断时
  # rescue + catch :exit 双写（rescue 抓不到连接池 checkout 的 exit 信号），
  # 记 warn 后降级——加载失败沿用既有 :error 回退默认态，写失败保持 :ok 回执
  # 但不再静默吞错（原实现对所有异常静默返回 :ok，数据丢失无日志）。

  defp load_shop_from_db(shop_id) do
    case Repo.get_by(Schema, shop_id: shop_id) do
      nil -> :error
      record -> {:ok, Schema.to_state(record)}
    end
  rescue
    exception ->
      Logger.warning(
        "Shop DB 加载失败，降级用默认态：#{shop_id} #{safe_message(Exception.message(exception))}"
      )

      :error
  catch
    kind, reason ->
      Logger.warning("Shop DB 加载异常，降级用默认态：#{shop_id} #{kind} #{safe_message(inspect(reason))}")
      :error
  end

  defp save_shop_to_db(shop_id, record) do
    params = Schema.to_params(record)

    case Repo.get_by(Schema, shop_id: shop_id) do
      nil ->
        changeset = Schema.changeset(%Schema{}, params)
        Repo.insert(changeset)

      existing ->
        changeset = Schema.changeset(existing, params)
        Repo.update(changeset)
    end
  rescue
    exception ->
      Logger.warning(
        "Shop DB 保存失败（数据未落盘）：#{shop_id} #{safe_message(Exception.message(exception))}"
      )

      :ok
  catch
    kind, reason ->
      Logger.warning("Shop DB 保存异常（数据未落盘）：#{shop_id} #{kind} #{safe_message(inspect(reason))}")
      :ok
  end

  # 将可能包含非 UTF-8 字节（如底层 Ecto/DBConnection 在 Windows GBK 环境下
  # 返回的原始中文字节）的异常消息清理为可安全输出的 UTF-8 字符串，
  # 避免 Logger 输出 mojibake（如 "鍔犺浇寮傚父..."）。
  # 无效字节会被转义为 \xHH 形式，ASCII 字符保持原样。
  defp safe_message(msg) when is_binary(msg) do
    if String.valid?(msg) do
      msg
    else
      # binary/1 按字节拆分，不依赖 UTF-8 有效性，可安全处理含原始
      # GBK 中文字节的二进制；ASCII 字节保持原样，其余转义为 \xHH。
      msg
      |> :binary.bin_to_list()
      |> Enum.map_join(fn
        c when c in 0..127 -> <<c>>
        c -> <<"\\x#{:integer.to_string(c, 16)}">>
      end)
    end
  end

  defp safe_message(msg), do: inspect(msg)
end
