defmodule Kantele.World.RoomActions.LonelyBook do
  @moduledoc """
  `/clone/lonely/*` 单件秘籍的**房间侧**放置动作（Task #1415 第三批）。

  ## 覆盖的 LPC 房间 / 动词

  - `yanziwu:huanshi`（`d/yanziwu/huanshi.c::do_move`）：`move jia` 推开书架。
    房间 create 时在三种少林指法秘籍里随机选一本（`random(3)`），并有 1/5 概率
    `can_creat_book`（`random(5) == 0`）；ex 按房间 state 惰性播种同分布随机数。
  - `emei:ssyb`（`d/emei/ssyb.c::do_bai`）：`bai fenmu` 拜坟。busy/战斗、精力、
    少林/武当九阳功 180、`random(250) == 1`、dodge 与 martial-cognize 220 一路门控，
    最后一关取 `/clone/lonely/book/emeijy-book` 单件。
  - `gumu:houting`（`d/gumu/houting.c::do_tang` / `do_niu`）：`tang coffin` 躺棺材。
    `create` 时 `random(10) > 8` 置 `getbook = 3`；躺棺 + 手持可作画的纸张
    （`can_draw >= 1`）拓出 `zhenjing3`（LPC `new()` 克隆，**非**单件）并消耗纸张；
    `niu lock` 扭动机关落入 `gumu:mishi2`。
  - `xuedao:sroad8`（`d/xuedao/sroad8.c::do_get` / `do_enter`）：`get zhongping from
    mash` 取「中平枪谱」单件；`enter mash` 只有血刀门弟子可入扬州密道。
  - `shenfeng:yongdao3`（`d/shenfeng/yongdao3.c::do_get`）：`get huangjin fu from gate`
    需基本内功 > 200，拔下「黄金斧」单件；`do_break` 已由 `Shenfeng.Yongdao3.Break` 移植。

  ## 单件语义

  LPC 对 `huanshi` / `sroad8` / `yongdao3` 用 `find_object + load_object + environment(ob)`
  判断全局单件是否已被取走；`emeijy-book` 同属 `/clone/lonely/*`。ex 统一走
  `Kantele.World.SingletonItems.claim/2`（已领取即走 LPC 的「已被拿走 / 空盒」分支）。
  `zhenjing3` 是 `new()` 出来的**可克隆**副本（源文件不继承 `F_UNIQUE`），不走单件登记。

  ## 随机注入

  LPC 的 `random(3)` / `random(5)` / `random(10)` / `random(250)` / `start_busy(2 + random(2))`
  在 `run/3` 里可注入 `roll`（LPC `random(n)` 等价 `roll.(n)`，域为 `1..n`，
  `roll.(n) == 1` 即 LPC `random(n) == 0`）；`run/2` 默认 `&:rand.uniform/1`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.SingletonItems

  @huanshi_books ["clone_lib:tianzhuzhi", "clone_lib:duoluoyezhi", "clone_lib:xiuluozhi"]
  @huanshi_taken_key "marks/move"
  @huanshi_book_key "book_id"
  @huanshi_can_key "can_create"

  @emei_book "clone_lib:emeijy_book"

  @gumu_book "clone_lib:zhenjing3"
  @gumu_getbook_key "getbook"
  @gumu_coffin_mark "tmarks/棺"
  @gumu_book_name "「九阴真经」拓本"

  @xuedao_book "clone_lib:zhongping"
  @xuedao_taken_key "marks/枪谱"
  @xuedao_targets [
    "zhongping qiangpu from mash",
    "zhongping from mash",
    "qiangpu from mash",
    "book from mash",
    "all from mash",
    "pu from mash"
  ]
  @xuedao_tunnel "city:xdmidao1"

  @shenfeng_axe "clone_lib:huangjinfu"
  @shenfeng_taken_key "marks/斧"
  @shenfeng_targets ["huangjin fu from gate", "huangjin from gate", "fu from gate"]

  @impl true
  def run(conn, params), do: run(conn, params, &:rand.uniform/1)

  def run(conn, %{verb: verb, trailing: arg, room_id: room_id}, roll) do
    arg = arg |> to_string() |> String.trim()

    case {room_id, verb} do
      {"yanziwu:huanshi" <> _suffix, "move"} -> huanshi_move(conn, room_id, arg, roll)
      {"emei:ssyb" <> _suffix, "bai"} -> ssyb_bai(conn, room_id, arg, roll)
      {"gumu:houting" <> _suffix, "tang"} -> gumu_tang(conn, room_id, arg, roll)
      {"gumu:houting" <> _suffix, "niu"} -> gumu_niu(conn, room_id, arg)
      {"xuedao:sroad8" <> _suffix, "get"} -> xuedao_get(conn, room_id, arg)
      {"xuedao:sroad8" <> _suffix, "enter"} -> xuedao_enter(conn, room_id, arg)
      {"shenfeng:yongdao3" <> _suffix, "get"} -> shenfeng_get(conn, room_id, arg)
      _ -> :not_handled
    end
  end

  def run(_conn, _params, _roll), do: :not_handled

  # ---------- yanziwu:huanshi / move jia ----------

  defp huanshi_move(conn, room_id, arg, roll) do
    if arg != "jia" do
      Helpers.render_to_player(conn, "你要干什么？\n")
    else
      book_id = seed_book(room_id, roll)
      can_create = seed_can_create(room_id, roll)

      if mark_set?(Room.get_state_by_id(room_id, @huanshi_taken_key)) or not can_create do
        Helpers.render_to_player(conn, "你轻轻地将书架推了开，但什么也没发现。\n")
      else
        conn = Helpers.broadcast_vision(conn, room_id, "$N轻轻地将书架推了开…\n")

        case SingletonItems.claim(book_id, owner(conn)) do
          :ok ->
            conn
            |> Helpers.render_to_player("啪~~地一声，一本书掉在了地上，你赶紧将它收了起来。\n")
            |> Helpers.give_item(book_id)
            |> then(fn c ->
              Room.put_state_by_id(room_id, @huanshi_taken_key, 1)
              c
            end)

          {:error, :taken} ->
            Helpers.render_to_player(conn, "结果你什么都没发现！\n")
        end
      end
    end
  end

  defp seed_book(room_id, roll) do
    case Room.get_state_by_id(room_id, @huanshi_book_key) do
      book_id when is_binary(book_id) ->
        book_id

      _ ->
        book_id = Enum.at(@huanshi_books, roll.(length(@huanshi_books)) - 1)
        Room.put_state_by_id(room_id, @huanshi_book_key, book_id)
        book_id
    end
  end

  defp seed_can_create(room_id, roll) do
    case Room.get_state_by_id(room_id, @huanshi_can_key) do
      value when value == true or value == false ->
        value

      _ ->
        can = roll.(5) == 1
        Room.put_state_by_id(room_id, @huanshi_can_key, can)
        can
    end
  end

  defp mark_set?(value), do: not (is_nil(value) or value == false or value == 0 or value == "")

  # ---------- emei:ssyb / bai fenmu ----------

  defp ssyb_bai(conn, _room_id, "fenmu", roll) do
    character = current(conn)

    if busy_or_fighting?(character) do
      Helpers.render_to_player(conn, "你忙完了再说吧！\n")
    else
      case jing_of(character) do
        jing when jing < 130 ->
          Helpers.render_to_player(conn, "你精力不足！\n")

        jing ->
          conn = pay_jing(conn, jing)

          conn
          |> Helpers.render_to_player("你心中沧然之意油然而生 ……\n")
          |> Helpers.render_to_player("你走向坟墓，抹去上面的青苔，跪在地上磕了三个头。\n")
          |> start_busy(2 + roll.(2))
          |> gate_jiuyang()
          |> gate_roll_250(roll)
      end
    end
  end

  defp ssyb_bai(_conn, _room_id, _arg, _roll), do: :not_handled

  defp gate_jiuyang(conn) do
    stats = stats_of(current(conn))
    shaolin = Stats.skill(stats, "shaolin-jiuyang")
    wudang = Stats.skill(stats, "wudang-jiuyang")

    if shaolin < 180 and wudang < 180 do
      {:stop, Helpers.render_to_player(conn, "你忽然觉得深潭底寒冷无比，心想还是赶快离开为好。\n")}
    else
      {:cont, conn}
    end
  end

  defp gate_roll_250({:stop, conn}, _roll), do: conn

  defp gate_roll_250({:cont, conn}, roll) do
    if roll.(250) != 1 do
      Helpers.render_to_player(conn, "磕头完毕，你缓缓站起身来。默默地注视着坟墓，不禁思绪万千。\n")
    else
      conn
      |> Helpers.render_to_player("猛然间你觉得一个硬硬的东西碰在头上，于是你猛地挖开坟墓 ……\n")
      |> Helpers.render_to_player("一个木盒出现在你眼前，你赶忙打开木盒，「嗖」地一声！一枚暗器从中飞出……\n")
      |> gate_dodge()
      |> open_wooden_box()
    end
  end

  defp gate_dodge(conn) do
    stats = stats_of(current(conn))

    if Stats.skill(stats, "dodge") < 220 or Stats.skill(stats, "martial-cognize") < 220 do
      conn
      |> Helpers.render_to_player("你闪躲不及，暗器从你胸口穿过！\n")
      |> Break.unconcious()
    else
      conn
    end
    |> then(fn c -> Helpers.render_to_player(c, "你早在打开盒子之前就已料到其中定藏有暗器，所以你从容不迫地躲了过去！\n") end)
  end

  defp open_wooden_box(conn) do
    case SingletonItems.claim(@emei_book, owner(conn)) do
      :ok ->
        conn
        |> Helpers.render_to_player("你赶忙将盒子里的东西拿了出来。\n")
        |> Helpers.give_item(@emei_book)

      {:error, :taken} ->
        Helpers.render_to_player(conn, "你回头一看，却发现盒子是空的！\n")
    end
  end

  # ---------- gumu:houting / tang coffin ----------

  defp gumu_tang(conn, room_id, "coffin", roll) do
    character = current(conn)

    if get_temp(character, @gumu_coffin_mark) do
      Helpers.render_to_player(conn, "你现在已经躺进棺材了。\n")
    else
      getbook = seed_getbook(room_id, roll)
      paper = find_paper(character)

      cond do
        getbook >= 1 and paper != nil and can_draw?(paper) ->
          conn
          |> Helpers.broadcast_vision(room_id, gumu_book_text())
          |> Helpers.give_item(@gumu_book)
          |> Helpers.render_to_player("你得到了一本#{@gumu_book_name}。\n\n")
          |> destruct_paper(paper)
          |> put_temp(@gumu_coffin_mark, 1)
          |> then(fn c ->
            Room.put_state_by_id(room_id, @gumu_getbook_key, getbook - 1)
            c
          end)

        getbook >= 1 ->
          conn
          |> Helpers.broadcast_vision(room_id, gumu_dark_text())
          |> put_temp(@gumu_coffin_mark, 1)

        true ->
          conn
          |> Helpers.broadcast_vision(room_id, gumu_scratched_text())
          |> put_temp(@gumu_coffin_mark, 1)
      end
    end
  end

  defp gumu_tang(conn, _room_id, _arg, _roll), do: Helpers.render_to_player(conn, "你要躺在哪儿？\n")

  defp seed_getbook(room_id, roll) do
    case Room.get_state_by_id(room_id, @gumu_getbook_key) do
      value when is_integer(value) ->
        value

      _ ->
        getbook = if roll.(10) > 8, do: 3, else: 0
        Room.put_state_by_id(room_id, @gumu_getbook_key, getbook)
        getbook
    end
  end

  defp gumu_book_text do
    "\n$N躺进棺材中，把棺板合上，顿时一片黑暗，似乎与红尘隔绝了，摸索中$N发觉棺板内壁题着有字，" <>
      "细细摸来好象一头写着「玉女心经，技压全真。重阳一生，不输与人」十六个大字，另一头好象是些图形类的符号。" <>
      "$N不知所以，正巧身上带有纸张，心想先拓下来再说，于是细细地将板上文字全部拓了下来。" <>
      "正在拓字之间，摸到棺角上竟似有一块凸起的机关(lock)。\n\n"
  end

  defp gumu_dark_text do
    "\n$N躺进棺材中，把棺板合上，顿时一片黑暗，似乎与红尘隔绝了，摸索中$N发觉棺板内壁题着有字，" <>
      "细细摸来好象一头写着「玉女心经，技压全真。重阳一生，不输与人」十六个大字，另一头好象是些图形类的符号。" <>
      "$N勃然心动，可怎奈周围一团漆黑，根本无法看清，只得作罢。突然间，摸到棺角上竟似有一块凸起的机关(lock)。\n\n"
  end

  defp gumu_scratched_text do
    "\n$N躺进棺材中，把棺板合上，顿时一片黑暗，似乎与红尘隔绝了，摸索中$N发觉棺板内壁题着有字，" <>
      "细细摸来好象一头写着「玉女心经，技压全真。重阳一生，不输与人」十六个大字，另一头好象是些图形类符号。" <>
      "不过字迹已被人故意刮掉。突然间，摸到棺角上竟似有一块凸起的机关(lock)。\n\n"
  end

  defp find_paper(character) do
    character
    |> Map.get(:inventory, [])
    |> List.wrap()
    |> Enum.find(fn inst ->
      item = ItemDef.instance_item(inst)
      ItemDef.matches?(item, "paper")
    end)
  end

  defp can_draw?(instance) do
    instance
    |> ItemDef.instance_item()
    |> Map.get(:meta, %{})
    |> Map.get(:can_draw, false)
  end

  defp destruct_paper(conn, paper) do
    character = current(conn)
    inventory = List.wrap(character.inventory) |> Enum.reject(&(&1.id == paper.id))
    save_character(conn, %{character | inventory: inventory})
  end

  # ---------- gumu:houting / niu lock ----------

  defp gumu_niu(conn, room_id, "lock") do
    if get_temp(current(conn), @gumu_coffin_mark) do
      conn
      |> Helpers.broadcast_vision(room_id, "$N手握机关，轻轻向下扭动，忽然间棺底吱吱作响，裂开了一个大洞，$N向洞中落了下去。\n\n")
      |> Helpers.move_to("gumu:mishi2")
      |> delete_temp(@gumu_coffin_mark)
    else
      Helpers.render_to_player(conn, "你要扭动什么？\n")
    end
  end

  defp gumu_niu(conn, _room_id, _arg), do: Helpers.render_to_player(conn, "你要扭动什么？\n")

  # ---------- xuedao:sroad8 / get <book> from mash ----------

  defp xuedao_get(conn, room_id, arg) do
    if SingletonItems.taken?(@xuedao_book) do
      :not_handled
    else
      if arg in @xuedao_targets do
        case SingletonItems.claim(@xuedao_book, owner(conn)) do
          :ok ->
            conn
            |> Helpers.broadcast_vision(room_id, "\n$N从零碎中翻出一本「中平枪法」。\n\n")
            |> Helpers.give_item(@xuedao_book)
            |> then(fn c ->
              Room.put_state_by_id(room_id, @xuedao_taken_key, 1)
              c
            end)

          {:error, :taken} ->
            :not_handled
        end
      else
        :not_handled
      end
    end
  end

  # ---------- xuedao:sroad8 / enter mash ----------

  defp xuedao_enter(conn, room_id, "mash") do
    character = current(conn)

    if family_name(character) != "血刀门" do
      Helpers.render_to_player(conn, "\n你翻了一下这些零碎，只觉一股血腥气翻涌上来，直欲呕吐。\n")
    else
      conn
      |> Helpers.broadcast_vision(
        room_id,
        "\n$N走到一边不知道在鬼鬼祟祟地干些什么，突然人就不见了。\n\n",
        exclude_actor: true
      )
      |> Helpers.render_to_player("\n你蹑手蹑脚掀开这些零碎，越了下去，直穿过密道奔扬州而去。\n\n")
      |> Helpers.move_to(@xuedao_tunnel)
    end
  end

  defp xuedao_enter(conn, _room_id, _arg), do: Helpers.render_to_player(conn, "你要进入什么？\n")

  # ---------- shenfeng:yongdao3 / get huangjin fu from gate ----------

  defp shenfeng_get(conn, room_id, arg) do
    if SingletonItems.taken?(@shenfeng_axe) do
      :not_handled
    else
      if arg in @shenfeng_targets do
        if Stats.skill(stats_of(current(conn)), "force") > 200 do
          case SingletonItems.claim(@shenfeng_axe, owner(conn)) do
            :ok ->
              conn
              |> Helpers.broadcast_vision(room_id, "\n$N「噗」的一声，从石门上拔出一柄黄金斧，只激得尘土飞扬。\n\n")
              |> Helpers.give_item(@shenfeng_axe)
              |> then(fn c ->
                Room.put_state_by_id(room_id, @shenfeng_taken_key, 1)
                c
              end)

            {:error, :taken} ->
              :not_handled
          end
        else
          Helpers.broadcast_vision(
            conn,
            room_id,
            "\n$N使出了吃奶的力，可是门环上的黄金斧(huangjin fu)依然纹丝不动。\n"
          )
        end
      else
        :not_handled
      end
    end
  end

  # ---------- 共用 helper ----------

  defp busy_or_fighting?(character) do
    combat = character |> Map.get(:meta, %{}) |> Map.get(:combat)

    cond do
      is_nil(combat) -> false
      Combat.busy?(combat) -> true
      Combat.fighting?(combat) -> true
      true -> false
    end
  end

  defp jing_of(character) do
    character
    |> Map.get(:meta, %{})
    |> Map.get(:vitals, %{})
    |> Map.get(:jing, 0)
  end

  defp pay_jing(conn, jing) do
    character = current(conn)
    vitals = character.meta.vitals
    new_jing = if jing > 200, do: jing - 120, else: 1

    save_character(conn, %{
      character
      | meta: %{character.meta | vitals: %{vitals | jing: new_jing}}
    })
  end

  defp start_busy(conn, rounds) when is_integer(rounds) and rounds > 0 do
    character = current(conn)
    combat = character.meta.combat || Combat.new()
    combat = Combat.start_busy(combat, rounds)
    save_character(conn, %{character | meta: %{character.meta | combat: combat}})
  end

  defp stats_of(character), do: Map.get(character.meta || %{}, :stats, Stats.new())

  defp get_temp(character, key) do
    meta = character.meta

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

  defp delete_temp(conn, key) do
    character = current(conn)
    meta = PlayerMeta.delete_temp(character.meta, key)
    put_character(conn, %{character | meta: meta})
  end

  defp save_character(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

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
end
