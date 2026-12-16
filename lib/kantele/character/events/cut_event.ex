defmodule Kantele.Character.CutEvent do
  @moduledoc """
  解剖结果（玩家侧）：尸体进程 do_cut 完成后回执处置：
  auto_get 为真 → 产物实例入包落盘 + 私发「你拣起…」；
  为假 → 产物实例落施术者所在房间地面（cutable.c:171）。
  场景文案已由尸体侧 message_vision 房间广播（含施术者本人），
  此处私发仅补入包提示；错误 / 部位清单直接展示。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.World.Item
  alias Kantele.Character.CommandView
  alias Kantele.Character.Records

  def result(conn, %{data: %{kind: :grant} = data}) do
    instance = %Item.Instance{
      id: Item.Instance.generate_id(),
      item_id: data.item_id,
      created_at: DateTime.utc_now(),
      meta: Map.get(data, :product_meta) || %{}
    }

    if Map.get(data, :auto_get) == true do
      character = %{conn.character | inventory: [instance | conn.character.inventory]}
      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{
        text: "#{data.scene}\n你拣起一#{data.unit}#{data.part_name}。\n"
      })
      |> prompt(CommandView, "prompt", %{})
    else
      # LPC 非 auto_get：产物落在尸体所在环境（房间地上，cutable.c:171）。
      # parts/been_cut 须写入嵌入定义（instance.item.meta）——房间 Context
      # trim 只裁 Instance.meta，不裁 item（Corpse.contents 同先例）。
      Kantele.World.Room.add_item(conn.character.room_id, grounded_instance(instance, data))

      conn
      |> render(CommandView, "text", %{text: data.scene})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  # 落地实例：定义基底取世界缓存（缺失用占位），parts 子树写入嵌入 meta
  defp grounded_instance(instance, data) do
    base =
      case Kantele.World.Items.get(instance.item_id) do
        {:ok, item} -> item
        _ -> Kantele.World.Item.fetch(instance.item_id)
      end

    product = Map.get(data, :product_meta) || %{}
    meta = stringify_keys(base.meta || %{})

    meta =
      meta
      |> put_if_present("parts", product_parts(product))
      |> put_if_present("been_cut", Map.get(product, "been_cut"))
      |> put_if_present("is_cutable", Map.get(product, "is_cutable"))
      |> put_if_present("no_cut", Map.get(product, "no_cut"))
      |> put_if_present("default_clone", Map.get(product, "default_clone"))
      |> put_if_present("main_part_level", Map.get(product, "main_part_level"))
      |> put_if_present("set_from_id", Map.get(product, "set_from_id"))

    %{instance | item: %{base | meta: meta}}
  end

  defp stringify_keys(map) when is_map(map) do
    map = if Map.has_key?(map, :__struct__), do: Map.from_struct(map), else: map
    Map.new(map, fn {k, v} -> {to_string(k), v} end)
  end

  defp put_if_present(map, _key, nil), do: map
  defp put_if_present(map, key, value), do: Map.put(map, key, value)

  # product_meta 的 parts 键可能是 atom（产物表直接构造）→ 归一为字符串键
  defp product_parts(product) when is_map(product) do
    case Map.get(product, "parts") do
      nil -> nil
      parts when is_map(parts) -> Map.new(parts, fn {k, v} -> {to_string(k), v} end)
      _ -> nil
    end
  end

  defp product_parts(_), do: nil

  def result(conn, %{data: %{kind: :text, text: text}}) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  def result(conn, _event), do: conn
end

defmodule Kantele.Character.NpcCutEvent do
  @moduledoc """
  尸体侧解剖执行（`feature/cutable.c` do_cut）：

  - defeated_by 非请求者：回「这具尸体已被别人盯上了，还是别动为妙。」（cut.c:31 终判）
  - 无 `parts` 配置：统一回「看来你是割不下来什么东西了。」
  - `?` 部位：列出可割部位（排除已割 / no_cut）
  - 具体部位：依施术者武器/修为 `Cutable.validate_cut` 校验（已割 / no_cut /
    五武器分支修为门槛 / 空手内力门槛），成功则
    - 房间广播场景（LPC message_vision）+ auto_get 时广播拣起
    - 追加 `been_cut`（含 include_part 源端后代全集）；
      割头清除 `defeated_by`（cut.c head 分支）
    - 产物回执携带 item_id（部位 clone 或 default_clone）、product_meta
      （name_left/unit/long/main_part_level/set_from/子树 parts）与
      auto_get 处置位，由玩家侧入包或落地面

  空手内力不足：先房间广播失败场面（LPC:133），再私发 HIY 提示。

  文案 $N/$n 已由尸体侧按施术者/尸体名预替换（广播通道不走 {npc} 回显，
  说话者非当前尸体 conn 角色）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Item.Cutable
  alias Kantele.World.RoomActions.Helpers

  # LPC cut.c:31 defeated_by 归属终判（尸体进程读自身 meta，权威判定）：
  # 非空且非请求者拒绝。请求者 id 由房间转发携带（requester_id）；
  # 角色型尸体由 Down.mark_dead / CombatEvent.die 写入 meta.defeated_by。
  def call(conn, %{data: data}) do
    meta = conn.character.meta

    cond do
      defeated_by_other?(meta, data) ->
        reply_text(data, "这具尸体已被别人盯上了，还是别动为妙。\n")
        conn

      is_map(meta.parts) and Map.get(data, :part) == "?" ->
        reply_text(data, list_message(conn.character, meta.parts, meta))
        conn

      is_map(meta.parts) ->
        do_cut(conn, meta.parts, data)

      true ->
        reply_text(data, "看来你是割不下来什么东西了。\n")
        conn
    end
  end

  defp defeated_by_other?(meta, data) do
    case Map.get(meta, :defeated_by) do
      by when is_binary(by) and by != "" -> by != Map.get(data, :requester_id)
      _ -> false
    end
  end

  # ---- do_cut ----

  defp do_cut(conn, parts, data) do
    meta = conn.character.meta
    part_id = Map.get(data, :part)

    opts = %{
      requester_name: Map.get(data, :requester_name),
      source_name: conn.character.name,
      source_id: conn.character.id,
      default_clone: Map.get(meta, :default_clone),
      no_cut: meta.no_cut || %{},
      weapon_skill_type: Map.get(data, :weapon_skill_type),
      weapon_name: Map.get(data, :weapon_name),
      skill: Map.get(data, :skills) || %{},
      force: Map.get(data, :force) || 0
    }

    case Cutable.outcome(parts, meta.been_cut || [], part_id, opts) do
      {:grant, grant} ->
        grant_apply(conn, part_id, grant, data)

      {:error, text} ->
        reply_text(data, text)
        conn

      {:error_force, part_name} ->
        # LPC:133-138 先房间广播失败场面，再私发 HIY 提示
        broadcast_force_fail(conn, part_name, data)
        reply_text(data, "\e[1;33m好好练练内功再来吧。\n\e[0m")
        conn
    end
  end

  # 成功落地：房间广播场景（LPC message_vision）+ 拣起广播（auto_get 时）
  # + been_cut 追加（含 include_part 源端后代）+ 割头清 defeated_by + 回执。
  defp grant_apply(conn, part_id, grant, data) do
    meta = conn.character.meta
    auto_get = Map.get(data, :auto_get) == true

    conn = broadcast_line(conn, grant.scene)

    conn =
      if auto_get,
        do: broadcast_line(conn, pick_up_line(data, grant.unit, grant.part_name)),
        else: conn

    character =
      %{
        conn.character
        | meta: %{
            conn.character.meta
            | been_cut: (meta.been_cut || []) ++ grant.source_cut
          }
      }
      |> clear_defeated_by_if_head(part_id)

    send(Map.get(data, :reply_to), %Event{
      from_pid: self(),
      topic: "cut/result",
      data: %{
        kind: :grant,
        scene: grant.scene,
        item_id: grant.item_id,
        unit: grant.unit,
        part_name: grant.part_name,
        auto_get: auto_get,
        product_meta: grant.product_meta
      }
    })

    put_character(conn, character)
  end

  defp pick_up_line(data, unit, name) do
    "#{Map.get(data, :requester_name, "某人")}拣起一#{unit}#{name}。\n"
  end

  defp broadcast_force_fail(conn, part_name, data) do
    text =
      "\e[37m#{Map.get(data, :requester_name, "某人")}\e[37m举起手来，对着#{Map.get(data, :name, "尸体")}\e[37m的#{part_name}\e[37m一掌砍了下去，结果被震的「哇哇」怪叫了两声。\n\e[0m"

    broadcast_line(conn, text)
  end

  # conn 为尸体侧 conn：publish_message 只写 channel_changes（无玩家连接亦可），
  # 文案已含具体姓名（$N/$n 预替换），不走 {npc} 回显。
  defp broadcast_line(conn, text) do
    Helpers.broadcast_vision(conn, conn.character.room_id, text)
  end

  # ---- 部位清单（cutable.c "?" 分支） ----

  defp list_message(character, parts, meta) do
    ids = Cutable.available_parts(parts, meta.been_cut || [], meta.no_cut || %{})

    case ids do
      [] ->
        "#{character.name}已经没什么可以下刀的地方了。\n"

      ids ->
        rows =
          Enum.map_join(ids, "", fn id ->
            name = Cutable.part_name(Map.get(parts, id)) || id
            String.pad_trailing(name, 20) <> "(#{id})\n"
          end)

        "#{character.name}有以下部位可以割下来。\n#{rows}"
    end
  end

  # ---- helpers ----

  defp clear_defeated_by_if_head(character, "head") do
    Map.put(character, :meta, Map.put(character.meta, :defeated_by, nil))
  end

  defp clear_defeated_by_if_head(character, _), do: character

  defp reply_text(data, text) do
    send(Map.get(data, :reply_to), %Event{
      from_pid: self(),
      topic: "cut/result",
      data: %{kind: :text, text: text}
    })
  end
end
