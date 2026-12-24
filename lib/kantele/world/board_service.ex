defmodule Kantele.World.BoardService do
  @moduledoc """
  留言板守护进程（对应 LPC `inherit/misc/bboard.c` + `data/board/<board_id>` 存档）。

  留言持久化在 DB 表 `board_notes`（见 `Kantele.World.BoardNote`），
  目录定义来自 `data/boards.json`（见 `Kantele.World.Boards`）。

  LPC 语义对齐要点：
  - 留言按 `time` 升序（新留言追加在末尾，且 `time` 必须严格大于上一条）；
  - 超过容量时截断：`notes = notes[capacity/2 .. capacity]`（LPC 原样，
    保留 `capacity - div(capacity,2) + 1` 条，如 100 容量的板子留 51 条）；
  - `board_last_read` 由命令侧写入玩家 `meta.env[:board_last_read]`；
  - 留言序号是 1-based 列表序号。
  """

  use GenServer

  require Logger

  import Ecto.Query

  alias ExVenture.Repo
  alias Kantele.World.BoardNote
  alias Kantele.World.Boards

  @doc "启动服务"
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  # ---- 目录（纯函数委托） ----

  @doc "全部留言板定义"
  def boards(opts \\ []), do: Boards.all(opts)

  @doc "按 key 查留言板定义"
  def board_by_key(key, opts \\ []), do: Boards.by_key(key, opts)

  @doc "按 board_id 查留言板定义"
  def board_by_board_id(board_id, opts \\ []), do: Boards.by_board_id(board_id, opts)

  @doc "从物品定义取留言板元数据"
  def board_of_item(item), do: Boards.board_of_item(item)

  # ---- 留言（GenServer 串行化写） ----

  @doc "某留言板的全部留言（按 time, id 升序）"
  def notes(board_id) when is_binary(board_id) do
    GenServer.call(__MODULE__, {:notes, board_id})
  end

  @doc "按 1-based 序号取留言"
  def get_note(board_id, ordinal) when is_binary(board_id) do
    GenServer.call(__MODULE__, {:get, board_id, ordinal})
  end

  @doc "追加一条留言（对应 LPC `done_post`）"
  def add_note(board_id, attrs) when is_binary(board_id) and is_map(attrs) do
    GenServer.call(__MODULE__, {:add, board_id, attrs})
  end

  @doc "按 1-based 序号删除留言"
  def delete_note(board_id, ordinal) when is_binary(board_id) do
    GenServer.call(__MODULE__, {:delete, board_id, ordinal})
  end

  @doc "留言数量"
  def count(board_id) when is_binary(board_id) do
    GenServer.call(__MODULE__, {:count, board_id})
  end

  # ---- GenServer callbacks ----

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  # DB 兜底：缺表/连接断等异常不得崩服务进程（崩则监督树重启、反复刷堆栈，
  # 且 caller 的 safe_notes 只能拿到 exit 降级）。统一捕获后降级回执 + warn 日志。
  # 降级语义与 board_display.safe_notes 一致：读不到时视为空板。
  @impl true
  def handle_call({:notes, board_id}, _from, state) do
    {:reply, safe_fetch(fn -> fetch_notes(board_id) end, []), state}
  end

  @impl true
  def handle_call({:get, board_id, ordinal}, _from, state) do
    {:reply, safe_fetch(fn -> fetch_note(board_id, ordinal) end, {:error, :db_unavailable}),
     state}
  end

  @impl true
  def handle_call({:count, board_id}, _from, state) do
    count =
      safe_fetch(
        fn ->
          Repo.aggregate(
            from(n in BoardNote, where: n.board_id == ^board_id),
            :count,
            :id
          )
        end,
        0
      )

    {:reply, count, state}
  end

  @impl true
  def handle_call({:add, board_id, attrs}, _from, state) do
    notes = safe_fetch(fn -> fetch_notes(board_id) end, nil)

    if is_nil(notes) do
      {:reply, {:error, :db_unavailable}, state}
    else
      do_add_note(board_id, attrs, notes, state)
    end
  end

  @impl true
  def handle_call({:delete, board_id, ordinal}, _from, state) do
    case safe_fetch(fn -> fetch_note(board_id, ordinal) end, {:error, :db_unavailable}) do
      {:ok, note} ->
        case safe_fetch(fn -> Repo.delete(note) end, {:error, :db_unavailable}) do
          {:ok, _} -> {:reply, :ok, state}
          {:error, :db_unavailable} -> {:reply, {:error, :db_unavailable}, state}
          {:error, _} -> {:reply, {:error, :delete_failed}, state}
        end

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  defp do_add_note(board_id, attrs, notes, state) do
    title = normalize_title(Map.get(attrs, :title) || Map.get(attrs, "title") || "")
    author = Map.get(attrs, :author) || Map.get(attrs, "author") || ""
    msg = Map.get(attrs, :msg) || Map.get(attrs, "msg") || ""
    now = System.system_time(:second)

    time =
      case List.last(notes) do
        nil -> now
        last -> if now <= last.time, do: last.time + 1, else: now
      end

    attrs = %{board_id: board_id, title: title, author: author, time: time, msg: msg}

    result =
      safe_fetch(
        fn ->
          case Repo.insert(BoardNote.changeset(%BoardNote{}, attrs)) do
            {:ok, note} -> {:ok, note}
            {:error, changeset} -> {:error, changeset.errors}
          end
        end,
        {:error, :db_unavailable}
      )

    case result do
      {:ok, note} ->
        truncate(board_id, notes ++ [note])
        {:reply, {:ok, note}, state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  defp fetch_notes(board_id) do
    Repo.all(
      from n in BoardNote,
        where: n.board_id == ^board_id,
        order_by: [asc: n.time, asc: n.id]
    )
  end

  defp fetch_note(board_id, ordinal) when is_integer(ordinal) and ordinal >= 1 do
    case Enum.at(fetch_notes(board_id), ordinal - 1) do
      nil -> {:error, :not_found}
      note -> {:ok, note}
    end
  end

  defp fetch_note(_board_id, _ordinal), do: {:error, :not_found}

  # DB 异常兜底：捕获缺表/连接断等 raise/exit，记 warn 后返回降级值。
  # rescue 抓不到 :exit（GenServer.call/连接池 checkout 失败走 exit 信号），两者双写。
  defp safe_fetch(fun, fallback) do
    fun.()
  rescue
    exception ->
      Logger.warning("BoardService DB 操作失败，降级处理：#{safe_message(Exception.message(exception))}")
      fallback
  catch
    kind, reason ->
      Logger.warning("BoardService DB 操作异常，降级处理：#{kind} #{safe_message(inspect(reason))}")
      fallback
  end

  defp safe_message(msg) when is_binary(msg) do
    if String.valid?(msg) do
      msg
    else
      msg
      |> :binary.bin_to_list()
      |> Enum.map_join(fn
        c when c in 0..127 -> <<c>>
        c -> <<"\\x#{:integer.to_string(c, 16)}">>
      end)
    end
  end

  defp safe_message(msg), do: inspect(msg)

  # LPC `done_post`：`if (sizeof(notes) > BOARD_CAPACITY) notes = notes[BOARD_CAPACITY/2..BOARD_CAPACITY];`
  defp truncate(board_id, notes) do
    capacity = capacity_of(board_id)

    if length(notes) > capacity do
      keep_from = div(capacity, 2)
      keep_count = capacity - keep_from + 1
      keep = notes |> Enum.drop(keep_from) |> Enum.take(keep_count)
      keep_ids = MapSet.new(keep, & &1.id)

      notes
      |> Enum.reject(&MapSet.member?(keep_ids, &1.id))
      |> Enum.each(&safe_fetch(fn -> Repo.delete(&1) end, {:error, :db_unavailable}))
    end

    :ok
  end

  defp capacity_of(board_id) do
    case Boards.by_board_id(board_id) do
      nil -> 100
      board -> board.capacity
    end
  end

  # LPC `if (replace_string(arg, " ", "") == "") arg = "无标题";`
  defp normalize_title(title) do
    if String.replace(title, " ", "") == "", do: "无标题", else: title
  end
end
