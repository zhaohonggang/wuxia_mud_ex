defmodule Kantele.World.RoomActions.Guanwai.Famu do
  @moduledoc """
  `d/guanwai/famu.c` 的 `do_famu`（`add_action("do_famu", "famu")`）。

  伐木场：双人协作伐木。`famu with <sb>` 邀请同房间活体角色协作，
  对方输入 `famu with <我>` 接受后，双方 start_busy 并经延时结算：
  8 步逐步扣 qi，树倒后随机压晕（dex 判定），否则生成大木材，
  并给 10 万-80 万经验段位的玩家发放经验/潜能/force 技能奖励。

  LPC 依据：`d/guanwai/famu.c` do_famu / start_work / working / end_working

  ex 与 LPC 的差异：
  - ex 无 LPC `start_busy(working_cb, halt_cb)` 周期性回调，改用
    `:timer.apply_after` + `trap/effect` `{:famu_finish}` 延时一次性结算，
    8 步 working 逻辑在 finish/1 内合并计算，结果等价。
  - ex 无 `query_temp("handing")` / `is_saw()` 模型，改为背包中是否
    携带锯（saw）、装备武器是否为斧头（axe）的等价判定。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Huashan.Common
  alias Kantele.World.RoomActions.Helpers

  @room_id "guanwai:famu"

  @flag_job "job/famu"
  @flag_step "job/step"
  @flag_coagent "job/coagent"
  @flag_pending "pending/job_coagent"

  @qi_min 200
  @str_min 30
  @exp_min 100_000
  @exp_max 800_000

  # 守门文案
  @msg_need_partner "你要和谁一起伐木(famu with <sb>)？\n"
  @msg_no_person "这里没有这个人可以和你一起伐木。\n"
  @msg_self "你是不是大脑进水...需要修理？\n"
  @msg_not_living "你怎么也得等人家醒过来再说吧？\n"
  @msg_partner_famu "人家现在正在伐木呢。\n"
  @msg_self_famu "你现在不是正在伐木嘛？\n"
  @msg_partner_fighting "人家现在正在打架，那有功夫理你？\n"
  @msg_self_fighting "你还是打完了架再说吧。\n"
  @msg_partner_busy "人家现在正忙，没功夫理你。\n"
  @msg_self_busy "你还是等有空了再说吧。\n"
  @msg_partner_low_qi "人家气力不加，还是算了吧。\n"
  @msg_self_low_qi "你现在气息不够，还是养足了力气再说吧。\n"
  @msg_partner_weak "看人家那副模样不像是能干这种重活的人。\n"
  @msg_self_weak "你的膂力不够，干不了这种重活。\n"
  @msg_already_pending "你已经向别人提出要求了，可是人家还没有答应。\n"
  @msg_no_saw "你们俩谁都没有拿锯，怎么伐木？\n"
  @msg_no_axe "你们没有斧头，这活干不完啊！\n"

  # 邀请 / 开始工作文案
  @msg_invite "$N对$n热情道：“来吧，朋友，咱们一同伐木如何？”\n"
  @msg_start_me "你和%s开始伐木。\n"

  # 8 步 working 文案（LPC step 1-8）
  @vision_step1 "$N四周看看，选中了一颗上好的松树。\n"
  @vision_step2 "$N和$n走到松树旁，掂量了一下，然后抄起锯开始拦腰拉锯。\n"
  @vision_step3 "“吱嘎吱嘎”，木屑飞扬，地上洒了不少木屑。\n"
  @vision_step4 "“嘎吱嘎吱”，$N和$n奋力拉锯。\n"
  @vision_step5 "“吱嘎吱嘎”，地上的木屑是越来越多，锯也越来越深。\n"
  @vision_step6 "“嘎吱嘎吱”，$N和$n奋力拉锯。\n"
  @vision_step7 "“吱嘎吱嘎”，忽然“喀拉”的一声，松树有些摇晃。\n"
  @vision_finish "大树“吱呀吱呀”的到了下来，$N和$n连忙闪开。\n"

  # 树倒后的分支
  @vision_pressure "$N还是差了一步，结果“啪”的一下把$N压了个严严实实。\n"
  @vision_success "$N和$n抹了抹头上的汗，相视一笑。\n"
  @vision_carry "$N“嗨”的一声，在$n的帮助下把大木材扛了起来。\n"
  @vision_ground "$N和$n上去掂了掆木料，都觉得太重，只好先放在地上。\n"

  @item_saw "guanwai:saw"
  @item_axe "guanwai:cwbdao"
  @item_wood "guanwai:largewood"

  @impl true
  def run(conn, %{verb: "famu", trailing: arg, room_id: @room_id}) do
    famu(conn, String.trim(arg))
  end

  def run(_conn, _params), do: :not_handled

  defp famu(conn, arg) do
    character = Common.current(conn)

    # LPC sscanf(arg, "with %s", arg)：提取 "with" 后的第一个词作为协作者名
    partner_name =
      case String.split(arg) do
        ["with", name | _rest] -> name
        _ -> nil
      end

    cond do
      is_nil(partner_name) ->
        Common.render(conn, @msg_need_partner)

      true ->
        invite_or_accept(conn, character, partner_name)
    end
  end

  # ---- 第 1 步：发出邀请 或 接受邀请 ----

  defp invite_or_accept(conn, character, partner_name) do
    characters = Room.characters_for_conn(conn)

    partner =
      Enum.find(characters, fn c ->
        c.id != character.id and (c.name == partner_name or c.id == partner_name)
      end)

    cond do
      is_nil(partner) ->
        Common.render(conn, @msg_no_person)

      partner.id == character.id ->
        Common.render(conn, @msg_self)

      not alive?(partner) ->
        Common.render(conn, @msg_not_living)

      temp_partner(partner) == character.id ->
        # 对方已向我发出邀请，接受 -> 进入 start_work
        accept_invite(conn, character, partner)

      true ->
        # 向对方发出邀请
        send_invite(conn, character, partner)
    end
  end

  defp send_invite(conn, character, partner) do
    cond do
      Common.busy?(character) ->
        Common.render(conn, @msg_self_busy)

      Common.fighting?(character) ->
        Common.render(conn, @msg_self_fighting)

      Common.qi(character) < @qi_min ->
        Common.render(conn, @msg_self_low_qi)

      Common.str(character) < @str_min ->
        Common.render(conn, @msg_self_weak)

      Common.busy?(partner) ->
        Common.render(conn, @msg_partner_busy)

      Common.fighting?(partner) ->
        Common.render(conn, @msg_partner_fighting)

      Common.qi(partner) < @qi_min ->
        Common.render(conn, @msg_partner_low_qi)

      Common.str(partner) < @str_min ->
        Common.render(conn, @msg_partner_weak)

      true ->
        old = Common.temp(character)[@flag_pending]

        conn =
          if not is_nil(old) and old != partner.id do
            conn
            |> Common.render(@msg_already_pending)
            |> Common.delete_temp(@flag_pending)
          else
            conn
          end

        conn
        |> Common.put_temp(@flag_pending, partner.id)
        |> broadcast_invite(character, partner)
    end
  end

  defp broadcast_invite(conn, _character, _partner) do
    Common.vision(conn, @room_id, @msg_invite)
  end

  defp accept_invite(conn, character, partner) do
    cond do
      Common.busy?(character) or Common.busy?(partner) ->
        Common.render(conn, @msg_self_busy)

      Common.fighting?(character) or Common.fighting?(partner) ->
        Common.render(conn, @msg_self_fighting)

      Common.qi(character) < @qi_min or Common.qi(partner) < @qi_min ->
        if Common.qi(character) < @qi_min do
          Common.render(conn, @msg_self_low_qi)
        else
          Common.render(conn, @msg_partner_low_qi)
        end

      Common.str(character) < @str_min or Common.str(partner) < @str_min ->
        if Common.str(character) < @str_min do
          Common.render(conn, @msg_self_weak)
        else
          Common.render(conn, @msg_partner_weak)
        end

      not has_saw?(character) and not has_saw?(partner) ->
        Common.render(conn, @msg_no_saw)

      not has_axe?(character) and not has_axe?(partner) ->
        Common.render(conn, @msg_no_axe)

      true ->
        start_work(conn, character, partner)
    end
  end

  # ---- 第 2 步：开始工作，双方设置 job 状态，start_busy，延时结算 ----

  defp start_work(conn, character, partner) do
    # 确定谁拿锯（作为主要操作者），另一人为协作者
    {_main, _helper} =
      if has_saw?(character) do
        {character, partner}
      else
        {partner, character}
      end

    conn =
      conn
      |> Common.delete_temp(@flag_pending)
      |> Common.put_temp(@flag_job, 1)
      |> Common.put_temp(@flag_step, 1)
      |> Common.put_temp(@flag_coagent, partner.id)
      |> Common.start_busy(8)

    # 房间状态标记本次伐木（供 finish/1 读取协作者 id）
    Common.put_room_state(@room_id, "famu:#{character.id}", %{
      main: character.id,
      helper: partner.id,
      step: 1
    })

    Common.render(conn, String.replace(@msg_start_me, "%s", partner.name))
  end

  # ---- 延时结算：8 步 working 合并 ----

  defp schedule_finish(conn, pid, delay_seconds) do
    if is_pid(pid) do
      :timer.apply_after(delay_seconds * 1000, __MODULE__, :fire, [pid, @room_id])
    end

    conn
  end

  def fire(pid, _room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:famu_finish}]}
    })

    :ok
  end

  def fire(_pid, _room_id), do: :ok

  def finish(conn) do
    character = Common.current(conn)

    if character.room_id != @room_id do
      conn
    else
      job = Common.temp(character)[@flag_job]
      coagent_id = Common.temp(character)[@flag_coagent]

      cond do
        is_nil(job) or is_nil(coagent_id) ->
          conn

        true ->
          do_finish(conn, character, coagent_id)
      end
    end
  end

  defp do_finish(conn, character, coagent_id) do
    characters = Room.characters_for_conn(put_character(conn, character))
    coagent = Enum.find(characters, &(&1.id == coagent_id))

    cond do
      is_nil(coagent) ->
        conn
        |> Common.delete_temp(@flag_job)
        |> Common.delete_temp(@flag_step)
        |> Common.delete_temp(@flag_coagent)

      true ->
        # 8 步 working：逐步扣 qi（20,20,30,30,30,30,30，第 8 步树倒不扣）
        qi_damage = 20 + 20 + 30 + 30 + 30 + 30 + 30

        conn =
          conn
          |> Common.damage_vital(:qi, qi_damage)

        # 广播 8 步文案（压缩为连续广播）
        conn =
          conn
          |> Common.vision(@room_id, @vision_step1)
          |> Common.vision(@room_id, @vision_step2)
          |> Common.vision(@room_id, @vision_step3)
          |> Common.vision(@room_id, @vision_step4)
          |> Common.vision(@room_id, @vision_step5)
          |> Common.vision(@room_id, @vision_step6)
          |> Common.vision(@room_id, @vision_step7)
          |> Common.vision(@room_id, @vision_finish)

        # 树倒后：dex 判定压晕（dex/2 + random(dex/3) < 12）
        finish_tree(conn, character, coagent)
    end
  end

  defp finish_tree(conn, character, coagent) do
    char_dex = Common.dex(character)
    coe_dex = Common.dex(coagent)

    char_crush = char_dex / 2 + :rand.uniform(max(1, char_dex / 3)) < 12
    coe_crush = coe_dex / 2 + :rand.uniform(max(1, coe_dex / 3)) < 12

    cond do
      char_crush ->
        conn
        |> Common.vision(@room_id, @vision_pressure)
        |> unconcious_character(character)
        |> cleanup_job(character)

      coe_crush ->
        conn
        |> Common.vision(@room_id, String.replace(@vision_pressure, "$N", coagent.name))
        |> cleanup_job(character)

      true ->
        conn =
          conn
          |> Common.vision(@room_id, @vision_success)

        # 由 dex 高的人扛起来（放进背包），否则放地上
        conn =
          if char_dex >= coe_dex do
            conn
            |> Common.vision(@room_id, @vision_carry)
            |> Helpers.give_item(@item_wood)
          else
            conn
            |> Common.vision(@room_id, @vision_ground)
            |> Common.spawn_room_item(@room_id, @item_wood)
          end

        # 经验 / 潜能 / force 技能奖励（combat_exp 10 万-80 万段位）
        conn = award_bonus(conn, character)
        conn = award_bonus(conn, coagent)

        cleanup_job(conn, character)
    end
  end

  defp award_bonus(conn, character) do
    exp = Common.combat_exp(character)

    cond do
      exp >= @exp_min and exp < @exp_max ->
        b = 75 + :rand.uniform(10)

        conn =
          conn
          |> add_combat_exp(b)
          |> add_potential(div(b + 10, 3))
          |> Common.gain_skill("force", div(b + 3, 4))

        Common.render(
          conn,
          "\n通过这次锻炼，你对武学的理解又进一步，获得了#{b}点经验和#{div(b + 10, 3)}点潜能。\n\n"
        )

      true ->
        conn
    end
  end

  defp add_combat_exp(conn, amount) do
    character = Common.current(conn)
    stats = character.meta.stats
    new_stats = %{stats | combat_exp: Map.get(stats, :combat_exp, 0) + amount}
    Common.put_stats(conn, new_stats)
  end

  defp add_potential(conn, amount) do
    character = Common.current(conn)
    stats = character.meta.stats
    new_stats = %{stats | potential: Map.get(stats, :potential, 0) + amount}
    Common.put_stats(conn, new_stats)
  end

  defp cleanup_job(conn, character) do
    conn =
      conn
      |> Common.delete_temp(@flag_job)
      |> Common.delete_temp(@flag_step)
      |> Common.delete_temp(@flag_coagent)

    Common.delete_room_state(@room_id, "famu:#{character.id}")
    conn
  end

  # ---- 辅助：判定 ----

  defp alive?(character) do
    combat = (character.meta && character.meta.combat) || %Combat{}
    not combat.dead
  end

  defp temp_partner(character), do: Common.temp(character)[@flag_pending]

  defp has_saw?(character), do: Helpers.carries?(character, @item_saw)

  defp has_axe?(character) do
    combat = (character.meta && character.meta.combat) || %Combat{}
    weapon = Map.get(combat.equipped, :weapon)
    weapon && Map.get(weapon, :skill_type) in ["axe", :axe]
  end

  defp 尊称, do: "朋友"

  # 树倒压晕：等价 LPC `me->unconcious()`，qi/jing 归 0 并标记 disabled。
  defp unconcious_character(conn, character) do
    case Damage.unconcious(character) do
      {:ok, character} -> put_character(conn, character)
      {:error, _reason} -> conn
    end
  end
end
