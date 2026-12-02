defmodule Kantele.World.SingletonItems do
  @moduledoc """
  全服单件物品登记表（对应 LPC `/clone/lonely/*.c` 的「单件、全服唯一」语义）。

  LPC 的做法（如 `kungfu/class/songshan/zuo.c` create()）：

      ob = find_object(CANYANG);
      if (! ob) ob = load_object(CANYANG);
      if (! environment(ob))   # 还在虚空 → 没人拿过
      {
              ob->move(this_object());  # 发给这个 NPC
              ob->wield();
      } else
      {
              ob = new("/clone/weapon/changjian");  # 已有持有者 → fallback 普通长剑
              ob->move(this_object());
              ob->wield();
      }

  关键点：`environment(ob)` 只在**剑从未被 move 过**时为空 —— 单件一旦发出去
  （无论是被 NPC 拿、被玩家拿、掉在地上、还是躺在尸体里），它永远"有环境"，
  不会回到虚空。**不存在"持有者消失 → 回池"的路径**（尸体腐烂是把物品
  `move(env)` 移到房间，不是销毁；且残阳剑 `no_sell`）。
  唯一的"回池"是服务器重启：LPC 重启后 `find_object` 重新 load，environment
  为空 → 又能发；对应这里 ETS 随进程重启清空，语义一致。

  我们没有全局对象表，用一张 **public ETS**（`register/taken?`）表达"已发放"：

  - 创建时机挂在 `Kantele.World.Items` 缓存的 `initialize/1` 回调（该 GenServer
    随 Kickoff 起来、长期存活，且已有 forge 模板恢复的 try/rescue 先例），
    避免 ETS 属主是某个短命 Foreman 进程、它一崩表就没了。
  - `SpawnController.equip_carry` 遇到 `singleton = true` 的 carry 项：
    未登记 → `register/1` 并正常装备；已登记 → 改用该项的 `fallback` 物品
    （LPC else 分支），无 fallback 则跳过（NPC 不带该件）。

  #1415：`register/2` / `claim/2` 额外保存 owner 快照，供 give_item 的
  `find_object` 持有者遍历使用（LPC `environment(ob)` 能跨房间找到持有者）。
  ETS 行从 `{item_id, true}` 改成 `{item_id, owner}`，`taken?/1` 只看键是否存在，
  旧调用与旧测试语义不变。

  #977：`transfer/2` 表达 LPC 的 `ob->move(<新持有者>)` —— NPC 把单件发给玩家
  之后 `environment(ob)` 就变成了玩家，下一次问询必须落到「不就是你拿着么」
  而不是再发一份。没有这一步，`claim/2` 的 `insert_new` 会一直保留 NPC 自己的
  旧快照，同一件单件可以被同一个 NPC 无限重复发放。

  不做容量追踪 —— 那是 give_item 的 unique 检查（`present(name, me)`）
  与房间物品系统的事。
  """

  @table :kantele_singleton_items

  @doc "创建登记表（幂等）。由 Kantele.World.Items.initialize/1 调用。"
  def init do
    if :ets.whereis(@table) == :undefined do
      :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    end

    :ok
  rescue
    # 并发创建时 ArgumentError（表已存在）——幂等即可
    _ -> :ok
  end

  @doc "清空登记表（等价 LPC 驱动重启后 `find_object` 重新 load）。测试用。"
  @spec reset() :: :ok
  def reset do
    init()
    :ets.delete_all_objects(@table)
    :ok
  end

  @doc "该单件是否已被发放。表未创建（测试/极早启动路径）视为未发放。"
  @spec taken?(String.t()) :: boolean()
  def taken?(item_id) when is_binary(item_id) do
    case :ets.whereis(@table) do
      :undefined -> false
      _ -> :ets.member(@table, item_id)
    end
  end

  @doc "登记发放。表未创建时先建（防御路径）。owner 为可选持有者快照。"
  @spec register(String.t(), term()) :: :ok
  def register(item_id, owner \\ nil) when is_binary(item_id) do
    init()
    :ets.insert(@table, {item_id, owner})
    :ok
  end

  @doc "原子领取：未登记则写入 owner 并返回 :ok；已登记返回 {:error, :taken}。"
  @spec claim(String.t(), term()) :: :ok | {:error, :taken}
  def claim(item_id, owner \\ nil) when is_binary(item_id) do
    init()

    case :ets.insert_new(@table, {item_id, owner}) do
      true -> :ok
      false -> {:error, :taken}
    end
  end

  @doc """
  改写持有者快照（LPC `ob->move(new_owner)`）。

  LPC 里单件的位置就是它的 `environment(ob)`：NPC `ob->move(this_object())`
  之后再 `command("give ... to <玩家>")`，环境变成玩家，下一次 `ask` 的
  `environment(ob)` 遍历就会命中「不就是你拿着么」。

  ETS 行本来就存在（`claim/2` 只在未登记时写入），所以这里用覆盖式
  `:ets.insert/2` 而不是 `insert_new/2`。未登记的单件也允许登记（与
  `register/2` 等价），调用方无需先判空。
  """
  @spec transfer(String.t(), term()) :: :ok
  def transfer(item_id, owner) when is_binary(item_id) do
    init()
    :ets.insert(@table, {item_id, owner})
    :ok
  end

  @doc "读取登记时的 owner 快照；未登记返回 nil。"
  @spec owner(String.t()) :: term() | nil
  def owner(item_id) when is_binary(item_id) do
    case :ets.whereis(@table) do
      :undefined ->
        nil

      _ ->
        case :ets.lookup(@table, item_id) do
          [{^item_id, owner}] -> owner
          _ -> nil
        end
    end
  end
end
