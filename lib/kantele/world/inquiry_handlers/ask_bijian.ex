defmodule Kantele.World.InquiryHandlers.AskBijian do
  @moduledoc """
  任我行「比剑 / 剑法」决斗（LPC ren.c ask_bijian / do_accept）。

  LPC 源（meizhuang.comments.txt lines 250-261）：任我行按条件分支回应，
  全部通过后设 `want_bijian` 临时标记、广播八路名门剑法叙事，最后
  木剑劈出令问者昏倒，随后进入真实战斗。

  ## UCL 配置（`inquiries` 的 map 值）

      value = {
        kind = "ask_bijian"
        min_combat_exp = 1500000   # 经验门槛，缺省 0（不拦）
        require_sword = true       # 是否必须持剑，缺省 false
        want_bijian_msg = "..."    # want_bijian temp 已设时的不耐烦文案
        already_fought_msg = "..." # skybook/xiaoao/bijian 已设时的文案
        already_fail_msg = "..."   # bijian_fail temp 已设时的文案
        not_worthy_msg = "..."     # 经验不足时的文案
        no_sword_msg = "..."       # 未持剑时的文案
      }

  ## 门序（与 LPC ren.c 一致）

    1. want_bijian temp 已设 → want_bijian_msg（不耐烦）
    2. skybook/xiaoao/bijian env 已设 → already_fought_msg（已比试过）
    3. bijian_fail temp 已设 → already_fail_msg（已输过）
    4. combat_exp < min_combat_exp → not_worthy_msg（不配）
    5. require_sword 且未持剑 → no_sword_msg（需持剑）
    全部通过 → 设 want_bijian temp，广播八路剑法叙事，NpcAttack.kill_ob 发起决斗

  与 LPC 的差异：
  - 八路剑法叙事以房间广播原语（Helpers.broadcast/say）替代 LPC command("say")/say()。
  - 昏倒结果由发起的战斗（kill_ob）交由心跳战斗接管，不再单独建模昏迷状态。
  - `skybook/xiaoao/bijian` 读取 `meta.env` 扁平键（Helpers.flag?/2）。
  """

  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.NpcActions.NpcAttack

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      want_bijian_set?(conn, character) ->
        reply(conn, msg(config, "want_bijian_msg"))

      already_fought?(character) ->
        reply(conn, msg(config, "already_fought_msg"))

      already_fail_set?(conn, character) ->
        reply(conn, msg(config, "already_fail_msg"))

      below_min_exp?(character, config) ->
        reply(conn, msg(config, "not_worthy_msg"))

      sword_required_and_missing?(character, config) ->
        reply(conn, msg(config, "no_sword_msg"))

      true ->
        engage(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  # ---- 条件判定 ----

  defp want_bijian_set?(conn, _character) do
    Helpers.temp(conn, "want_bijian") == true
  end

  defp already_fought?(character) do
    Helpers.flag?(character, "skybook/xiaoao/bijian")
  end

  defp already_fail_set?(conn, _character) do
    Helpers.temp(conn, "bijian_fail") == true
  end

  defp below_min_exp?(character, config) do
    case Map.get(config, "min_combat_exp") do
      min when is_integer(min) and min > 0 ->
        stats = Map.get(character.meta, :stats) || %{}
        exp = Map.get(stats, :combat_exp) || Map.get(stats, "combat_exp") || 0
        is_integer(exp) and exp < min

      _ ->
        false
    end
  end

  defp sword_required_and_missing?(character, config) do
    case Map.get(config, "require_sword") do
      flag when flag in [true, "true"] ->
        equipped_weapon_skill_type(character) != "sword"

      _ ->
        false
    end
  end

  # 当前装备武器的 skill_type（combat.equipped[:weapon].skill_type）。
  # 兼容 struct（atom 键）与裸 map（string 键），测试/加载两种形态都能读。
  defp equipped_weapon_skill_type(character) do
    combat = Map.get(character.meta, :combat) || %{}

    equipped =
      case combat do
        %Kantele.Character.Combat{} = c -> Map.get(c, :equipped, %{})
        _ -> Map.get(combat, :equipped) || Map.get(combat, "equipped") || %{}
      end

    weapon =
      case equipped do
        %{weapon: w} when is_map(w) -> w
        %{"weapon" => w} when is_map(w) -> w
        _ -> %{}
      end

    Map.get(weapon, :skill_type) || Map.get(weapon, "skill_type") || nil
  end

  # ---- 进入决斗（全部条件通过）----

  defp engage(conn, character, config, data) do
    room_id = room_id(data)
    npc_name = Map.get(data, :npc_name) || "任我行"
    player_name = character.name || "你"

    conn =
      conn
      |> put_want_bijian_temp()
      |> broadcast_narrative(room_id, npc_name, player_name)

    attack(conn, character, data)
  end

  defp put_want_bijian_temp(conn) do
    Helpers.put_temp(conn, "want_bijian", true)
  end

  defp broadcast_narrative(conn, room_id, npc_name, player_name) do
    # LPC：先发「他奶奶的，你把剑取了这算什么意思？」（不耐烦开场）
    conn = say(conn, room_id, npc_name, "他奶奶的，你把剑取了这算什么意思？")

    # 八路剑法叙事：每招一句「第N招！<门派>剑法！」，任我行叹「才N招。」
    forms = [
      {"少林派达摩剑法", "一"},
      {"武当派太极剑法", "二"},
      {"峨嵋派回风拂柳剑法", "三"},
      {"嵩山剑法之天外玉龙", "四"},
      {"泰山派十八盘剑法", "五"},
      {"华山剑宗夺命连环三仙剑", "六"},
      {"衡山剑法之一剑落九雁", "七"},
      {"恒山派万花剑法", "八"}
    ]

    conn =
      Enum.reduce(forms, conn, fn {school, nth}, acc ->
        acc
        |> say(room_id, npc_name, "第#{nth}招！#{school}！")
        |> say(room_id, npc_name, "才#{nth}招。")
      end)

    # 结尾：长啸、木剑劈出、问者昏倒
    conn = say(conn, room_id, npc_name, "他奶奶的，阁下果然武艺超群，再来接我这路剑法！")

    conn =
      broadcast(
        conn,
        room_id,
        "#{npc_name}一声长啸，木剑倏地劈出。#{player_name}当即斜剑刺出，逼得他收剑回挡。#{npc_name}连连呼喝，竟似发疯一般。呼喝越急，出剑也是越快。#{player_name}觉得每一声断喝都令他双耳嗡嗡作响，心烦意乱。"
      )

    conn =
      broadcast(
        conn,
        room_id,
        "突然之间，#{npc_name}石破天惊般一声狂啸。#{player_name}耳中嗡的一声，耳鼓都似震破，脑中一阵晕眩，登时人事不知，昏倒在地……"
      )

    conn
  end

  defp attack(conn, character, data) do
    npc = %{
      id: Map.get(data, :npc_id),
      pid: Map.get(data, :npc_pid),
      name: Map.get(data, :npc_name),
      room_id: Map.get(data, :npc_room_id)
    }

    player = %{
      id: character.id,
      pid: self(),
      name: character.name,
      room_id: character.room_id
    }

    NpcAttack.kill_ob(npc, player)

    conn
  end

  # ---- 小工具 ----

  defp msg(config, key) do
    Map.get(config, key) || default_msg(key)
  end

  defp default_msg("want_bijian_msg"), do: "他奶奶的，你把剑取了这算什么意思？"
  defp default_msg("already_fought_msg"), do: "我们已经比试过了，没必要再战一场。"
  defp default_msg("already_fail_msg"), do: "你已经输了，再比下去也没什么结果。"
  defp default_msg("not_worthy_msg"), do: "你还不配和我比剑！"
  defp default_msg("no_sword_msg"), do: "你不拿剑我还和你比什么？"
  defp default_msg(_), do: ""

  defp say(conn, room_id, npc_name, text) do
    Helpers.say(conn, room_id, npc_name, text)
  end

  defp broadcast(conn, room_id, text) do
    Helpers.broadcast(conn, room_id, text <> "\n")
  end

  defp room_id(data) do
    case Map.get(data, :npc_room_id) do
      rid when is_binary(rid) -> rid
      _ -> nil
    end
  end

  defp reply(conn, text) when is_binary(text) do
    import Kalevala.Character.Conn, only: [render: 4, prompt: 4]
    alias Kantele.Character.CommandView

    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
