defmodule Kantele.World.ItemActions.XiyuShedan do
  @moduledoc """
  毒蛇胆 `do_eat`（`d/xiyu/obj/shedan.c`）：

  ```c
  void init() { add_action("do_eat", "eat"); }
  int do_eat(string arg)
  {
      if (!id(arg)) return notify_fail("你要吃什么？\\n");
      return notify_fail("你找死啊。\\n");
  }
  ```

  任何匹配 `shedan` 的吃法都回「你找死啊。」并拒绝；id 不匹配返回
  `:not_handled`（LPC `notify_fail` 返回 0）。
  """

  use Kantele.World.ItemAction

  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @poison "你找死啊。\n"

  @impl true
  def run(conn, %{trailing: arg, item: item}) do
    arg = String.trim(arg || "")

    if arg == "" or not Item.matches?(item, arg) do
      :not_handled
    else
      Helpers.render_to_player(conn, @poison)
    end
  end

  def run(_conn, _params), do: :not_handled
end
