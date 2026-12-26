defmodule Kantele.World.NpcInit.Register do
  @moduledoc """
  #17 `register` 区 NPC 的 `init()`（LPC `d/register/npc/*.c`）。

  由 `Kantele.World.NpcInit.init/3` 在玩家进屋时派发，返回 `{:vision, text}`
  交给 `MoveEvent.npc_init/3` 广播；`tell_object` / `new()` 发物 / `me->move()`
  需玩家进程自己执行，统一发 `npc/init/effects` 事件（见
  `Kantele.Character.NpcInitEvent`）。

  ## 覆盖

  - `lu` / `li` / `wei` / `hua`：入场NPC 表情 + 两句 `say` + 天性说明私有文案
    （`d/register/npc/{lu,li,wei,hua}.c:20-43`）
  - `shuisheng`：未选品质私聊两句；非巫师被踢出（无 `born` 送阎罗殿，
    否则送 `city:guangchang`）；巫师 `look` 打量
    （`d/register/npc/shuisheng.c:22-80`）
  - `dizangwang`：`startroom` 门控 + `born` 双分支（未投胎提示 `washto` 并
    塞 `clone_lib:newbie_book` 天书；已投胎非巫师踢出）；
    （`d/register/npc/dizangwang.c:23-77`）

  ## 已知差异

  - LPC `command("hi/nod/xixi/grin/shake/sneer/look")` 表情以 emote 文本近似，
    不新增表情通道（与 `NpcGreeting` 既有约定一致）。
  - LPC `me->move(VOID_OB)` 在 ex 无对应「虚空」房间，统一送 `city:guangchang`
    （注册区 `out` 出口落点），保证「已投胎者不得滞留阎罗殿」的语义。
  """
  alias Kalevala.Event
  alias Kantele.Admin.Access
  alias Kantele.World

  @personalities %{
    "陆天抒" => %{
      emote: "陆天抒对着{name}拱手一笑。\n",
      lines: [
        "陆天抒说道：这位{respect}，此处前去，你日后便能做一个光明磊落的人。",
        "陆天抒说道：当今武林，看那郭靖、萧峰，皆是我辈中人。"
      ],
      tell: """
      关于光明磊落天性的说明：
          天性光明磊落的玩家具有最大的愤怒值(help baofa)和最大的加怒
      能力，能够有效的施展愤怒一击，另外还将获得更好的抗打击能力，不
      容易受伤。

          请注意自己要拜师的门派武功对天性是否有要求，在选择前请查看
      门派帮助(help)，或在聊天频道求助(chat)。
      """
    },
    "李自成" => %{
      emote: "李自成对着{name}点了点头。\n",
      lines: [
        "李自成说道：这位{respect}来得正好，要得权势，就必须心狠手辣不可。",
        "李自成说道：什么正派人士，全是伪君子，要把他们统统杀光！"
      ],
      tell: """
      关于心狠手辣天性的说明：
          天性心狠手辣的玩家能够有效的运用愤怒技能，施展加怒(help baofa)
      和愤怒一击，另外在命中对手时还具有更为强大的杀伤力。

          请注意自己要拜师的门派武功对天性是否有要求，在选择前请查看
      门派帮助(help)，或在聊天频道求助(chat)。
      """
    },
    "韦小宝" => %{
      emote: "韦小宝嘻嘻笑了笑。\n",
      lines: [
        "韦小宝说道：这位{respect}，嘿，在武林中立足，光讲仁义是万万不行的。",
        "韦小宝说道：只有像我和令狐大侠那样狡黠多变才活得下去！"
      ],
      tell: """
      关于狡黠多变天性的说明：
          天性狡黠多变的玩家在受到对方的牵制性攻击或是自身使用绝招后，
      所受到的忙碌状态将会缩短一些，但并不是每次都能够奏效。

          请注意自己要拜师的门派武功对天性是否有要求，在选择前请查看
      门派帮助(help)，或在聊天频道求助(chat)。
      """
    },
    "花铁干" => %{
      emote: "花铁干朝{name}咧嘴一笑。\n",
      lines: [
        "花铁干说道：这位{respect}，这年头做那种什么正人君子太吃亏啦。",
        "花铁干说道：看看我，看看岳不群老哥，现今世道阴险奸诈才是做人的道理！"
      ],
      tell: """
      关于阴险奸诈天性的说明：
          天性阴险奸诈的玩家在普通战斗状态下或是使用一些特殊的进攻性
      绝招时，自身的攻击命中率将获得有效的提升，可以更容易击中对手。

          请注意自己要拜师的门派武功对天性是否有要求，在选择前请查看
      门派帮助(help)，或在聊天频道求助(chat)。
      """
    }
  }

  @doc "命中 register 区 NPC 时返回 `{:vision, text}` 或 `:skip`。"
  def init(npc, player) do
    cond do
      personality_text(npc) ->
        {cfg, text} = personality_text(npc)
        notify_effects(player, [{:text, "\n" <> cfg.tell <> "\n"}])
        {:vision, text}

      npc.name == "水笙" ->
        shuisheng(player)

      npc.name == "地藏王" ->
        dizangwang(npc, player)

      true ->
        :skip
    end
  end

  defp personality_text(%{name: name}) do
    case Map.get(@personalities, name) do
      nil -> nil
      cfg -> {cfg, cfg.emote <> Enum.map_join(cfg.lines, "\n", & &1) <> "\n"}
    end
  end

  defp personality_text(_), do: nil

  # LPC shuisheng.c:38-80 greeting()（由 init 的 call_out("greeting", 0, me) 触发）
  defp shuisheng(player) do
    env = player.meta.env || %{}
    character = Map.get(env, :character) || Map.get(env, "character")

    cond do
      not is_binary(character) or character == "" ->
        notify_effects(player, [
          {:text,
           "水笙悄悄对你说道：你还没有选择品质，快去附近选选吧。\n" <>
             "水笙悄悄对你说道：关于如何选择理想的天赋，你可以看看(help gift)帮助文件。\n"}
        ])

        :skip

      Access.wizardp(player) ->
        {:vision, "水笙上下打量了{name}一眼。\n"}

      true ->
        notify_effects(player, [
          {:text, "水笙悄悄对你说道：咦，你怎么跑到这里来了？\n"},
          {:vision, "$N被昏昏沉沉的扔了出去。\n"},
          {:delete_env, :born},
          {:force_move, "register:yanluodian"},
          {:vision, "啪的一声，$N被扔到了地上。\n"}
        ])

        :skip
    end
  end

  # LPC dizangwang.c:35-77 greeting()
  defp dizangwang(npc, player) do
    env = player.meta.env || %{}
    startroom = Map.get(env, :startroom) || Map.get(env, "startroom") || World.born_room_id()

    if startroom != npc.room_id do
      :skip
    else
      born = Map.get(env, :born) || Map.get(env, "born")

      if is_nil(born) or born == "" do
        text = "地藏王说道：#{player.name}，你快快在无忧池中洗脱筋骨(指令：washto)，然后投胎去吧！\n"

        unless carries_heros_book?(player) do
          notify_effects(player, [
            {:text, "\n地藏王在你耳边悄声说道：本座瞧你人不错，这里有一本天书，相信你拿去后有用。\n"},
            {:give_item, "clone_lib:newbie_book"},
            {:text, "地藏王悄悄塞了一本天书给你。\n"}
          ])
        end

        {:vision, text}
      else
        if Access.wizardp(player) do
          {:vision, "地藏王对你嘿嘿一笑。\n"}
        else
          notify_effects(player, [
            {:text, "地藏王说道：凡人跑到这里来干什么？\n"},
            {:vision, "地藏王一脚把$N踢得无影无踪。\n\n", exclude_actor: true},
            {:text, "地藏王一脚把你踢得无影无踪。\n\n"},
            {:force_move, "city:guangchang"},
            {:text, "\n你跌落地上，捂着屁股哇哇叫了几声。\n"}
          ])

          :skip
        end
      end
    end
  end

  defp carries_heros_book?(player) do
    Enum.any?(player.inventory || [], fn inst ->
      to_string(Map.get(inst, :item_id) || "") in ["heros_book", "newbie_book"]
    end)
  end

  # NPC 进程不能直接改玩家状态，发事件让玩家进程自处理。
  defp notify_effects(%{pid: pid}, effects) when is_pid(pid) and is_list(effects) do
    send(pid, %Event{
      from_pid: self(),
      topic: "npc/init/effects",
      data: %{effects: effects}
    })

    :ok
  end

  defp notify_effects(_player, _effects), do: :ok
end
