defmodule Kantele.World.AnalectaService do
  @moduledoc """
  文选守护进程：管理文章选集的存储、检索、添加、删除。

  对应 LPC `adm/daemons/analectad.c`。差异说明：

  - LPC 以文件 `data/analecta/<year>/<8位随机>.txt` 保存文选，EX 存 DB 表
    `analectas`；`analecta["file"]` / `["lines"]` 由 `content` 字段直接承载。
  - LPC `analecta["add_time"]` 是加入文选的时刻，EX 用 `inserted_at` 的
    Unix 秒等价（排序与 `new` 未读过滤都以它为准）。
  - LPC 列表按 `add_time` 升序；EX 按 `inserted_at, id` 升序。
  - LPC 命令里的「序号」是年度列表的 1-based 序号（不是 DB 主键），
    本模块的 `get_analecta/2`、`delete_analecta/2` 均按该语义实现。
  """

  use GenServer

  require Logger

  import Ecto.Query

  alias ExVenture.Repo
  alias Kantele.World.Analecta

  @doc "启动服务"
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "获取某年度的文选列表（按 add_time 升序，即最早添加在前）"
  def query_analecta_list(year) do
    GenServer.call(__MODULE__, {:query_list, year})
  end

  @doc "获取所有已有文选的年份（升序）"
  def list_years do
    GenServer.call(__MODULE__, :list_years)
  end

  @doc "添加文选"
  def add_analecta(year, analecta_data) do
    GenServer.call(__MODULE__, {:add, year, analecta_data})
  end

  @doc "按 1-based 序号删除某年度文选（对应 LPC `delete_analecta(year, number)`）"
  def delete_analecta(year, ordinal) do
    GenServer.call(__MODULE__, {:delete, year, ordinal})
  end

  @doc "按 1-based 序号获取某篇文选详情（对应 LPC `analectas[i - 1]`）"
  def get_analecta(year, ordinal) do
    GenServer.call(__MODULE__, {:get, year, ordinal})
  end

  @doc "文选的 `add_time`（Unix 秒，对应 LPC `analecta[\"add_time\"]`）"
  def add_time(%Analecta{inserted_at: %DateTime{} = dt}), do: DateTime.to_unix(dt)

  def add_time(%Analecta{inserted_at: %NaiveDateTime{} = dt}),
    do: dt |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix()

  def add_time(%Analecta{updated_at: %DateTime{} = dt}), do: DateTime.to_unix(dt)

  def add_time(%Analecta{updated_at: %NaiveDateTime{} = dt}),
    do: dt |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix()

  def add_time(_), do: 0

  # --- GenServer Callbacks ---

  @impl true
  def init(_opts) do
    {:ok, %{}}
  end

  # DB 兜底：缺表/连接断等异常不得崩服务进程（同 BoardService 范式）。
  # 降级语义：读不到时视为空列表；写操作失败回执 {:error, :db_unavailable}。
  @impl true
  def handle_call({:query_list, year}, _from, state) do
    {:reply, safe_fetch(fn -> fetch_year(year) end, []), state}
  end

  @impl true
  def handle_call(:list_years, _from, state) do
    years =
      safe_fetch(
        fn ->
          Repo.all(
            from a in Analecta,
              distinct: true,
              select: a.year,
              order_by: [asc: a.year]
          )
        end,
        []
      )

    {:reply, years, state}
  end

  @impl true
  def handle_call({:add, year, analecta_data}, _from, state) do
    analecta = %Analecta{
      year: year,
      subject: field(analecta_data, :subject),
      author_name: field(analecta_data, :author_name),
      author_id: field(analecta_data, :author_id),
      content: field(analecta_data, :content) || "",
      board: field(analecta_data, :board),
      time: field(analecta_data, :time) || 0,
      source_board: field(analecta_data, :source_board),
      source_note_index: field(analecta_data, :source_note_index)
    }

    case safe_fetch(fn -> Repo.insert(analecta) end, {:error, :db_unavailable}) do
      {:ok, _analecta} ->
        {:reply, :ok, state}

      {:error, :db_unavailable} ->
        {:reply, {:error, :db_unavailable}, state}

      {:error, changeset} ->
        {:reply, {:error, changeset.errors}, state}
    end
  end

  @impl true
  def handle_call({:delete, year, ordinal}, _from, state) do
    case safe_fetch(fn -> fetch_by_ordinal(year, ordinal) end, {:error, :db_unavailable}) do
      {:ok, analecta} ->
        case safe_fetch(fn -> Repo.delete(analecta) end, {:error, :db_unavailable}) do
          {:ok, _} -> {:reply, :ok, state}
          {:error, :db_unavailable} -> {:reply, {:error, :db_unavailable}, state}
          {:error, _} -> {:reply, {:error, :delete_failed}, state}
        end

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_call({:get, year, ordinal}, _from, state) do
    {:reply, safe_fetch(fn -> fetch_by_ordinal(year, ordinal) end, {:error, :db_unavailable}),
     state}
  end

  # DB 异常兜底：捕获缺表/连接断等 raise/exit，记 warn 后返回降级值。
  # rescue 抓不到 :exit（GenServer.call/连接池 checkout 失败走 exit 信号），两者双写。
  defp safe_fetch(fun, fallback) do
    fun.()
  rescue
    exception ->
      Logger.warning("AnalectaService DB 操作失败，降级处理：#{safe_message(Exception.message(exception))}")
      fallback
  catch
    kind, reason ->
      Logger.warning("AnalectaService DB 操作异常，降级处理：#{kind} #{safe_message(inspect(reason))}")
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

  defp fetch_year(year) do
    Repo.all(
      from a in Analecta,
        where: a.year == ^year,
        order_by: [asc: a.inserted_at, asc: a.id]
    )
  end

  defp fetch_by_ordinal(year, ordinal) when is_integer(ordinal) and ordinal >= 1 do
    case Enum.at(fetch_year(year), ordinal - 1) do
      nil -> {:error, :not_found}
      analecta -> {:ok, analecta}
    end
  end

  defp fetch_by_ordinal(_year, _ordinal), do: {:error, :not_found}

  # 兼容字符串/原子键的入参 map
  defp field(data, key) when is_map(data) do
    case Map.fetch(data, key) do
      {:ok, value} -> value
      :error -> Map.get(data, Atom.to_string(key))
    end
  end

  defp field(_data, _key), do: nil
end
