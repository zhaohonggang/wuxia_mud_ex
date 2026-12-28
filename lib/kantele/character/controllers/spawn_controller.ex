defmodule Kantele.Character.SpawnController do
  use Kalevala.Character.Controller

  require Logger

  alias Kalevala.Brain
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.MoveEvent
  alias Kantele.Character.NonPlayerEvents
  alias Kantele.Character.SpawnView
  alias Kantele.Character.TellEvent
  alias Kantele.CharacterChannel
  alias Kantele.Item.Equip
  alias Kantele.World.Item, as: WorldItem
  alias Kantele.World.NpcActions.Catcher
  alias Kantele.World.NpcActions.Punisher

  @impl true
  def recv_event(conn, %Kalevala.Event{topic: "punisher/start_punish", data: data}) do
    case Punisher.start_punish(conn, data.target, data.family) do
      {:ok, conn} -> conn
    end
  end

  @impl true
  def recv_event(conn, %Kalevala.Event{topic: "catcher/start_catch", data: data}) do
    case Catcher.start_catch(conn, data.target) do
      {:ok, conn} -> conn
    end
  end

  @impl true
  def recv_event(conn, _event), do: conn

  @impl true
  def init(conn) do
    character = conn.character

    # 启动自然回复循环（foreman 自投递）
    Kantele.Character.CombatEvent.kick_regen()

    conn = equip_carry(conn)
    conn = schedule_reset(conn)

    conn =
      Enum.reduce(character.meta.initial_events, conn, fn initial_event, conn ->
        delay_event(conn, initial_event.delay, initial_event.topic, initial_event.data)
      end)

    conn
    |> move(:to, character.room_id, SpawnView, "spawn", %{})
    |> subscribe("rooms:#{character.room_id}", [], &MoveEvent.subscribe_error/2)
    |> register_and_subscribe_character_channel(character)
    |> event("room/look", %{})
    |> schedule_snake_init()
  end

  # LPC `inherit/char/snake.c init()`：蛇 move 进玩家所在房间时也要自动开战，
  # 不只「玩家进屋、蛇收到 notice」那条路径（MoveEvent.npc_init/2）。
  # 0 拍回调从蛇进程发出，扫描房间里符合条件的玩家；首帧无玩家时为空操作。
  defp schedule_snake_init(conn) do
    case conn.character do
      npc when is_map(npc) and npc != %{} ->
        if Kantele.World.SnakeInit.snake?(npc) do
          _ = Kantele.World.SnakeInit.schedule(npc)
        end

      _ ->
        :ok
    end

    conn
  end

  # #967 LPC `reset()`：仅显式配置的 NPC 在出生时排第一拍，之后由
  # NpcShopEvent.reset/2 自续期。
  defp schedule_reset(conn) do
    case conn.character.meta do
      %{reset_interval: interval, reset_inquiry_state: state}
      when is_integer(interval) and interval > 0 and is_map(state) and map_size(state) > 0 ->
        Process.send_after(
          self(),
          %Kalevala.Event{from_pid: self(), topic: "npc/reset", data: %{}},
          interval * 1000
        )

        conn

      _ ->
        conn
    end
  end

  @impl true
  def event(conn, event) do
    cond do
      dead?(conn.character) and event.topic == "combat/respawn" ->
        # 尸体只放行自己的重生定时器，其余事件静默忽略
        NonPlayerEvents.call(conn, event)

      dead?(conn.character) ->
        # 尸体不跑行为树
        conn

      true ->
        conn.character.brain
        |> Brain.run(conn, event)
        |> NonPlayerEvents.call(event)
    end
  end

  defp dead?(%{meta: %{combat: %Kantele.Character.Combat{dead: true}}}), do: true
  defp dead?(_), do: false

  # ---- LPC `carry_object(...)`：NPC 出生时把随身装备穿上 ----
  #
  # LPC:
  #     carry_object("/clone/weapon/gangdao")->wield();
  #     carry_object("/clone/cloth/cloth")->wear();
  #
  # 转换器只保留了物品列表（`carry = [{ id = items.gangdao.id }]`），
  # `wield()` / `wear()` 的动作丢了，所以按**物品自身类型**推断该穿哪：
  # 有 skill_type -> 兵器槽，有 armor/armor_type -> 对应衣物槽。
  #
  # 算法与玩家的 `wield` / `wear` 命令共用（wield_command 的
  # put_weapon_snapshot/3、apply_armor_prop/2），保证同一把刀 NPC 拿着
  # 和玩家拿着属性一致 —— 不自己重算一遍。
  #
  # 为什么放在出生时而不是加载时：加载期 Items cache 的 ETS 表还不存在
  # （`Kantele.World.Kickoff` 是 load 完之后才 `cache_item`），
  # 在 loader 里查会 `argument error` 直接崩掉整个区的解析。
  defp equip_carry(conn) do
    case Map.get(conn.character.meta, :carry) || [] do
      [] ->
        conn

      item_ids ->
        Enum.reduce(item_ids, conn, &put_one/2)
    end
  end

  # #893 全服单件（LPC /clone/lonely/*）：首个实例登记领取，后续实例改用
  # fallback（LPC else 分支 new changjian）；无 fallback 则跳过（不带该件）。
  # 语义对齐 kungfu/class/songshan/zuo.c create() 的持有者遍历：
  # environment(ob) 只在"从未被 move 过"时为空 → 发放后永不回池，
  # ETS 随重启清空 = LPC 重启后 find_object 重新 load 的回池语义。
  @doc """
  给已在运行的角色补一件物品（#875 黑白子 ask_qipan 发放后 LPC
  `new("/d/meizhuang/obj/qipan"); ob->move(this_object()); ob->wield();`
  的 NPC 自补侧）：与出生 carry 共用 put_one 的装备推断（兵器槽/衣物槽）。
  由 `npc/replenish` 事件在 NPC 进程内调用。
  """
  def equip_item(conn, item_id) when is_binary(item_id), do: put_one(item_id, conn)

  @doc """
  LPC `random(N) == 1` 的 carry 判定。`chance` 为 nil 表示无条件携带；
  `roll` 可注入，便于定向测试钉住成功/失败两支。
  """
  def carry_chance_pass?(nil, _roll), do: true

  def carry_chance_pass?(chance, roll \\ &:rand.uniform/1)
      when is_integer(chance) and chance > 0 do
    roll.(chance) == 1
  end

  def carry_chance_pass?(_chance, _roll), do: true

  @doc """
  按 LPC `if (! environment(ob) && random(N) == 1)` 的顺序判定单件归属。
  `roll` 可注入；只有掷中才登记，掷不中时单件仍留在池中等下次重置。
  """
  def claim_singleton(%{id: item_id, singleton: true} = entry, roll \\ &:rand.uniform/1) do
    owner = %{kind: :npc, id: Map.get(entry, :npc_id), name: Map.get(entry, :npc_name)}

    cond do
      Kantele.World.SingletonItems.taken?(item_id) ->
        :fallback

      carry_chance_pass?(Map.get(entry, :chance), roll) ->
        case Kantele.World.SingletonItems.claim(item_id, owner) do
          :ok -> :claim
          {:error, :taken} -> :fallback
        end

      true ->
        :skip
    end
  end

  # 注意：`fallback` 在 UCL 里是**可选**键（`{ id = ..., singleton = true }` 表示
  # 「已被别人拿走就不带」）。早期写法把 `fallback` 写在模式匹配里，缺该键的
  # carry 项会掉到后面的 `%{id: item_id}` 分支，变成**无条件发放** ——
  # 单件登记形同失效（每具 NPC 各拿一份）。这里改用 `Map.get/2` 取，
  # 缺键按 LPC else 分支「不带该件」处理。
  defp put_one(%{singleton: true, id: item_id} = entry, conn) do
    # UCL 的 `carry` 项只写 `{ id, singleton, fallback }`，没有 `npc_id`/`npc_name`；
    # 而 `claim_singleton/2` 要用它们写 owner 快照（`give_item` 的
    # `claim_singleton/3` 靠 `owner.id == data_npc_id` 判断「单件是否在本 NPC 身上」）。
    # 缺了这两个键，owner 会是 `%{kind: :npc, id: nil}`，NPC 自己拿着单件也匹配不上，
    # 玩家 `ask` 时会误落到「现在不在我手里」。这里从当前角色补齐。
    entry =
      entry
      |> Map.put_new(:npc_id, Map.get(conn.character, :id))
      |> Map.put_new(:npc_name, Map.get(conn.character, :name))

    case claim_singleton(entry) do
      :fallback ->
        # `fallback` 可以是 item_id 字符串（单层），也可以是嵌套的 carry 项
        # （map），用来表达 LPC 的多级链，如 hetieshou.c:135-166 的
        # 软红蛛索 → 金蜈钩 → 长鞭。嵌套项走 `put_one/2` 的其它子句，
        # 因此自带的 `singleton`/`fallback` 继续生效。
        case Map.get(entry, :fallback) do
          fb when is_binary(fb) and fb != "" -> put_one(fb, conn)
          fb when is_map(fb) -> put_one(fb, conn)
          _ -> conn
        end

      :claim ->
        put_one(item_id, conn)

      :skip ->
        conn
    end
  end

  # 非单件概率 carry（当前 UCL 未用到，但保持数据形态通用）。
  defp put_one(%{chance: chance} = entry, conn) do
    if carry_chance_pass?(chance) do
      put_one(Map.delete(entry, :chance), conn)
    else
      conn
    end
  end

  defp put_one(%{id: item_id} = _entry, conn) when is_binary(item_id), do: put_one(item_id, conn)

  defp put_one(item_id, conn) when is_binary(item_id) do
    item = WorldItem.fetch(item_id)

    instance = %Instance{
      id: Instance.generate_id(),
      item_id: item_id,
      created_at: DateTime.utc_now(),
      item: item
    }

    # #65 LPC d/wudu/obj/zhulou2.c::create() 的 clonep() 分支：竹篓克隆时按四档
    # 嵌套随机装填草药，由 NPC 出生 carry_object 触发（与房间进程无关）。
    instance =
      if item_id == "wudu:zhulou2" do
        Kantele.World.RoomActions.Wudu.Zhulou2Seed.seed(instance)
      else
        instance
      end

    character = %{conn.character | inventory: conn.character.inventory ++ [instance]}

    conn = put_character(conn, character)

    case slot_of(item) do
      nil -> conn
      slot -> equip_slot(conn, slot, item)
    end
  end

  defp slot_of(%{meta: meta}) do
    cond do
      armor_slot(meta) != nil -> armor_slot(meta)
      Map.get(meta, :skill_type) not in [nil, ""] -> :weapon
      true -> nil
    end
  end

  defp equip_slot(conn, :weapon, item) do
    snapshot = %{
      name: item.name,
      skill_type: Map.get(item.meta, :skill_type, "sword"),
      damage: Map.get(item.meta, :damage) || 0,
      prop: Map.get(item.meta, :weapon_prop),
      flag: Map.get(item.meta, :flag, 1)
    }

    combat = Combat.equip(conn.character.meta.combat, :weapon, snapshot)

    put_character(conn, %{conn.character | meta: %{conn.character.meta | combat: combat}})
  end

  defp equip_slot(conn, slot, item) do
    snapshot = %{
      name: item.name,
      armor: Map.get(item.meta, :armor) || 0,
      prop: Map.get(item.meta, :armor_prop),
      consistence: Map.get(item.meta, :consistence) || 100
    }

    combat =
      conn.character.meta.combat
      |> Combat.equip(slot, snapshot)
      |> Combat.apply_temp(Equip.wear_state(%{}, snapshot.armor, snapshot.prop))

    put_character(conn, %{conn.character | meta: %{conn.character.meta | combat: combat}})
  end

  # 与 wield_command.armor_slot/1 同源：normalize_armor_type 返回字符串，
  # equip 只认 atom 槽位，必须转 atom（漏转曾导致穿护甲 NPC 启动必崩、监督树整圈重启）
  defp armor_slot(meta) do
    case Map.get(meta, :armor_type) do
      nil -> nil
      "" -> nil
      other -> normalize_slot(Kantele.World.Item.Meta.normalize_armor_type(other))
    end
  end

  defp normalize_slot(nil), do: nil
  defp normalize_slot(slot) when is_binary(slot), do: String.to_atom(slot)
  defp normalize_slot(slot) when is_atom(slot), do: slot

  @impl true
  def recv(conn, _text), do: conn

  @impl true
  def display(conn, _text), do: conn

  defp register_and_subscribe_character_channel(conn, character) do
    options = [character_id: character.id]

    case Kantele.Communication.register_with_timeout(
           "characters:#{character.id}",
           CharacterChannel,
           options,
           30_000
         ) do
      :ok ->
        :ok

      {:error, :already_registered} ->
        # foreman 崩溃重启等场景下频道仍在，直接复用
        Logger.warn("Character channel already registered, reusing - #{character.id}")

        :ok

      {:error, reason} ->
        Logger.error("Failed to register character channel - #{inspect(reason)}")

        :ok
    end

    options = [character: character]
    subscribe(conn, "characters:#{character.id}", options, &TellEvent.subscribe_error/2)
  end
end
