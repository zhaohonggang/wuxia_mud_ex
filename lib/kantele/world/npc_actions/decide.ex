defmodule Kantele.World.NpcActions.Decide do
  @moduledoc """
  NPC 私有动词 `decide`（P5-1c）。

  对应 LPC 里各 NPC 的 `add_action("decide", "do_decide")`。玩家对 NPC 输入
  `decide`（无参数）时，由 `NpcActionDispatcher` 路由到此模块；本模块按
  `room_id` 分派到具体 NPC 的分支（与 `Yao` 同一命名/分派约定）。

  已移植：

  - `guiyun:taihu` —— 陆小凤（`d/guiyun/npc/xiaolu.c`）：决定是否加入归云庄，
    是则发放引荐书信 `obj/xin`。
  - `xiangyang:qianzhuang` —— 黄真（`d/xiangyang/npc/huangzhen.c`）：处理
    `want_join` / `want_tuoli` 两个临时标记，加入/退出「商业协会」。
    配套动词 `join 商业协会`（落 `want_join`）与 `unjoin 商业协会`（落
    `want_tuoli`）同在本模块同房间注册——三者共用黄真的商协会流程。

  > **`join` verb 的例外说明**：survey 按 verb 粒度把 `join`（10 次）整体判为
  > 死功能（依据是天地会 `tiandihui.h` 的 `do_join` 首句 `return notify_fail`）。
  > 黄真的 `do_join` 是**活的**，且是本流程入口（`want_join` 的唯一来源）。
  > 注册表按 `room_id` 限定，仅 `xiangyang:qianzhuang` 一间房命中，对其它房间
  > 零影响（P7 dormant）。

  - `beijing:dongchang` —— 海公公（`d/beijing/npc/haigonggong.c`）：`pending/zigong`
    标记命中后设 `gender=无性`/`class=eunach`、加 `combat_exp`、全服 chat 广播并
    调用 `unconcious()`（A-5-i 补完，与 `Kantele.NPC.Haigonggong` 的 ask 二连）。

  ## 已移出

  - `register:entry` —— 水笙（`d/register/npc/shuisheng.c`）：邮箱注册 `decide`
    分支已由 `Kantele.World.NpcActions.RegisterEmail` 落地（#17），与 `register`
    共用一份模块，本模块不再分派该房间。

  未命中分支返回 `:not_handled`（放行全局命令），与未注册时的 P7 行为一致。
  """
  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Communication
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.RoomActions.Break

  @letter "guiyun:xin"
  @shang_ling "clone_lib:shang_ling"

  @impl true
  def run(conn, %{verb: verb, room_id: room_id, npc: npc, trailing: trailing}) do
    case {verb, room_id} do
      {"decide", "guiyun:taihu"} -> xiaolu(conn, room_id, npc)
      {"decide", "beijing:dongchang"} -> haigonggong(conn, room_id, npc)
      {"decide", "xiangyang:qianzhuang"} -> huangzhen(conn, room_id, npc)
      {"join", "xiangyang:qianzhuang"} -> huangzhen_join(conn, trailing)
      {"unjoin", "xiangyang:qianzhuang"} -> huangzhen_unjoin(conn, trailing)
      _ -> :not_handled
    end
  end

  # 海公公：LPC do_decide() 的 pending/zigong 二连。
  # 消息里的 `$N` 是玩家、`$n` 是海公公本人（LPC message_vision 的实参次序）。
  defp haigonggong(conn, room_id, npc) do
    if Helpers.temp(conn, "pending/zigong") do
      template =
        "\e[1;36m海大富叹了口气，道：既然这样……小桂子，过来帮我给这位" <>
          "\e[1;36m" <>
          Helpers.respect(conn.character) <>
          "\e[1;36m净身。\n海公公对$N\e[1;36m说道：好吧，你躺到案板上去，我这就要开始了。\n" <>
          "\n$N\e[1;36m一咬牙，躺上案板，褪下了中衣。\n\n" <>
          "\e[1;31m" <>
          npc.name <>
          "\e[1;31m摇了摇头，伸出长剑插到$N\e[1;31m两腿之间，飞速一剜………\n\n$N" <>
          "\e[1;31m顿时惨叫一声昏了过去……\n\n\e[0m"

      conn =
        conn
        |> Helpers.broadcast(room_id, template)
        |> Helpers.delete_temp("pending/zigong")
        |> Helpers.put_env("gender", "无性")
        |> Helpers.put_env("class", "eunach")
        |> add_combat_exp(1000)

      Communication.announce(
        "chat",
        "东厂海大富今日为#{Break.current(conn).name}净身，行下入宫之礼。"
      )

      conn = Break.unconcious(conn)
      Records.save(Break.current(conn))
      conn
    else
      :not_handled
    end
  end

  defp add_combat_exp(conn, amount) do
    character = Break.current(conn)
    stats = character.meta.stats

    put_character(conn, %{
      character
      | meta: %{character.meta | stats: %{stats | combat_exp: stats.combat_exp + amount}}
    })
  end

  # 陆小凤：命中标记 → 注销标记 + 发引荐书信；否则反问「你要决定干嘛？」
  defp xiaolu(conn, room_id, npc) do
    if Helpers.temp(conn, "guiyun/decide") do
      conn
      |> Helpers.delete_temp("guiyun/decide")
      |> Helpers.give_item(@letter)
      |> Helpers.broadcast(room_id, "$N双手抱拳，道：有劳少庄主费心了。\n")
      |> Helpers.broadcast(room_id, "#{npc.name}说道：好！\n")
      |> Helpers.broadcast(room_id, "#{npc.name}给$N一封书信。\n")
      |> Helpers.broadcast(
        room_id,
        "#{npc.name}说道：这位#{Helpers.respect(conn.character)}请先到敝庄盘恒数日，以后再图相叙。\n"
      )
    else
      Helpers.broadcast(conn, room_id, "#{npc.name}对$N奇怪地说道：你要决定干嘛？\n")
    end
  end

  # 黄真：want_join → 加入商业协会；want_tuoli → 退出；否则「没理你」
  defp huangzhen(conn, room_id, npc) do
    cond do
      Helpers.temp(conn, "want_join") ->
        conn
        |> Helpers.broadcast(room_id, "#{npc.name}对着$N微笑道：如今世道钱乃万能之物，以后好好干吧。\n")
        |> Helpers.put_env("is_vendor", 1)
        |> Helpers.delete_temp("want_join")
        |> Helpers.give_item(@shang_ling)

      Helpers.temp(conn, "want_tuoli") ->
        leave_vendor(conn, room_id, npc)

      true ->
        Helpers.render(conn, "#{npc.name}瞄了你一眼，皱了皱眉，没理你。\n")
    end
  end

  defp leave_vendor(conn, room_id, npc) do
    conn =
      conn
      |> Helpers.broadcast(room_id, "#{npc.name}对着$N点点头：人各有志，从此以后你我再无瓜葛。\n")
      |> Helpers.delete_env("is_vendor")
      |> Helpers.put_env("bad_vendor", 1)
      |> Helpers.delete_temp("want_tuoli")

    # LPC 原码此处有个多余分号（`if(objectp(ob = present(...)));`），导致「注销」
    # 文案恒播。此处按**正确语义**实现：仅在确实持有商令时移除并播报（@todo LPC bug 兼容）。
    case Helpers.take_item(conn, "shang ling") do
      {true, conn} ->
        Helpers.broadcast(conn, room_id, "#{npc.name}将$N的#{shang_ling_name()}注销了。\n")

      {false, conn} ->
        conn
    end
  end

  # 黄真：join 商业协会 → 落 want_join 标记（由 decide 消费）
  defp huangzhen_join(conn, trailing) do
    character = conn.character

    cond do
      trailing != "商业协会" ->
        Helpers.render(conn, "黄真一楞，说道：你要加入什么？我这里是商业协会。\n")

      Helpers.flag?(character, "is_vendor") ->
        Helpers.render(conn, "黄真皱了皱眉，说道：你不是已经加入商业协会了么？\n")

      Helpers.flag?(character, "bad_vendor") ->
        Helpers.render(conn, "黄真冷笑一声，说道：既然你已经脱离了商业协会，又回来作甚？\n")

      true ->
        conn
        |> Helpers.render("\n黄真点了点头，说道：你真的打算(decide)加入商业协会么？可考虑清楚了？\n")
        |> Helpers.put_temp("want_join", 1)
    end
  end

  # 黄真：unjoin 商业协会 → 落 want_tuoli 标记（由 decide 消费）
  defp huangzhen_unjoin(conn, trailing) do
    cond do
      trailing != "商业协会" ->
        Helpers.render(conn, "黄真皱了皱眉，说道：你打算脱离什么？说话不清不楚的。\n")

      not Helpers.flag?(conn.character, "is_vendor") ->
        Helpers.render(conn, "黄真冷笑一声，没理你。\n")

      true ->
        conn
        |> Helpers.render("\n黄真叹了口气，说道：如果脱离商业协会，以后可不能反悔。你真打算(decide)这么做么？\n")
        |> Helpers.put_temp("want_tuoli", 1)
    end
  end

  defp shang_ling_name do
    case Items.get(@shang_ling) do
      {:ok, item} -> item.name
      _ -> "商令"
    end
  end
end
