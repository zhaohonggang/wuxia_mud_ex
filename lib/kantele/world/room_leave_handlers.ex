defmodule Kantele.World.RoomLeaveHandlers do
  @moduledoc """
  房间离开副作用（对应 LPC 各房间 `valid_leave()` 中 `return 1` 前后的
  重生 NPC / 广播 / 设置天性 / 授特技）。

  `MoveEvent.commit/2` 在移动完成后按 `{旧房间 id, 出口方向}` 调用本模块，
  只负责副作用，不参与 `exit_vetoes` 阻断判定（阻断仍由 `room.ex` 负责）。

  ## 覆盖范围（#17 register.comments.txt）

  - `register:entry`：离开时若水笙/狄云不在房内则补刷，广播「狄云对$N一抱拳…」
  - `register:roome` / `roomn` / `rooms` / `roomw`：离开时若对应 NPC 不在则补刷，
    调用 `check_leave(me, dir)`：
    - `dir == "out"`：设 `meta.character`（天性）、`meta.env["startroom"] = "city:guangchang"`，
      若 `combat/dietimes > random(3)` 则授予 `trick`/`wrath` 特技，广播 + 私有文案；
    - 其它方向：NPC 专属挽留台词（哼，没眼光！/ 胆小鬼！/ 可惜啊可惜… / 不好玩儿。）
  """
  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @city_startroom "city:guangchang"

  # LPC `SPECIAL_D("trick")->name()` / `SPECIAL_D("wrath")->name()`
  @trick_name "鬼话连篇"
  @wrath_name "愤怒之心"

  @specs %{
    # LPC d/taishan/kedian2.c valid_leave：dir == "down" 时 me->delete_temp("rent_paid")，
    # 离开客店二楼下楼时清除已付房租标记。
    "taishan:kedian2" => %{
      delete_temp_on_exit: %{
        "down" => ["rent_paid"]
      }
    },

    # #56 LPC d/hangzhou/kedian3.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "hangzhou:kedian3" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # #57 LPC d/quanzhen/kedian2.c valid_leave：dir == "down" 时 me->delete_temp("rent_paid")。
    "quanzhen:kedian2" => %{
      delete_temp_on_exit: %{
        "down" => ["rent_paid"]
      }
    },

    # #58 LPC d/dali/kedian2.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "dali:kedian2" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # #58 LPC d/dali/heshang.c valid_leave：dex < 25 时私发「你往藤桥下看了一眼，忽然怕了。」并
    # me->unconcious()，之后仍放行（不拦阻移动）。
    "dali:heshang" => %{
      heshang_dex: true
    },

    # LPC d/huanghe/kedian3.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")，
    # 离开客店二楼客房时清除已付房租标记。
    "huanghe:kedian3" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # LPC d/lanzhou/kedian3.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "lanzhou:kedian3" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # LPC d/suzhou/kedian3.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "suzhou:kedian3" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # #54 LPC d/xiyu/kedian3.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "xiyu:kedian3" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # LPC d/kunming/kedian1.c valid_leave：dir == "eastdown" 时 me->delete_temp("rent_paid")。
    "kunming:kedian1" => %{
      delete_temp_on_exit: %{
        "eastdown" => ["rent_paid"]
      }
    },

    # LPC d/fuzhou/rongcheng2.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")。
    "fuzhou:rongcheng2" => %{
      delete_temp_on_exit: %{
        "out" => ["rent_paid"]
      }
    },

    # LPC d/fuzhou/mishi.c valid_leave：任意方向离开都清 marks/辟1、marks/辟2。
    # "*" 为通配方向键（见 apply_leave/4）。
    "fuzhou:mishi" => %{
      delete_temp_on_exit: %{
        "*" => ["marks/辟1", "marks/辟2"]
      }
    },

    # LPC d/kunlun/bainiushan.c::valid_leave：任意方向离开都 me->delete_temp("marks/wo")。
    "kunlun:bainiushan" => %{
      delete_temp_on_exit: %{
        "southwest" => ["marks/wo"]
      }
    },

    # LPC d/room/caihong/houyuan.c 与 d/room/panlong/huayuan.c::valid_leave：
    # 离开藤椅时若 has_sit 置位，播「掸掸尘土，站了起来」并清标记。
    "room:houyuan" => %{
      delete_temp_on_exit: %{
        "south" => ["has_sit"]
      },
      delete_temp_vision: %{
        "has_sit" => "$N掸掸尘土，站了起来。\n"
      }
    },
    "room:huayuan" => %{
      delete_temp_on_exit: %{
        "up" => ["has_sit"],
        "down" => ["has_sit"],
        "south" => ["has_sit"],
        "east" => ["has_sit"],
        "west" => ["has_sit"]
      },
      delete_temp_vision: %{
        "has_sit" => "$N掸掸尘土，站了起来。\n"
      }
    },

    # LPC d/yanziwu/xiaoting.c valid_leave：任意方向离开都清 marks/sit 与 tea_cup。
    "yanziwu:xiaoting" => %{
      delete_temp_on_exit: %{
        "north" => ["marks/sit", "tea_cup"],
        "south" => ["marks/sit", "tea_cup"],
        "east" => ["marks/sit", "tea_cup"],
        "west" => ["marks/sit", "tea_cup"]
      }
    },

    # #40 LPC d/meizhuang/mishi.c valid_leave：任意方向离开密室都清 marks/跳1。
    "meizhuang:mishi" => %{
      delete_temp_on_exit: %{
        "down" => ["marks/跳1"],
        "out" => ["marks/跳1"]
      }
    },

    # LPC d/lingzhou/chema2.c valid_leave：dir == "out" 时 me->delete_temp("rent_paid")，
    # 离开车马店二楼（下楼）时清除已付房租标记。chema2 无 "out" 出口，实际离开
    # 方向为 "down"，故映射 down。
    "lingzhou:chema2" => %{
      delete_temp_on_exit: %{
        "down" => ["rent_paid"]
      }
    },

    # LPC d/village/temple2.c valid_leave：离开小棚子时清 marks/王（任务标记）。
    # 出口方向：down（回打谷场）、west（回玄坛庙）。
    "village:temple2" => %{
      delete_temp_on_exit: %{
        "down" => ["marks/王"],
        "west" => ["marks/王"]
      }
    },
    "register:entry" => %{
      npcs: ["shuisheng", "diyun"],
      leave: "狄云对$N一抱拳，道：人生路全靠自己走，朋友走好！\n",
      leave_self: "狄云对你一抱拳，道：人生路全靠自己走，朋友走好！\n"
    },
    "register:roome" => %{
      npcs: ["lu"],
      npc_name: "陆天抒",
      character: "光明磊落",
      skill: "wrath",
      skill_name: @wrath_name,
      out: "陆天抒对$N笑道：去吧！去吧！\n",
      out_self: "陆天抒对你笑道：去吧！去吧！\n",
      other_dir: "west",
      other_msg: "陆天抒叹了口气。\n陆天抒说道：可惜啊可惜，光明大道岂能不走？\n"
    },
    "register:roomn" => %{
      npcs: ["li"],
      npc_name: "李自成",
      character: "心狠手辣",
      skill: "wrath",
      skill_name: @wrath_name,
      out: "李自成对$N狂笑道：哈哈哈！杀光那帮伪君子！\n",
      out_self: "李自成对你狂笑道：哈哈哈！杀光那帮伪君子！\n",
      other_dir: "south",
      other_msg: "李自成对你嗤笑了一声。\n李自成说道：胆小鬼！\n"
    },
    "register:rooms" => %{
      npcs: ["wei"],
      npc_name: "韦小宝",
      character: "狡黠多变",
      skill: "trick",
      skill_name: @trick_name,
      out: "韦小宝对$N笑道：走！多捣点乱，那多有意思？\n",
      out_self: "韦小宝对你笑道：走！多捣点乱，那多有意思？\n",
      other_dir: "north",
      other_msg: "韦小宝摇了摇头。\n韦小宝说道：不好玩儿。\n"
    },
    "register:roomw" => %{
      npcs: ["hua"],
      npc_name: "花铁干",
      character: "阴险奸诈",
      skill: "trick",
      skill_name: @trick_name,
      out: "花铁干对$N奸笑道：上路吧。\n",
      out_self: "花铁干对你奸笑道：上路吧。\n",
      other_dir: "east",
      other_msg: "花铁干对你嗤笑了一声。\n花铁干说道：哼，没眼光！\n"
    },

    # #42 LPC d/shenfeng/shamo3.c valid_leave：离房按 water 结算。
    # water == 0 → 写「抬到龙门客栈」+ unconcious + move("shenfeng:longmen")；
    # 0 < water < 20 → 写「渴得眼冒金星」+ set("water", 0)；
    # water >= 20 → add("water", -20)。
    "shenfeng:shamo3" => %{
      shamo3_water: true
    }
  }

  @doc "房间离开副作用入口；未配置房间原样返回 conn。"
  def run(conn, room_id, exit_name) when is_binary(room_id) do
    case Map.get(@specs, room_id) do
      nil -> conn
      spec -> apply_leave(conn, room_id, exit_name, spec)
    end
  end

  def run(conn, _room_id, _exit_name), do: conn

  @doc "本模块配置的房间 id（覆盖度统计/测试用）。"
  def rooms(), do: Map.keys(@specs)

  defp apply_leave(conn, room_id, exit_name, spec) do
    Enum.each(Map.get(spec, :npcs, []), &ensure_npc_present(room_id, &1))

    # 删除特定退出方向要清的 temp 标记（如 kedian2 下山删 rent_paid）
    delete_on_exit = Map.get(spec, :delete_temp_on_exit, %{})
    keys = Map.get(delete_on_exit, exit_name, []) ++ Map.get(delete_on_exit, "*", [])
    conn = apply_delete_temp(conn, keys, room_id, Map.get(spec, :delete_temp_vision, %{}))

    cond do
      spec[:heshang_dex] ->
        apply_heshang_dex(conn)

      spec[:shamo3_water] ->
        apply_shamo3_water(conn)

      is_binary(spec[:leave]) ->
        broadcast_and_self(conn, room_id, spec.leave, spec.leave_self)

      is_binary(spec[:out]) and exit_name == "out" ->
        conn = broadcast_and_self(conn, room_id, spec.out, spec.out_self)
        apply_character(conn, spec)

      exit_name == spec[:other_dir] ->
        Room.tell_room(%{id: room_id}, spec.other_msg)
        conn

      true ->
        conn
    end
  end

  # LPC message_vision：对留在房内的人用玩家姓名，对行动者用「你」。
  defp broadcast_and_self(conn, room_id, others_template, self_text) do
    name = current(conn).name

    Room.tell_room(%{id: room_id}, String.replace(others_template, "$N", name), [
      current(conn).pid
    ])

    render(conn, CommandView, "text", %{text: self_text})
  end

  # LPC d/dali/heshang.c::valid_leave：
  #   if (me->query_dex()<25) { tell_object(me,"你往藤桥下看了一眼，忽然怕了。\n"); me->unconcious(); }
  #   return ::valid_leave(me, dir);
  defp apply_heshang_dex(conn) do
    character = current(conn)
    stats = Map.get(character.meta || %{}, :stats) || %Kantele.Character.Stats{}

    if Kantele.Character.Stats.dex(stats) < 25 do
      conn
      |> render(CommandView, "text", %{text: "你往藤桥下看了一眼，忽然怕了。\n"})
      |> Break.unconcious()
      |> then(fn c ->
        Records.save(current(c))
        c
      end)
    else
      conn
    end
  end

  # LPC d/shenfeng/shamo3.c::valid_leave 的饮水结算（对应 me->query("water")）。
  defp apply_shamo3_water(conn) do
    character = current(conn)
    meta = character.meta || %{}
    vitals = Map.get(meta, :vitals) || %{}
    water = Map.get(vitals, :water, 0) || 0

    cond do
      water == 0 ->
        conn
        |> render(CommandView, "text", %{
          text: "你已经感到快不行了，冥冥中觉得有人把你抬到龙门客栈。\n"
        })
        |> Break.unconcious()
        |> then(fn c ->
          Records.save(current(c))
          c
        end)
        |> RoomHelpers.move_to("shenfeng:longmen")

      water > 0 and water < 20 ->
        character = %{character | meta: %{meta | vitals: %{vitals | water: 0}}}
        Records.save(character)

        conn
        |> put_character(character)
        |> render(CommandView, "text", %{text: "你过度缺水，渴得眼冒金星。\n"})

      water >= 20 ->
        character = %{character | meta: %{meta | vitals: %{vitals | water: water - 20}}}
        Records.save(character)
        put_character(conn, character)

      true ->
        conn
    end
  end

  defp apply_character(conn, spec) do
    character = current(conn)
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    env = Map.put(env, "startroom", @city_startroom)

    specials = Map.get(character.attributes || %{}, "special_skills", %{}) || %{}
    dietimes = dietimes(character)

    {attributes, env, extra_text} =
      if dietimes > :rand.uniform(3) - 1 and !Map.get(specials, spec.skill) do
        {
          Map.put(
            character.attributes || %{},
            "special_skills",
            Map.put(specials, spec.skill, true)
          ),
          Map.put(env, :special_skills, [spec.skill | List.wrap(Map.get(env, :special_skills))]),
          "你领悟了特技#{spec.skill_name}(help special)。\n"
        }
      else
        {character.attributes || %{}, env, ""}
      end

    meta = %{meta | character: spec.character, env: env}
    character = %{character | meta: meta, attributes: attributes}
    Kantele.Character.Records.save(character)

    conn
    |> put_character(character)
    |> then(fn c ->
      if extra_text == "", do: c, else: render(c, CommandView, "text", %{text: extra_text})
    end)
  end

  # LPC `me->query("combat/dietimes")`：ex 未单独累计死亡次数，读兼容键，缺省 0。
  defp dietimes(character) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}
    temp = Map.get(meta, :temp) || %{}
    combat = Map.get(meta, :combat) || %{}

    combat_temp =
      if is_map(combat), do: Map.get(combat, :temp) || Map.get(combat, "temp") || %{}, else: %{}

    Map.get(temp, "combat/dietimes") || Map.get(env, "combat/dietimes") ||
      Map.get(combat_temp, "dietimes") || Map.get(combat_temp, :dietimes) ||
      Map.get(temp, :dietimes) || Map.get(env, :dietimes) || 0
  end

  # LPC `if (!objectp(present(...))) { ob = new(...); ob->move(this_object()); }`
  # 兜底补刷；正常情况下 UCL room_characters 已常驻，且死亡后由 combat/respawn 自动复活。
  defp ensure_npc_present(room_id, npc_id) do
    with %Kalevala.Character{} = proto <- Kantele.World.find_npc_definition(npc_id),
         false <- npc_present?(room_id, proto.name),
         zone_id = room_id |> String.split(":") |> hd(),
         sup when is_pid(sup) <-
           GenServer.whereis(Kalevala.World.CharacterSupervisor.global_name(zone_id)),
         npc = %{
           proto
           | id: Kalevala.Character.generate_id(),
             room_id: room_id,
             meta: %{
               proto.meta
               | zone_id: zone_id,
                 combat: Kantele.Character.Combat.new(),
                 combat_config: %Kantele.Character.NPCConfig{spawn_room_id: room_id}
             }
         },
         {:ok, _pid} <-
           Kalevala.World.start_character(npc,
             supervisor_name: sup,
             communication_module: Kantele.Communication,
             initial_controller: Kantele.Character.SpawnController,
             quit_view: {Kantele.Character.QuitView, "disconnected"}
           ) do
      :ok
    else
      _ -> :skip
    end
  rescue
    _ -> :skip
  catch
    _, _ -> :skip
  end

  defp npc_present?(room_id, name) do
    case Room.snapshot(room_id) do
      %{private: %{characters: chars}} when is_list(chars) ->
        Enum.any?(chars, fn c ->
          Map.get(c, :name) == name or
            name in (Map.get(c, :meta, %{}) |> Map.get(:aliases, []))
        end)

      _ ->
        false
    end
  rescue
    _ -> false
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  # 删除角色 meta.temp 下的指定键（LPC me->delete_temp/1），仅对存在的键操作，缺失忽略。
  defp apply_delete_temp(conn, [], _room_id, _visions), do: conn

  defp apply_delete_temp(conn, keys, room_id, visions) when is_list(keys) do
    character = current(conn)
    temp = Map.get(character.meta || %{}, :temp) || %{}
    new_temp = Enum.reduce(keys, temp, fn key, acc -> Map.delete(acc, key) end)
    meta = %{character.meta | temp: new_temp}
    character = %{character | meta: meta}
    Kantele.Character.Records.save(character)
    conn = put_character(conn, character)

    # 仅当确有该标记被清除时才播报（对应 LPC `if (me->query_temp("has_sit"))`）。
    Enum.reduce(keys, conn, fn key, acc ->
      case {Map.get(temp, key), Map.get(visions || %{}, key)} do
        {value, template} when not is_nil(value) and is_binary(template) ->
          Kantele.World.RoomActions.Helpers.broadcast_vision(acc, room_id, template)

        _ ->
          acc
      end
    end)
  end
end
