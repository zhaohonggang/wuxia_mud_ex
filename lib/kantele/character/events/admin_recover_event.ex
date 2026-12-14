defmodule Kantele.Character.AdminRecoverEvent do
  @moduledoc """
  LPC `cmds/imm/recover.c` 的目标侧执行端。

  外部命令只发事件，目标角色在自己的 Foreman 进程内恢复 qi/jing/jingli/neili、
  饱食/饮水、清除条件与幽灵态，避免跨进程直接改写别人的状态。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage

  @hiy "\e[1;33m"
  @nor "\e[0m"

  def run(conn, %{data: data}) do
    conn = put_character(conn, restore_character(conn.character, Map.get(data, :from)))

    text =
      case Map.get(data, :from) do
        nil ->
          @hiy <> "你口中念念有词，不一会儿就变得精神焕发，神采奕奕。\n" <> @nor

        from ->
          @hiy <> "#{from}伸手一指，你立刻精神焕发，神采奕奕。\n" <> @nor
      end

    render(conn, CommandView, "text", %{text: text})
  end

  @doc "恢复角色自身状态，返回更新后的 character（供命令与事件共用）。"
  def restore_character(character, _from \\ nil) do
    meta = character.meta
    vitals = restore_vitals(character, meta.vitals)

    combat = Map.get(meta, :combat) || %{}
    damage = Map.get(meta, :damage) || %{}
    env = Map.get(meta, :env) || %{}

    %{
      character
      | meta:
          meta
          |> Map.put(:vitals, vitals)
          |> Map.put(:combat, Map.put(combat, :dead, false))
          |> Map.put(:damage, Map.put(damage, :ghost, false))
          |> Map.put(:env, Map.put(env, "ghost", false))
          |> Map.put(:temp, Map.put(meta.temp || %{}, "block_msg/all", false))
    }
  end

  def restore_vitals(character, nil), do: restore_vitals(character, Vitals.new())

  def restore_vitals(character, %Vitals{} = vitals) do
    max_food = Damage.max_food_capacity(character)
    max_water = Damage.max_water_capacity(character)

    %{
      vitals
      | qi: vitals.max_qi || vitals.base_qi || 150,
        jing: vitals.max_jing || vitals.base_jing || 120,
        jingli: vitals.max_jingli || 0,
        neili: vitals.max_neili || vitals.base_neili || 200,
        food: max_food,
        water: max_water,
        base_qi: vitals.base_qi || vitals.max_qi || 150,
        base_jing: vitals.base_jing || vitals.max_jing || 120,
        base_neili: vitals.base_neili || vitals.max_neili || 200
    }
  rescue
    _ ->
      %{
        vitals
        | qi: vitals.max_qi || 150,
          jing: vitals.max_jing || 120,
          jingli: vitals.max_jingli || 0,
          neili: vitals.max_neili || 200,
          food: vitals.food || 200,
          water: vitals.water || 200
      }
  end
end
