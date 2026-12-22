defmodule Kantele.NPC.Shuanger do
  @moduledoc """
  双儿 `ask_go()`（LPC `d/beijing/npc/shuanger.c:57-95`）。

  逐条对齐 LPC 门序：

  1. NPC 已被别人领走（`host_id != nil` 且 `host_id != asker.id`）→ 房间回话
     「不行的,我得听我主人的。」
  2. NPC 已跟随当前玩家（`host_id == asker.id`）→ 房间回话
     「当然愿意啦,我都听你的。」
  3. `weiwang < 70` → 房间回话「不行的,夫人没有同意。」
  4. 成功：私发两行 HIY 文案、`command("nod")` 房间广播、`set_leader(me)`、
     改名为 `<玩家名>的丫环双儿`、id 追加 `<玩家 id>'s shuang er`、改 long。

  LPC 的 `query("id")` 用 `set_name` 的 id 表；EX 以 `meta.aliases` 承载同一张表，
  并把当前主人 id 单独落到 `meta.env["shuang_er_host_id"]`（LPC 的
  `set("id", ...)` 等价）。改名通过 `npc/rename` 事件在 NPC 进程内落地。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kalevala.Event
  alias Kantele.Character.Stats
  alias Kantele.World.Room

  @hiy "\e[1;33m"
  @nor "\e[0m"
  @base_alias "shuang er"

  @impl true
  def ask_specs do
    %{"你愿不愿意跟我走" => :go}
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case Map.get(ask_specs(), keyword) do
      :go -> run(asker, npc)
      nil -> {:error, "#{npc.name}闭目不语。"}
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  defp run(asker, npc) do
    case host_id(npc) do
      host when is_binary(host) and host != "" ->
        text =
          if host == asker.id do
            "#{npc.name}睁大眼睛看了看#{asker.name}，说:当然愿意啦,我都听你的。\n"
          else
            "#{npc.name}睁大眼睛看了看#{asker.name}，说:不行的,我得听我主人的。\n"
          end

        say(npc, text)
        {:ok, :silent, asker}

      nil ->
        if weiwang(asker) >= 70 do
          succeed(asker, npc)
        else
          say(npc, "#{npc.name}睁大眼睛看着#{asker.name}，说:不行的,夫人没有同意。\n")
          {:ok, :silent, asker}
        end
    end
  end

  defp succeed(asker, npc) do
    new_name = asker.name <> "的丫环双儿"
    new_alias = asker.id <> "'s shuang er"
    long = long_text(new_name)

    private(asker, @hiy <> "双儿道:夫人待我恩重如山,主人对我庄家又有大恩。\n" <> @nor)
    private(asker, @hiy <> "夫人要我服侍主人,我一定尽心。\n" <> @nor)

    say(npc, "#{npc.name}点了点头。\n")

    if is_pid(npc.pid) do
      send(npc.pid, %Event{
        from_pid: self(),
        topic: "follow/set-leader",
        data: %{leader: player_ref(asker)}
      })
    end

    send(self(), %Event{
      from_pid: self(),
      topic: "follow/register",
      data: %{follower: npc_ref(npc, new_name, new_alias, asker.id)}
    })

    if is_pid(npc.pid) do
      send(npc.pid, %Event{
        from_pid: self(),
        topic: "npc/rename",
        data: %{name: new_name, host_id: asker.id, description: long, alias: new_alias}
      })
    end

    {:ok, :silent, asker}
  end

  defp host_id(npc) do
    env = Map.get(npc.meta, :env) || %{}

    Map.get(env, "shuang_er_host_id") || Map.get(env, :shuang_er_host_id) ||
      Enum.find_value(Map.get(npc.meta, :aliases) || [], fn item ->
        case String.split(item, "'s shuang er") do
          [host, ""] -> if host == @base_alias, do: nil, else: host
          _ -> nil
        end
      end)
  end

  defp weiwang(asker) do
    stats = Map.get(asker.meta, :stats) || %Stats{}
    Map.get(stats, :weiwang, 0) || 0
  end

  defp player_ref(asker) do
    %{
      id: asker.id,
      pid: asker.pid,
      name: asker.name,
      room_id: asker.room_id
    }
  end

  defp npc_ref(npc, name, new_alias, host_id) do
    %{
      id: npc.id,
      pid: npc.pid,
      name: name,
      room_id: npc.room_id,
      aliases: [new_alias | Map.get(npc.meta, :aliases) || []],
      env: Map.put(Map.get(npc.meta, :env) || %{}, "shuang_er_host_id", host_id)
    }
  end

  defp long_text(new_name) do
    "这是" <>
      new_name <>
      "。\n" <>
      "她是一个十分清秀的少女,大约十四五岁年纪;\n" <>
      "一张雪白的脸庞,眉弯嘴小,笑靥如花,正笑嘻嘻地看着你。\n"
  end

  defp say(npc, text) do
    case Map.get(npc, :room_id) do
      room_id when is_binary(room_id) -> Room.tell_room(%{id: room_id}, text)
      _ -> :ok
    end

    :ok
  end

  defp private(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
    :ok
  end
end
