defmodule Kantele.Character.Emote do
  @moduledoc """
  A static emote that players can use via a command.

  LPC `EMOTE_D` 保存七种视图模板；EX 原有端口只用了 `text`。W2 补齐 admin
  表情命令后，七种模板与修改时间都会保留到 `data/emotes.json`，`text` 继续
  作为普通玩家表情的快捷显示文本，保证旧数据零丢失。
  """

  @derive Jason.Encoder

  defstruct [
    :command,
    :text,
    :myself,
    :others,
    :myself_self,
    :others_self,
    :myself_target,
    :target,
    :others_target,
    :updated,
    :time
  ]
end

defmodule Kantele.Character.Emotes do
  @moduledoc false

  use Kalevala.Cache

  alias Kantele.Character.Emote

  @runtime_file "data/emotes.json"
  @template_fields [
    :myself,
    :others,
    :myself_self,
    :others_self,
    :myself_target,
    :target,
    :others_target
  ]

  @impl true
  def initialize(state) do
    ucl = load_ucl()
    runtime = load_runtime()

    Map.merge(ucl, runtime)
    |> Enum.each(fn {key, emote} -> Kalevala.Cache._put(state, key, emote) end)

    :ok
  end

  @doc "LPC `EMOTE_D->query_emote/1`：按动词取完整表情定义。"
  def get_emote(name) when is_binary(name) do
    case get(name) do
      {:ok, emote} -> {:ok, emote}
      {:error, :not_found} -> :error
    end
  end

  @doc "LPC `EMOTE_D->set_emote/2`：写运行时缓存并落盘。"
  def put_emote(name, %Emote{} = emote) when is_binary(name) do
    emote = %{emote | command: name}
    put(name, emote)
    persist!()
    {:ok, emote}
  end

  @doc "LPC `EMOTE_D->delete_emote/1`：删除并落盘。"
  def delete_emote(name) when is_binary(name) do
    result = delete(name)
    persist!()
    result
  end

  @doc "把所有运行时表情写入 JSON（替代 LPC 的 EMOTE_D 存档文件）。"
  def persist! do
    defaults = load_ucl()

    data =
      keys()
      |> Enum.sort()
      |> Enum.map(fn key ->
        case get(key) do
          {:ok, emote} -> {key, emote}
          _ -> nil
        end
      end)
      |> Enum.reject(&is_nil/1)
      # UCL 是内置表情的真源，只把相对 UCL 有变化的定义写进运行时覆盖层。
      |> Enum.reject(fn {key, emote} -> Map.get(defaults, key) == emote end)
      |> Enum.map(fn {_key, emote} -> Map.from_struct(emote) end)

    File.write!(@runtime_file, Jason.encode!(data, pretty: true) <> "\n")
    :ok
  end

  def template_fields, do: @template_fields

  defp load_ucl do
    File.read!("data/emotes.ucl")
    |> Elias.parse()
    |> Map.get(:emotes, %{})
    |> Enum.map(fn {_key, definition} ->
      command = Map.get(definition, :command)
      text = Map.get(definition, :text)
      myself = Map.get(definition, :myself) || text

      emote = %Emote{
        command: command,
        text: text,
        myself: myself,
        others: Map.get(definition, :others) || derive_others(myself),
        myself_self: Map.get(definition, :myself_self),
        others_self: Map.get(definition, :others_self),
        myself_target: Map.get(definition, :myself_target),
        target: Map.get(definition, :target),
        others_target: Map.get(definition, :others_target),
        updated: Map.get(definition, :updated) || "unknown",
        time: Map.get(definition, :time) || 0
      }

      {command, emote}
    end)
    |> Map.new()
  rescue
    _ -> %{}
  end

  # LPC `EMOTE_D->query_emote/1`：others 未显式保存时，
  # 由 myself 把 $P 替换成 $N 推导出来。
  defp derive_others(nil), do: nil
  defp derive_others(text) when is_binary(text), do: String.replace(text, "$P", "$N")

  defp load_runtime do
    if File.exists?(@runtime_file) do
      File.read!(@runtime_file)
      |> Jason.decode!()
      |> Enum.map(fn entry ->
        fields =
          entry
          |> Enum.map(fn {key, value} -> {String.to_existing_atom(key), value} end)
          |> Map.new()

        emote = struct(Emote, fields)
        {emote.command, emote}
      end)
      |> Map.new()
    else
      %{}
    end
  rescue
    _ -> %{}
  catch
    _, _ -> %{}
  end
end
