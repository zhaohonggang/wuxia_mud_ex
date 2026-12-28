defmodule Kantele.World.RoomActions.Mingjiao.Gudi2.Enter do
  @moduledoc """
  `d/mingjiao/gudi2.c::do_enter`：`enter dong` 钻山洞，按 `age` 判定能否通过。

  LPC 进洞前会把 `deep_inventory(me)` 中所有 `is_character()`（坐骑 / 背负 NPC）
  放回当前房间；ex 引擎的角色背包不含内嵌角色实体，该分支对应空集合。
  `age < 15` → `mingjiao:gudi3`；否则洞壁挤压 `receive_damage("qi", 150)` +
  `receive_wound("qi", 100)`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Helpers

  @deny "你要往哪里去？\n"
  @start "$N深吸了一口气，慢慢沿着洞壁往里爬去。\n\n"
  @ok "$N爬进数丈，忽见前面透进光亮，心中大喜，手足兼施，加速前行。\n\n"
  @fail """
  $N行进丈许，洞窟渐窄，再也容身不下。$N顿时劲运双肩，向前一
  挤，身子果然前进了尺许，可是再想前行，却已万万不能，坚硬的
  石壁压在他胸口背心，竟然气也喘不过来。$N窒息难受，只得后退，
  不料身子嵌在坚石之中，前进固是不能，后退却也已不得，这一下
  $N吓得魂飞魄散，竭尽生平之力，双臂向石上猛推，身子才退了尺
  许，猛觉得胸口一阵剧痛，竟已轧断了一根肋骨。\n\n
  """
  @target "mingjiao:gudi3"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) != "dong" do
      Helpers.render_to_player(conn, @deny)
    else
      conn = Helpers.broadcast_vision(conn, room_id, @start)
      character = Helpers.current(conn)

      if age_of(character) < 15 do
        conn
        |> Helpers.broadcast_vision(room_id, @ok)
        |> Helpers.move_to(@target)
      else
        {:ok, character} = Damage.receive_damage(character, :qi, 150)
        {:ok, character} = Damage.receive_wound(character, :qi, 100)
        Records.save(character)

        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(room_id, @fail)
      end
    end
  end

  defp age_of(character) do
    env = character.meta.env || %{}
    Map.get(env, :age) || Map.get(env, "age") || Map.get(character, :age) || 0
  end
end
