defmodule Kantele.World.RegisterPrison do
  @moduledoc """
  #17 `d/register/prison.c` 的抓回 / 收押 / 释放文案与落点（第十八层地狱）。

  LPC `clone/user/user.c::get_into_prison` / `leave_prison` 调用当前 `prison`
  对象的 `catch_back(me)` / `catch_ob(me)` / `free_ob(me)`；ex 侧对应
  `CatcherCaptureEvent`（收押）与 `FreeCommand`（释放）。

  - `catch_back/1`：越狱被抓回时两段文案（第一段的 `$N` 留给 `VisionView`
    渲染为「你」/姓名，第二段排除行动者本人并直接拼姓名）
  - `catch_ob/1`：初次收押两段文案
  - `free_ob/1`：释放三段文案（第一段 `$N` 同上；第二段排除本人；
    第三段为 `tell_object` 私有文案）
  - `free_startroom/1`：鬼魂 → `death:gate`，否则 → `city:wumiao`
    （LPC `me->is_ghost() ? "/d/death/gate" : "/d/city/wumiao"`）
  """
  @catch_back_1 """
  忽然一阵诡秘的烟雾弥漫在四周，两个青面獠牙的小鬼跳了出来，一把抓住$N，用
  铁链锁住，恶狠狠的叫道：“好家伙！我让你跑...”

  """

  @catch_ob_1 """
  忽然一阵诡秘的烟雾弥漫在四周，两个青面獠牙的小鬼跳了出来，一把抓住$N，用
  铁链锁住，恶狠狠的叫道：“站住！你犯案了，快跟我们走吧！”

  """

  @vanish_1 "忽的一道金光，你登时什么也看不到了...\n\n"
  @free_1 "忽然两个小鬼冒了出来，拎住$N，道：好了，你可以走了，要是再敢犯案，哼哼...\n\n"
  @free_self "你眼前一黑...\n\n"

  @doc "LPC `catch_back(me)`：返回 `{vision_template, others_text}`。"
  def catch_back(name), do: {@catch_back_1, vanish_text(name)}

  @doc "LPC `catch_ob(me)`：返回 `{vision_template, others_text}`。"
  def catch_ob(name), do: {@catch_ob_1, vanish_text(name)}

  @doc """
  LPC `free_ob(me)`：返回 `{vision_template, others_text, self_text}`。

  另有释放后到达新房间的视讯 `arrival_text/1`。
  """
  def free_ob(name), do: {@free_1, "两个小鬼和#{name}突然在你面前消失了... 你不禁叹了一口气。\n", @free_self}

  @doc "LPC `free_ob` 尾部：`一阵诡秘的烟雾过后，只见<N>直挺挺的躺在地上。\\n`"
  def arrival_text(name), do: "一阵诡秘的烟雾过后，只见#{name}直挺挺的躺在地上。\n"

  @doc "LPC `if (me->is_ghost()) startroom = \"/d/death/gate\"; else \"/d/city/wumiao\"`"
  def free_startroom(true), do: "death:gate"
  def free_startroom(_), do: "city:wumiao"

  defp vanish_text(name),
    do: @vanish_1 <> "烟雾渐渐的散去... " <> name <> "不见了？！！\n\n"
end
