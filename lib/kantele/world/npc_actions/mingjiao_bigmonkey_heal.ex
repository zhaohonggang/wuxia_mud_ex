defmodule Kantele.World.NpcActions.MingjiaoBigmonkeyHeal do
  @moduledoc """
  白猿 `do_lifeheal()`（`d/mingjiao/npc/bigmonkey.c`，`mingjiao:gudi4` 的 `heal` 动词）：

  1. 参数须 `bai yuan` / `bai` / `yuan`；`bag_count < 1` 拒绝
  2. `medical >= 100`，携带 `fish bone`（吃尽大白鱼后的鱼骨）
  3. 装备剑/刀/匕首类武器（`Trigger.weapon_skill_type/1`）
  4. 缝合手术长文案；置 `can_learn/jiuyang-shengong/kunlun` + exp/pot/score
  5. 若白猿持蟠桃 → 给 `emei:pantao`；`bag_count - 1`，地面生成 `mingjiao:bag`
  """
  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{PlayerMeta, Records, Stats}
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.{Helpers, Trigger}

  @deny_arg "你要干什么？\n"
  @deny_bag "大白猿一把跳开，不想让你医治。\n"
  @deny_medical "你连基本医术都没学好，还谈什么医治。\n"
  @deny_bone "你手中医疗器具不够，无法医治。\n"
  @deny_weapon "你还是找个锋利点的武器装上后再来开刀吧。\n"
  @surgery """
  $N割开右边及上端的缝线，再斜角切开早已联结的腹皮，只见它肚子里竟藏著一个油布包裹。$N将油布包放在一边，以鱼骨做针，在它腹皮上刺下一个个小孔，再将树皮撕成细丝，穿过小孔打结，勉强将白猿的腹肌缝好，在创口敷上草药。
  """
  @pantao_vision "\n白猿吱吱吱叫了两声，从身后摸出个水灵灵的大蟠桃，又嗅了嗅。\n"
  @bag_count_key "bag_count"
  @kunlun_mark "can_learn/jiuyang-shengong/kunlun"

  @impl true
  def run(conn, %{trailing: trailing, room_id: room_id}) do
    arg = String.trim(trailing)

    cond do
      arg not in ["bai yuan", "bai", "yuan"] ->
        Helpers.render_to_player(conn, @deny_arg)

      bag_count(room_id) < 1 ->
        Helpers.render_to_player(conn, @deny_bag)

      true ->
        character = Helpers.current(conn)
        stats = character.meta.stats || %Stats{}

        cond do
          Stats.skill(stats, "medical") < 100 ->
            Helpers.render_to_player(conn, @deny_medical)

          not Helpers.carries?(character, "fish bone") ->
            Helpers.render_to_player(conn, @deny_bone)

          Trigger.weapon_skill_type(character) not in ["sword", "blade", "dagger"] ->
            Helpers.render_to_player(conn, @deny_weapon)

          true ->
            heal(conn, character, room_id)
        end
    end
  end

  defp heal(conn, character, room_id) do
    conn = Helpers.broadcast_vision(conn, room_id, @surgery)

    exp = :rand.uniform(3000) + 1999
    pot = :rand.uniform(500) + 499
    score = :rand.uniform(100) + 99

    stats =
      character.meta.stats ||
        %Stats{}
        |> Map.put(
          :combat_exp,
          (Map.get(character.meta.stats || %Stats{}, :combat_exp) || 0) + exp
        )
        |> Stats.improve_potential(pot, character)
        |> Map.put(:score, (Map.get(character.meta.stats || %Stats{}, :score) || 0) + score)

    meta =
      character.meta
      |> PlayerMeta.put_temp(@kunlun_mark, 1)
      |> Map.put(:stats, stats)

    character = %{character | meta: meta}
    Records.save(character)
    conn = put_character(conn, character)

    conn =
      if Room.get_state_by_id(room_id, "pantao") == 1 do
        Room.put_state_by_id(room_id, "pantao", 0)

        conn
        |> Helpers.broadcast_vision(room_id, @pantao_vision)
        |> Helpers.give_item("emei:pantao")
      else
        conn
      end

    Room.put_state_by_id(room_id, @bag_count_key, bag_count(room_id) - 1)
    drop_bag(room_id)
    conn
  end

  defp bag_count(room_id) do
    case Room.get_state_by_id(room_id, @bag_count_key) do
      nil -> 1
      count when is_integer(count) -> count
      _ -> 1
    end
  end

  defp drop_bag(room_id) do
    instance = %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: "mingjiao:bag",
      created_at: DateTime.utc_now()
    }

    Room.add_item(room_id, instance)
  end
end
