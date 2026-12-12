defmodule Kantele.World.AreaStore do
  @moduledoc """
  A6：`sa save` 的执行期 area 数据落盘。

  LPC 把整个 area 对象 `save()` 到对象存档；ex 的静态定义来自
  `data/world/*.ucl`，所以运行期改动写入 `data/area_data/<zone>.ucl` overlay。
  Loader 在主世界文件之后合并 overlay，重启后 `sa`/`area` 读到同一份格数据。

  overlay 只写 LPC `area.c::save()` 会持久化的部分：`data`/`loads`/`detail`/
  `area_exit`/静态元信息；`objects`/`loaded` 是运行时对象，按 LPC 语义不落盘。
  """

  alias Kantele.World.Area

  @path "data/area_data"

  @doc "overlay 目录。"
  def path, do: @path

  @doc "某个 zone 的 overlay 文件路径。"
  def path(zone_id, dir \\ @path) when is_binary(zone_id) and is_binary(dir),
    do: Path.join(dir, "#{zone_id}.ucl")

  @doc "把 zone 内所有 area 写到 overlay 文件；返回路径。"
  def save_zone(zone_id, areas, dir \\ @path)
      when is_binary(zone_id) and is_list(areas) and is_binary(dir) do
    body =
      areas
      |> Enum.sort_by(& &1.id)
      |> Enum.map_join("\n", &Area.to_ucl/1)

    # UCL 约定：`zones` 只放元数据，rooms/areas/characters 都是顶层块。
    content = "zones \"#{zone_id}\" {\n  name = \"#{zone_id}\"\n}\n\n#{body}\n"
    File.mkdir_p!(dir)
    :ok = File.write!(path(zone_id, dir), content)
    {:ok, path(zone_id, dir)}
  end

  @doc "读取并解析 overlay（未落盘过返回 :missing）。"
  def load_zone(zone_id, dir \\ @path) when is_binary(zone_id) and is_binary(dir) do
    file = path(zone_id, dir)

    if File.exists?(file) do
      {:ok, file |> File.read!() |> Elias.parse()}
    else
      :missing
    end
  end
end
