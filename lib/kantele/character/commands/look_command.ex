defmodule Kantele.Character.LookCommand do
  @moduledoc """
  查看命令：`look [watch] [<物品>|<人物>|<方向>] [of <here|me|人物>]`
  （LPC `cmds/std/look.c`）。

  - **裸 `look`/`watch`/`l`/`看`**：走结构化房间视图（`room/look` 事件，
    `LookView` 渲染），保持 EX 既有形态不变（`！` 可接标记等增强语义保留）。
  - **带参 `look <目标>`**：按 LPC `main/2` 顺序解析——
    `<objid> of here|me|<人物>` → `present(arg, 环境)` → `present(arg, 自己)` →
    `look_room_item`（房间 `item_desc` → 远望方向 → 「你要看什么？」）。
    解析与渲染复用 `Look2Command`（两 LPC 文件除相貌表外同构），仅容貌表
    （40 档带色码）、`□ ` 空格与附加属性分隔行按 `look.c` 原文分流。

  路由层 `look`/`watch` 用 `text(:rest)` 抓整串（look2 同款），以支持
  `of` 语法与两字以上的目标名；`run/2` 兼容旧 `%{"target" => _}` 入参。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.Look2Command

  # 带参 `look <关键词>`：目标查看（物品/人物/方向/item_desc；含 `of` 语法）
  def run(conn, params) do
    arg =
      case Map.get(params, "rest") || Map.get(params, "target") do
        value when is_binary(value) -> String.trim(value)
        _ -> ""
      end

    if arg == "" do
      conn
      |> event("room/look")
      |> assign(:prompt, false)
    else
      conn
      |> Look2Command.run_look_target(%{"rest" => arg})
      |> assign(:prompt, false)
    end
  end

  # 裸 look/l/watch/看：房间全景（结构化视图）
  def run_bare(conn, _params) do
    conn
    |> event("room/look")
    |> assign(:prompt, false)
  end
end
