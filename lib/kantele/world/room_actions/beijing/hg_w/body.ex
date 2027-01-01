defmodule Kantele.World.RoomActions.Beijing.HgW.Body do
  @moduledoc """
  `d/beijing/hg_w.c::do_body`（verb `body`，皇宫偏殿回满状态）。

  LPC 原文：

      max = ob->query("max_qi");   ob->set("eff_qi", max);  ob->set("qi", max * 2);
      max = ob->query("max_jing"); ob->set("eff_jing", max); ob->set("jing", max * 2);
      ob->set("neili", ob->query("max_neili") * 2);
      ob->set("jingli", ob->query("max_jingli"));
      max = ob->max_food_capacity();  ob->set("food", max + random(40));
      max = ob->max_water_capacity(); ob->set("water", max + random(40));
      ob->clear_condition();
      return 1;

  EX 映射：

  - LPC `max_qi`/`max_jing`（基础上限）→ `vitals.base_qi`/`base_jing`；
    LPC `eff_qi`/`eff_jing`（伤势上限）→ `vitals.max_qi`/`max_jing`。
  - `qi`/`jing` 超量恢复到基础上限 ×2（内力 `max_neili ×2`，`jingli = max_jingli`）。
  - `food`/`water` = `Damage.max_*_capacity(character) + random(40)`（0..39）。
  - `clear_condition()` → `ConditionEvent.clear_all/1`。
  - 无文案输出，返回 conn。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Records
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @room_id "beijing:hg_w"

  @impl true
  def run(conn, %{room_id: @room_id}) do
    character = Helpers.current(conn)
    vitals = character.meta.vitals || %Vitals{}

    base_qi = vitals.base_qi || vitals.max_qi || 150
    base_jing = vitals.base_jing || vitals.max_jing || 120
    max_neili = vitals.max_neili || vitals.base_neili || 200
    max_jingli = vitals.max_jingli || 0

    new_vitals = %{
      vitals
      | max_qi: base_qi,
        qi: base_qi * 2,
        max_jing: base_jing,
        jing: base_jing * 2,
        neili: max_neili * 2,
        jingli: max_jingli,
        food: Damage.max_food_capacity(character) + :rand.uniform(40) - 1,
        water: Damage.max_water_capacity(character) + :rand.uniform(40) - 1
    }

    character = %{character | meta: %{character.meta | vitals: new_vitals}}
    Records.save(character)

    conn
    |> put_character(character)
    |> ConditionEvent.clear_all()
  end

  def run(_conn, _params), do: :not_handled
end
