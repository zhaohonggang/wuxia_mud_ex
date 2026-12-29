# #68 test `test.comments.txt` 迁移记录

- 源文件：`data/world/test.comments.txt`（3073 行 / 117 块，对应 `test_minimal_world_v2_modified/` 下 LPC 源文件）。
- 区域定性：`test` **不是正式游戏区**。`lib/kantele/world/loader.ex` §48-55 说明：`test.ucl`/`global.ucl` 当年由 `test_minimal_world_v2_modified/` 挑 `.c` 文件跑转换器测试产生，现已移至 `test/fixtures/world/`，**默认不再加载**；`Loader.load()` 不包含 `test` 区；无 `data/world/test.ucl`。
- 结果：全部 117 块均为测试夹具（fixture）内容，无对应 ex 实体，无需在 ex 中实现；`.comments.txt` 清空；无定向测试（非正式区，无游戏行为可覆盖）。

## 处理结论

所有 117 块统一归类为：**无操作 / 不适用（测试夹具区）**

| 说明 | 依据 |
|------|------|
| `test` 非正式游戏区 | `loader.ex`：test.ucl/global.ucl 已搬迁至 `test/fixtures/world/`，默认不加载 |
| 无 `data/world/test.ucl` | `glob data/world/test*.ucl` 无结果 |
| `Loader.load()` 不含 `test` 区 | loader.ex 未按 zone key 加载 test；仅 `load_fixture_world/1` 显式挂载 |
| 117 块均源自 `test_minimal_world_v2_modified/` | 每块 `# Generated from` 路径前缀一致 |
| 无需 ex 实现 | 夹具内容不映射到任何正式区房间/NPC/物品；玩家不可达 |

## 等价覆盖与无操作分类

117 块内出现的 `UNHANDLED FUNCTION` / `COMPLEX IF` / `CONDITIONAL BRANCHES` 均属夹具 LPC 文件（如 `condition/drunk.c`、`npc/xiaoer.c`、`obj/blade.c`、`skill/*.c` 等），对应的 ex 实体不存在，无缺口需补齐。

## 测试

无。`test` 为非正式区，无游戏行为可覆盖，不设定向回归测试。

## 验证

- `mix compile` 受本批零影响（无代码变更）。
- 无 UCL 文件需校验（`test` 无 `data/world/test.ucl`）。
- `Loader.load()` 不受影响（`test` 区不在默认加载列表）。
