defmodule Kantele.World.NpcActions.Referee do
  @moduledoc """
  NPC 私有动词 `bihua`/`bi`/`hit`/`fight`/`qiecuo`/`halt`/`h`/`beg`/`steal`/
  `quanjia`/`persuade`/`touxi`/`ansuan`/`kill`（P5-1c，city:leitai 公平子擂台裁判）。

  移植 `adm/npc/referee.c`：公平子擂台比武系统。

  - `bihua` 五连：双方比武挑战，两步流程：
    1. 发起方设置 `pending/fight`，房间广播挑战文案，等待对方应答；
    2. 对方向发起方使用同一动词，检测到 `pending/fight` 互为对象后，
       广播接受文案、发布【以武会友】频道公告、通过 `combat/attack`
       事件建立 duel 关系（等价于 LPC `competition_with`）。
  - `halt`/`h`：公平子不战斗，静默消费（不放行全局命令）。
  - `beg`/`steal`/`quanjia`/`persuade`/`touxi`/`ansuan`/`kill`：NPC 以 `say`
    广播训斥文案，返回 conn（LPC `return 1`，动作被消费）。

  守卫（按 LPC 顺序）：目标存在、非自身、目标是玩家、目标活体、
  双方均非战斗中、双方气 >= 70%、双方 combat_exp >= 10000。
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [event: 3]

  alias Kantele.Character.Combat
  alias Kantele.Feature.Attack
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Room
  alias Kantele.Communication

  @rooms ["city:leitai"]
  @referee_id "npc:adm_referee"
  @bihua_verbs ["bihua", "bi", "hit", "fight", "qiecuo"]
  @halt_verbs ["halt", "h"]
  @no_verbs ["beg", "steal", "quanjia", "persuade", "touxi", "ansuan", "kill"]
  @pending_key "pending/fight"
  @min_exp 10_000
  @min_qi_pct 70

  @impl true
  def run(conn, %{verb: verb, room_id: room_id, trailing: trailing, npc: npc} = params) do
    cond do
      room_id not in @rooms ->
        :not_handled

      Map.get(npc, :id) != @referee_id ->
        :not_handled

      verb in @bihua_verbs ->
        do_bihua(conn, room_id, trailing, npc)

      verb in @halt_verbs ->
        do_halt(conn, room_id, npc)

      verb in @no_verbs ->
        do_no(conn, room_id, trailing, npc)

      true ->
        :not_handled
    end
  end

  # ---- bihua/bi/hit/fight/qiecuo：do_bihua ----

  defp do_bihua(conn, room_id, arg, npc) do
    me = conn.character

    # 1. 无参数：LPC write("你要和谁比划？\n")
    if arg == nil or arg == "" do
      conn |> Helpers.render("你要和谁比划？\n")
    else
      ob = find_target(conn, arg)

      if ob == nil do
        conn |> Helpers.render("你要和谁比划？\n")
      else
        do_bihua_guards(conn, room_id, arg, npc, me, ob)
      end
    end
  end

  defp do_bihua_guards(conn, room_id, _arg, npc, me, ob) do
    # 3. 对自己挑战
    cond do
      me.id == ob.id ->
        conn |> Helpers.render("你是不是以为天下就你自己是老大，再没有第二个英雄了。\n")

      # 4. 目标不是玩家
      not player?(ob) ->
        conn |> Helpers.render("你想向人家挑战，可是人家根本没有理你。\n")

      # 5. 目标未活（昏迷/死亡等）
      not Kantele.Character.Carry.living?(ob) ->
        conn |> Helpers.render("你还是等人家醒了再说吧。\n")

      # 6. 发起者已有比试中的对手（is_fighting && query_competitor）
      fighting?(me) and Attack.competitor(me) != nil ->
        competitor_name =
          case Attack.competitor(me) do
            %{name: name} when is_binary(name) -> name
            _ -> "他"
          end

        conn |> Helpers.render("你现在正在和#{competitor_name}比试呢。\n")

      # 7. 目标正在动手
      fighting?(ob) ->
        conn |> Helpers.render("人家正在动手，你上去插手干什么？\n")

      # 8. 发起者气 < 70%
      qi_pct(me) < @min_qi_pct ->
        conn |> Helpers.render("你现在体力不够充沛，何必忙着动手？\n")

      # 9. 目标气 < 70%
      qi_pct(ob) < @min_qi_pct ->
        conn |> Helpers.render("人家现在似乎体力不支，还是等会儿再说吧。\n")

      # 10. 发起者经验 < 10000（LPC write，私发给玩家）
      combat_exp(me) < @min_exp ->
        conn
        |> Helpers.render("公平子冷笑道：你是哪儿来的？我怎么从来没有听说过？滚开！少在这里添乱。\n")

      # 11. 目标经验 < 10000（LPC write，私发给玩家）
      combat_exp(ob) < @min_exp ->
        conn
        |> Helpers.render("公平子看看你道：算了吧，#{ob.name}武功低微，你出手似乎有失身份。\n")

      true ->
        do_bihua_challenge(conn, room_id, npc, me, ob)
    end
  end

  defp do_bihua_challenge(conn, room_id, npc, me, ob) do
    # 12. 发起者已有 pending/fight
    old = Helpers.temp(conn, @pending_key)

    conn =
      if old != nil do
        if old == ob.id do
          return_val = conn |> Helpers.render("你正在向人家挑战，可是人家还没有答应。\n")
          {conn, :halt, return_val}
        else
          # 改变主意：清除旧 pending
          {Helpers.delete_temp(conn, @pending_key), :continue, nil}
        end
      else
        {conn, :continue, nil}
      end

    case elem(conn, 1) do
      :halt ->
        elem(conn, 2)

      :continue ->
        char_conn = elem(conn, 0)

        # 13. 判断是第 1 步（发出挑战）还是第 2 步（接受挑战）
        ob_pending = PlayerMeta.get_temp(ob.meta, @pending_key)

        if ob_pending != me.id do
          # 第 1 步：me 向 ob 发出挑战，设置 me.pending/fight = ob.id
          char_conn = Helpers.put_temp(char_conn, @pending_key, ob.id)

          char_conn =
            Helpers.broadcast(
              char_conn,
              room_id,
              "{npc}朗声对#{ob.name}道：今日幸会，我们何不一较高低，就由#{npc.name}先生为我们见证可好？\n\n"
            )

          char_conn
        else
          # 第 2 步：ob 此前已向 me 发出挑战（ob.pending/fight == me.id），现在接受
          # 清除 ob 的 pending/fight（跨进程，由目标玩家 conn 自行处理；此处仅
          # 清除 me 侧残留，me 作为接受方不应持有 pending）
          char_conn = Helpers.delete_temp(char_conn, @pending_key)

          char_conn =
            Helpers.broadcast(
              char_conn,
              room_id,
              "{npc}点头道：很好，来吧，不必客气！\n\n"
            )

          # shout_message：【以武会友】频道公告（LPC message("channel:chat", ...))
          respect_me = Helpers.respect(me)
          respect_ob = Helpers.respect(ob)

          shout_msg =
            "#{me.name}(#{me.id})道：#{respect_me}#{me.name}，今日特向#{respect_ob}#{ob.name}请教。"

          Communication.announce("chat", "【以武会友】#{shout_msg}")

          # competition_with：ex 端通过 combat/attack 事件建立 duel 关系
          # （见 accept_command.ex：LPC `cob->competition_with(me)`）
          char_conn |> event("combat/attack", %{name: ob.name, type: "duel"})
        end
    end
  end

  # ---- halt/h：do_halt ----
  # 公平子不战斗，halt/h 静默消费，不放行全局命令。
  defp do_halt(conn, _room_id, _npc) do
    conn
  end

  # ---- beg/steal/...：do_no ----
  defp do_no(conn, room_id, _trailing, npc) do
    me = conn.character

    conn
    |> Helpers.say(room_id, npc.name, "#{me.name}！这里众目睽睽，岂能做此不才之事？")
  end

  # ---- 工具 ----

  defp find_target(conn, name) when is_binary(name) do
    Enum.find(room_characters(conn), fn c ->
      c.name == name or Enum.member?(Map.get(c.meta, :aliases, []), name)
    end)
  end

  defp find_target(_conn, _name), do: nil

  defp room_characters(conn) do
    Room.characters_for_conn(conn)
  end

  defp player?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  defp player?(_), do: false

  defp fighting?(character) do
    case Map.get(character.meta, :combat) do
      nil -> false
      combat -> Combat.fighting?(combat)
    end
  end

  defp qi_pct(%{meta: %{vitals: %Kantele.Character.Vitals{qi: qi, max_qi: max_qi}}})
       when is_integer(qi) and is_integer(max_qi) and max_qi > 0 do
    div(qi * 100, max_qi)
  end

  defp qi_pct(_), do: 0

  defp combat_exp(%{meta: %{stats: %Kantele.Character.Stats{combat_exp: exp}}})
       when is_integer(exp) do
    exp
  end

  defp combat_exp(_), do: 0
end
