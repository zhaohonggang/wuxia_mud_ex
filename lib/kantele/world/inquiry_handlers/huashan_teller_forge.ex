defmodule Kantele.World.InquiryHandlers.HuashanTellerForge do
  @moduledoc """
  #64 华山李铁嘴「伪造」问询（`d/huashan/npc/teller.c:42-51` `do_forge/0`）：

  ```c
  say("李铁嘴两只眼睛四下扫了扫，「嘿嘿嘿」的干笑了几声...\\n");
  write("李铁嘴轻声跟你说道：不是我吹牛，保证蓦的跟原来"
        "字体一模一样，每封信\\n"
        "                       五十两白银，不二价。\\n");
  this_player()->set_temp("marks/李", 1);
  return 1;
  ```

  UCL 端 `characters "teller"` 的 `inquiries` 项：

      { key = "伪造" value = { kind = "huashan_teller_forge" } }

  `announce` 为全房间广播（对应 `say()`），`write` 私发给提问者，
  `marks/李 = 1` 随后由 `Kantele.World.HuashanTellerAccept` 消费。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.NpcActions.Helpers

  @say "李铁嘴两只眼睛四下扫了扫，「嘿嘿嘿」的干笑了几声...\n"
  @write "李铁嘴轻声跟你说道：不是我吹牛，保证蓦的跟原来字体一模一样，每封信\n                       五十两白银，不二价。\n"

  def run(conn, _config, data) when is_map(data) do
    character =
      case conn do
        %{private: %{update_character: c}} when not is_nil(c) -> c
        %{character: c} -> c
      end

    if Map.get(data, :asker_id) == character.id do
      room_id = Map.get(data, :npc_room_id)

      conn =
        if is_binary(room_id) do
          Helpers.broadcast(conn, room_id, @say)
        else
          conn
        end

      meta = PlayerMeta.put_temp(character.meta, "marks/李", 1)

      conn
      |> put_character(%{character | meta: meta})
      |> render(CommandView, "text", %{text: @write})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn
end
