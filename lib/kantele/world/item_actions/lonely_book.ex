defmodule Kantele.World.ItemActions.LonelyBook do
  @moduledoc """
  `/clone/lonely/book/*` 相关物品私有动作（Task #1415 第二批）。

  ## 覆盖的 LPC 动作

  - `clone/book/18niou.c::do_nie`（verb `nie`）：捏十八泥偶。单件 `/clone/lonely/book/18muou`
    尚未发放则露出木偶并入包；已发放则泥偶化烂泥。无论哪支都 `destruct(this_object())`。
  - `clone/lonely/huangjinfu.c::do_pick`（verb `pick` / `turn`）：扭开斧柄。单件
    `/clone/lonely/book/zhujian1` 尚未发放则入包；已发放则「中空空如也」。
  - `d/shenfeng/obj/skeleton1.c::do_move` / `skeleton2.c::do_move`（verb `move`）：
    移开骸骨，把 `zhujian2` / `zhujian3` **放到当前房间地面**（LPC `ob->move(environment(me))`）。
  - `d/jinshe/obj/skeleton.c::do_mai`（verb `mai` / `bury`）：按玩家 `marks/jinshe`
    分支挖出大铁盒 / 小铁盒，并递减骸骨自身的 `big_count` / `small_count`。
  - `d/jinshe/obj/smallbox.c::do_open`（verb `open`）：小铁盒开出 `jinshe`、
    `jinshe2`、`jinshe3` 三本书；`jinshe` 走单件登记。
  - `d/jinshe/obj/bigbox.c::do_open`（verb `open`）：大铁盒是毒箭机关，
    置 `die_reason` 后 `me->die()`。

  ## 单件语义

  LPC 用 `find_object(<lonely path>)` + `environment(ob)` 判断全局单件是否已发放。
  ex 用 `Kantele.World.SingletonItems.claim/2` 原子领取，并把 owner 快照写进登记表；
  已领取即走 LPC 的 else 分支。ETS 随进程重启清空，对应 LPC 重启回池。

  ## 物品自身状态

  LPC 的 `open_count` / `big_count` / `small_count` 是**每件物品**的状态
  （`set()` 写在单个 clone 上）。ex 存在 `Item.Instance.meta`，成功分支经
  `Room.update_item/3`（或测试注入的 `conn.private.room`）递减，不会串到同类其它实例。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.World.Item
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers
  alias Kantele.World.SingletonItems

  @nie_book "clone_lib:18muou"
  @pick_book "clone_lib:zhujian1"
  @move_books %{
    "shenfeng:skeleton1" => "clone_lib:zhujian2",
    "shenfeng:skeleton2" => "clone_lib:zhujian3"
  }
  @jinshe_book "clone_lib:jinshe"

  @nie_free "只见$N轻轻一捏手中的泥偶，听得刷刷刷几声，裹在泥人外面的粉饰、油彩和泥底纷纷掉落。$N心感可惜，却见泥粉褪落处里面又有一层油漆的木面。索性再将泥粉剥落一些，里面依稀现出人形，当下再将泥人身上的泥粉尽数剥去，竟露出一个裸体的木偶来。木偶身上油着层桐油，绘满黑线，却无穴道位置。木偶刻工精巧，面目栩栩如生，双手捧腹张嘴作笑状，神态滑稽之极，相貌和本来的泥人截然不同。"
  @nie_taken "$N轻轻一捏手中的泥偶，听得刷刷几声，裹在泥人外面的粉饰油彩和泥底纷纷掉落，整个泥偶化作了一块块烂泥。$N不禁连连叹息。原想其中可能另藏乾坤，没想到竟然白白糟蹋了宝物。"
  @pick_free "$N扭开斧柄，发现斧柄中空，其中藏有一卷竹简。\n$N顿时大喜过望，连忙将之取出，收入怀中。"
  @pick_taken "你扭开斧柄，发现柄中空空如也，什么都没有。"
  @move_free "$N小心翼翼地将骸骨移开，发现下面豁然藏有一卷竹简。"
  @move_taken "$N小心翼翼地将骸骨移开，可是什么也没发现。"
  @mai_bad_arg "你要埋什么? "
  @mai_first "$N发现地面很松软的，于是用力挖了起来。$N挖了一会，忽然叮的一声，碰到一件铁器。移近火把一看，见底下有块铁板，再用挖了几下，拨开旁边泥土，原来竟是一只两尺见方的大铁盒。"
  @mai_second "$N又向地下挖掘，这次泥土较坚，时时出现山石，挖掘远为费力。堪堪又将挖了三尺，忽然叮的一声，锄头又碰到一物，拨开泥土，居然又是一只铁盒。"
  @mai_fail "$N挖不到什么，挖了几下就不想干了。"
  @smallbox_open "$N伸手打开铁盒，盒子里有三本书，上写《金蛇秘芨》四字，用钳子揭开数页，见写满密密小字，又有许多图画。有的是地图，有的是武术姿势，更有些兵刃机关的图样。"
  @smallbox_taken "铁盒已经被别人打开过了。"
  @bigbox_open "$N伸手打开铁盒，只见眼前黑影骤起，原来盒里是毒箭！"
  @bigbox_taken "铁盒早被别人打开了。"
  @bigbox_die_reason "遭机关暗算，中毒箭身亡"

  @impl true
  def run(conn, %{
        handler: handler,
        trailing: trailing,
        room_id: room_id,
        item: item,
        instance: instance
      }) do
    arg = trailing |> to_string() |> String.trim()

    case handler do
      "do_nie_18niou" -> do_nie(conn, arg, item, instance, room_id)
      "do_pick_huangjinfu" -> do_pick(conn, arg, item, room_id)
      "do_move_shenfeng_skeleton" -> do_move(conn, arg, item, room_id)
      "do_mai_jinshe_skeleton" -> do_mai(conn, arg, instance, room_id)
      "do_open_jinshe_smallbox" -> do_open_smallbox(conn, instance, room_id)
      "do_open_jinshe_bigbox" -> do_open_bigbox(conn, instance, room_id)
      _ -> :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # ---------- 18niou / nie ----------

  defp do_nie(conn, arg, item, instance, room_id) do
    if not id_arg?(item, arg) do
      :not_handled
    else
      claimed? = claim(@nie_book, conn)
      text = if claimed?, do: @nie_free, else: @nie_taken

      conn
      |> RoomHelpers.broadcast_vision(room_id, with_nl(text))
      |> maybe_grant_nie(claimed?)
      |> destruct(instance)
    end
  end

  # ---------- huangjinfu / pick|turn ----------

  defp do_pick(conn, arg, item, room_id) do
    if not id_arg?(item, arg) do
      :not_handled
    else
      case SingletonItems.claim(@pick_book, owner(conn)) do
        :ok ->
          conn
          |> RoomHelpers.broadcast_vision(room_id, with_nl(@pick_free))
          |> grant_book(@pick_book)

        {:error, :taken} ->
          RoomHelpers.render_to_player(conn, with_nl(@pick_taken))
      end
    end
  end

  # ---------- shenfeng skeleton1|2 / move ----------

  defp do_move(conn, arg, item, room_id) do
    book_id = Map.get(@move_books, item.id)

    if is_nil(book_id) or not id_arg?(item, arg) do
      :not_handled
    else
      case SingletonItems.claim(book_id, owner(conn)) do
        :ok ->
          conn
          |> put_room_item(room_id, room_instance(book_id))
          |> RoomHelpers.broadcast_vision(room_id, with_nl(@move_free))

        {:error, :taken} ->
          RoomHelpers.broadcast_vision(conn, room_id, with_nl(@move_taken))
      end
    end
  end

  # ---------- jinshe skeleton / mai|bury ----------

  defp do_mai(conn, arg, instance, room_id) do
    if arg != "skeleton" do
      RoomHelpers.render_to_player(conn, with_nl(@mai_bad_arg))
    else
      mark = temp_value(conn, "marks/jinshe")
      neili = character_neili(conn)

      cond do
        mark == "1" and neili > 200 and counter(instance, :small_count, 1) == 1 ->
          conn
          |> put_room_item(room_id, room_instance("jinshe:smallbox"))
          |> put_temp("marks/jinshe", "2")
          |> update_room_instance(room_id, instance.id, &dec_counter(&1, :small_count, 1))
          |> RoomHelpers.broadcast_vision(room_id, with_nl(@mai_second))

        mark != "1" and neili > 100 and counter(instance, :big_count, 1) == 1 ->
          conn
          |> put_room_item(room_id, room_instance("jinshe:bigbox"))
          |> put_temp("marks/jinshe", "1")
          |> update_room_instance(room_id, instance.id, &dec_counter(&1, :big_count, 1))
          |> RoomHelpers.broadcast_vision(room_id, with_nl(@mai_first))

        true ->
          conn
          |> zero_neili()
          |> RoomHelpers.broadcast_vision(room_id, with_nl(@mai_fail))
      end
    end
  end

  # ---------- jinshe smallbox / open ----------

  defp do_open_smallbox(conn, instance, room_id) do
    if counter(instance, :open_count, 1) <= 0 do
      RoomHelpers.render_to_player(conn, with_nl(@smallbox_taken))
    else
      conn
      |> update_room_instance(room_id, instance.id, &dec_counter(&1, :open_count, 1))
      |> RoomHelpers.broadcast_vision(room_id, with_nl(@smallbox_open))
      |> maybe_grant_jinshe()
      |> grant_book("clone_lib:jinshe2")
      |> grant_book("clone_lib:jinshe3")
    end
  end

  defp maybe_grant_nie(conn, true), do: grant_book(conn, @nie_book)
  defp maybe_grant_nie(conn, false), do: conn

  defp maybe_grant_jinshe(conn) do
    case SingletonItems.claim(@jinshe_book, owner(conn)) do
      :ok -> grant_book(conn, @jinshe_book)
      {:error, :taken} -> conn
    end
  end

  # ---------- jinshe bigbox / open ----------

  defp do_open_bigbox(conn, instance, room_id) do
    if counter(instance, :open_count, 1) <= 0 do
      RoomHelpers.render_to_player(conn, with_nl(@bigbox_taken))
    else
      conn
      |> update_room_instance(room_id, instance.id, &dec_counter(&1, :open_count, 1))
      |> put_temp("die_reason", @bigbox_die_reason)
      |> RoomHelpers.broadcast_vision(room_id, with_nl(@bigbox_open))
      |> Break.die()
    end
  end

  # ---------- LPC id(arg) ----------

  defp id_arg?(item, arg) when is_binary(arg) and arg != "" do
    aliases =
      item
      |> Map.get(:meta, %{})
      |> Map.get(:aliases, [])
      |> Enum.map(fn value -> value |> to_string() |> String.downcase() end)

    String.downcase(arg) in aliases
  end

  defp id_arg?(_item, _arg), do: false

  # ---------- 单件 / 物品实例 ----------

  defp claim(item_id, conn) do
    case SingletonItems.claim(item_id, owner(conn)) do
      :ok -> true
      {:error, :taken} -> false
    end
  end

  defp room_instance(item_id) do
    with {:ok, item} <- Items.get(item_id) do
      %Item.Instance{
        id: Item.Instance.generate_id(),
        item_id: item_id,
        created_at: DateTime.utc_now()
      }
      |> ItemDef.materialize_book(item)
    else
      _ -> nil
    end
  end

  defp grant_book(conn, item_id) do
    case room_instance(item_id) do
      nil ->
        conn

      instance ->
        character = current(conn)

        save_character(conn, %{character | inventory: [instance | List.wrap(character.inventory)]})
    end
  end

  defp put_room_item(conn, _room_id, nil), do: conn

  defp put_room_item(conn, room_id, instance) do
    room = injected_room(conn)

    case room do
      %{item_instances: list} when is_list(list) ->
        put_injected_room(conn, %{room | item_instances: [instance | list]})

      _ ->
        Room.add_item(room_id, instance)
        conn
    end
  end

  defp update_room_instance(conn, room_id, instance_id, fun) do
    room = injected_room(conn)

    case room do
      %{item_instances: list} when is_list(list) ->
        list =
          Enum.map(list, fn instance ->
            if instance.id == instance_id, do: fun.(instance), else: instance
          end)

        put_injected_room(conn, %{room | item_instances: list})

      _ ->
        Room.update_item(room_id, instance_id, fun)
        conn
    end
  end

  defp injected_room(%{private: %{room: room}}) when is_map(room), do: room
  defp injected_room(_conn), do: nil

  defp put_injected_room(conn, room) do
    private = conn.private
    %{conn | private: %{private | room: room}}
  end

  defp destruct(conn, instance) do
    character = current(conn)

    inventory =
      List.wrap(character.inventory)
      |> Enum.reject(&(&1.id == instance.id))

    save_character(conn, %{character | inventory: inventory})
  end

  defp save_character(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  # ---------- 每件物品计数 / 玩家状态 ----------

  defp counter(instance, key, default) do
    case Map.get(instance.meta || %{}, key) do
      value when is_integer(value) -> value
      _ -> default
    end
  end

  defp dec_counter(instance, key, default) do
    meta = instance.meta || %{}
    %{instance | meta: Map.put(meta, key, max(counter(instance, key, default) - 1, 0))}
  end

  defp character_neili(conn) do
    character = current(conn)

    case Map.get(character.meta || %{}, :vitals) do
      %{neili: neili} when is_integer(neili) -> neili
      _ -> 0
    end
  end

  defp zero_neili(conn) do
    character = current(conn)
    vitals = character.meta.vitals
    save_character(conn, %{character | meta: %{character.meta | vitals: %{vitals | neili: 0}}})
  end

  defp temp_value(conn, key) do
    meta = current(conn).meta

    if match?(%PlayerMeta{}, meta) do
      PlayerMeta.get_temp(meta, key)
    else
      meta |> Map.get(:temp, %{}) |> Map.get(key)
    end
  end

  defp put_temp(conn, key, value) do
    character = current(conn)
    meta = PlayerMeta.put_temp(character.meta, key, value)
    put_character(conn, %{character | meta: meta})
  end

  # ---------- owner 快照 ----------

  defp owner(conn) do
    character = current(conn)

    %{
      kind: :character,
      id: character.id,
      name: character.name,
      family: family_name(character),
      master_id: family_master_id(character)
    }
  end

  defp family_name(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :name) || Map.get(family, "name")

  defp family_name(_character), do: nil

  defp family_master_id(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :master_id) || Map.get(family, "master_id")

  defp family_master_id(_character), do: nil

  defp with_nl(text), do: text <> "\n"
end
