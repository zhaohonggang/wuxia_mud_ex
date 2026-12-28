defmodule Kantele.World.NpcActions.HuashanDoctor do
  @moduledoc """
  妙手郎中 `accept zigong`（`#64`：`d/huashan/npc/doctor.c::do_accept`）。

  - 参数非 `zigong` → `:not_handled`；
  - 玩家非「男性」→ `chat` 频道播报「…想自宫可惜办不到, 哈哈..」；
  - 玩家「男性」→ `chat` 频道播报「…自宫练辟邪剑法啦!」，置 `marks/自宫 = 1`，
    并将 `gender` 改为「无性」（对应后山偷听葵花宝典剧情的性别门）。

  LPC 走 `CHANNEL_D->do_channel(..., "chat", ...)`，故以
  `Communication.announce/2` 发全服闲聊频道，而非房间 vision。
  """

  use Kantele.World.NpcAction

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Communication
  alias Kantele.World.RoomActions.Helpers

  @room_id "huashan:doctorroom"

  @impl true
  def run(conn, %{verb: "accept", trailing: arg, room_id: @room_id}) do
    if String.trim(to_string(arg || "")) != "zigong" do
      :not_handled
    else
      character = Helpers.current(conn)
      env = Map.get(character.meta, :env) || %{}
      gender = Map.get(env, "gender") || Map.get(env, :gender) || Map.get(character.meta, :gender)
      name = Map.get(character, :name) || "某人"

      if gender != "男性" do
        Communication.announce("chat", "#{name} 想自宫可惜办不到, 哈哈..\n")
        conn
      else
        meta =
          character.meta
          |> PlayerMeta.put_mark("自宫", 1)
          |> Map.put(:env, Map.put(env, "gender", "无性"))
          |> Map.put(:gender, "无性")

        character = %{character | meta: meta}
        Records.save(character)

        Communication.announce("chat", "#{name} 自宫练辟邪剑法啦! \n")
        Kalevala.Character.Conn.put_character(conn, character)
      end
    end
  end

  def run(_conn, _params), do: :not_handled
end
