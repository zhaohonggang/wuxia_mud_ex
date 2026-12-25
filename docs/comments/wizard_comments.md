# wizard 区 .comments.txt 迁移记录

来源文件：`data/world/wizard.comments.txt`
Zone：`wizard`

迁移说明：该文件共 6 个 LPC 源文件块（5 个 is_chat_room + 1 个 valid_leave），全部已在 ex 中实现（其中 is_chat_room 为补齐缺口后实现），故注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1~5：is_chat_room（bug_room / develop_room / guest_room / player_room / wenxuan）

- **LPC 源文件**：
  - `C:/files/git/mud/d/wizard/bug_room.c`
  - `C:/files/git/mud/d/wizard/develop_room.c`
  - `C:/files/git/mud/d/wizard/guest_room.c`
  - `C:/files/git/mud/d/wizard/player_room.c`
  - `C:/files/git/mud/d/wizard/wenxuan.c`
  - 各文件均含 `int is_chat_room() { return 1; }`（对应 LPC `/inherit/room/chatroom`）

- **原注释内容**：`UNHANDLED FUNCTION: is_chat_room`

- **ex 实现位置**：
  - `lib/kantele/world/room.ex` 第 388-391 行：`snapshot/1` 的 `attrs` 中 `"chat_room" => "chat_room" in flags`，即 ex 以房间 flag `"chat_room"` 实现 `is_chat_room()`。
  - 消费端：`lib/kantele/world/story/gift.ex`（剧情赠礼跳过聊天室玩家）、`lib/kantele/character/age.ex`。
  - **缺口补齐**：`data/world/wizard.ucl` 中 5 个房间原无 `flags`，现已补齐：
    - `rooms "bug_room"`（第 8 行起）：`flags = ["chat_room"]`
    - `rooms "develop_room"`（第 24 行起）：`flags = ["chat_room"]`
    - `rooms "guest_room"`（第 40 行起）：`flags = ["chat_room"]`
    - `rooms "player_room"`（第 122 行起）：`flags = ["chat_room"]`
    - `rooms "wenxuan"`（第 138 行起）：`flags = ["chat_room"]`

判定：`is_chat_room` 已通过 flag 机制完整实现，缺口已补齐。

---

## 块 6：valid_leave（noname_room）

- **LPC 源文件**：`C:/files/git/mud/d/wizard/noname_room.c`
- **原注释内容**：`if (dir == "west" && ! wizardp(me))` —— `valid_leave` 条件分支：向西且非巫师时拦截并提示“只有巫师才能进去！”
- **ex 实现位置**：
  - `data/world/wizard.ucl` 第 103-110 行：`rooms "noname_room"` 块内 `valid_leave = [{ condition = "dir == 'west' && ! wizardp(me)", direction = "west", message = "只有巫师才能进去！" }]`
  - `lib/kantele/world/room.ex` 第 299 行 `valid_leave/4` 默认放行；第 1518 起 `check_exit_vetoes/5` 按方向求值条件并拦截。
  - `config/config.exs` 第 26 行：`enforce_exit_vetoes = true`，故该拦截已生效。

判定：`valid_leave` 已完整实现并生效。

---

合计：6 个块全部实现，`wizard.comments.txt` 已清空。
