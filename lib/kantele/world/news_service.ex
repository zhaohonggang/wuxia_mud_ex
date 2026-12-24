defmodule Kantele.World.NewsService do
  @moduledoc """
  新闻守护进程：管理游戏新闻的存储、检索、发布、删除。

  对应 LPC `adm/daemons/newsd.c`（存储文件 `data/newsd`，EX 改为 DB 表 `news`）。

  LPC 语义对齐要点：
  - 新闻列表按 `time` 升序（`notes[0]` 最早，1-based 序号即该列表序号）；
  - 新新闻追加时若 `time <= 最后一条 time`，强制为 `最后一条 time + 1`；
  - 超过 `MAX_NEWS_CAPACITY = 1000` 时截断为 `notes[250..1000]`（保留 751 条）；
  - 删除按 1-based 序号（对应 `do_discard` 的 `num--`）；
  - `last_read_news` / 冷却由命令层写入玩家 `meta.env` / `meta.temp`。
  """

  use GenServer

  require Logger

  import Ecto.Query

  alias ExVenture.Repo
  alias Kantele.World.News

  @max_capacity 1000

  @doc "启动服务"
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "全部新闻（按 time, id 升序，即 LPC `notes` 数组顺序）"
  def all_notes do
    GenServer.call(__MODULE__, :all_notes)
  end

  @doc "新闻数量"
  def count do
    GenServer.call(__MODULE__, :count)
  end

  @doc "按 1-based 序号取新闻"
  def get_note(ordinal) do
    GenServer.call(__MODULE__, {:get, ordinal})
  end

  @doc """
  追加一条新闻（对应 LPC `done_post` 写回 `notes`）。

  `attrs` 支持 `:title` / `:author_name` / `:author_id` / `:content`（或 `:msg`）
  与可选 `:time`（缺省为当前 Unix 秒）。
  """
  def add_news(attrs) when is_map(attrs) do
    GenServer.call(__MODULE__, {:add, attrs})
  end

  @doc "按 1-based 序号删除新闻"
  def delete_note(ordinal) do
    GenServer.call(__MODULE__, {:delete, ordinal})
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  # DB 兜底：缺表/连接断等异常不得崩服务进程（同 BoardService/AnalectaService 范式）。
  # 降级语义：读不到时视为空列表；写操作失败回执 {:error, :db_unavailable}。
  @impl true
  def handle_call(:all_notes, _from, state) do
    {:reply, safe_fetch(fn -> fetch_notes() end, []), state}
  end

  @impl true
  def handle_call(:count, _from, state) do
    count = safe_fetch(fn -> Repo.aggregate(News, :count, :id) end, 0)
    {:reply, count, state}
  end

  @impl true
  def handle_call({:get, ordinal}, _from, state) do
    {:reply, safe_fetch(fn -> fetch_note(ordinal) end, {:error, :db_unavailable}), state}
  end

  @impl true
  def handle_call({:add, attrs}, _from, state) do
    notes = safe_fetch(fn -> fetch_notes() end, nil)

    if is_nil(notes) do
      {:reply, {:error, :db_unavailable}, state}
    else
      do_add_news(attrs, notes, state)
    end
  end

  defp do_add_news(attrs, notes, state) do
    title = field(attrs, :title) || ""
    author_name = field(attrs, :author_name) || ""
    author_id = field(attrs, :author_id) || ""
    content = field(attrs, :content) || field(attrs, :msg) || ""
    requested_time = field(attrs, :time) || System.system_time(:second)

    time =
      case List.last(notes) do
        nil -> requested_time
        last -> if requested_time <= last.time, do: last.time + 1, else: requested_time
      end

    changeset =
      News.changeset(%News{}, %{
        title: title,
        author_name: author_name,
        author_id: author_id,
        content: content,
        time: time,
        category: "general"
      })

    case safe_fetch(fn -> Repo.insert(changeset) end, {:error, :db_unavailable}) do
      {:ok, note} ->
        truncate(notes ++ [note])
        {:reply, {:ok, note}, state}

      {:error, :db_unavailable} ->
        {:reply, {:error, :db_unavailable}, state}

      {:error, changeset} ->
        {:reply, {:error, changeset.errors}, state}
    end
  end

  @impl true
  def handle_call({:delete, ordinal}, _from, state) do
    case safe_fetch(fn -> fetch_note(ordinal) end, {:error, :db_unavailable}) do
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

  # DB 异常兜底：捕获缺表/连接断等 raise/exit，记 warn 后返回降级值。
  defp safe_fetch(fun, fallback) do
    fun.()
  rescue
    exception ->
      Logger.warning("NewsService DB 操作失败，降级处理：#{safe_message(Exception.message(exception))}")
      fallback
  catch
    kind, reason ->
      Logger.warning("NewsService DB 操作异常，降级处理：#{kind} #{safe_message(inspect(reason))}")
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

  defp fetch_notes do
    Repo.all(from n in News, order_by: [asc: n.time, asc: n.id])
  end

  defp fetch_note(ordinal) when is_integer(ordinal) and ordinal >= 1 do
    case Enum.at(fetch_notes(), ordinal - 1) do
      nil -> {:error, :not_found}
      note -> {:ok, note}
    end
  end

  defp fetch_note(_ordinal), do: {:error, :not_found}

  # LPC `done_post`：
  # `if (sizeof(notes) > MAX_NEWS_CAPACITY) notes = notes[MAX_NEWS_CAPACITY / 4..MAX_NEWS_CAPACITY];`
  # 1001 条时取索引 250..1000，共 751 条。
  defp truncate(notes) do
    if length(notes) > @max_capacity do
      keep_from = div(@max_capacity, 4)
      keep_count = @max_capacity - keep_from + 1
      keep = notes |> Enum.drop(keep_from) |> Enum.take(keep_count)
      keep_ids = MapSet.new(keep, & &1.id)

      notes
      |> Enum.reject(&MapSet.member?(keep_ids, &1.id))
      |> Enum.each(&safe_fetch(fn -> Repo.delete(&1) end, {:error, :db_unavailable}))
    end

    :ok
  end

  defp field(data, key) when is_map(data) do
    case Map.fetch(data, key) do
      {:ok, value} -> value
      :error -> Map.get(data, Atom.to_string(key))
    end
  end

  defp field(_data, _key), do: nil
end
