# F4 迁移计划 — 受保护文件复核（P0 · 严格判据）

> 最近复核：2026-12-06　|　工具：`scripts/perf_acceptance.py`

## 背景

`scripts/protected_performs.txt` 当前共 **728** 条受保护 perform（= `.c` 侧全部 728 个
perform/exert 视图，已无未保护项）。
用**严格判据**（`.ex` 代码内中文文案 vs `.c` 代码内中文文案，**逐条字面一致，不做模糊等价**）复核：

- **PASS = 727**，**FAIL = 1**（MISSING 合计 **1** 条）。
- 唯一 FAIL 是 `beiming_shengong/suck.ex` 的 `.c` 源文件乱码字节，见文末「例外登记」，不修。
- 判据 = `check_one`：`Counter(norm(src)) - Counter(norm(tgt))` 为空才 PASS（MISSING 必须为空；EXTRA 不判错）。

## 复核历史

| 日期 | protected | PASS | FAIL | 说明 |
|---|---|---|---|---|
| 2026-10-14 | 524 | 365 | 159 | 首次复核，逐文件登记在下方「已 PASS / 待复核」清单 |
| 2026-12-06 | 728 | 727 | 1 | Plan A/B/C/E 收尾后全量复核；159 个 FAIL 已全部修复，另补登记 204 个文件 |

### 2026-12-06 本轮修复的遗留 FAIL

- `taiji_jian/zhenwu.ex`：`final()` 两条文案在 `.c` 内是两个独立字符串字面量，
  E 侧原用 `<>` 串成一条 → 改为 `Enum.join([...], "")` 保持字面量分割。
- `tanzhi_shentong/ding.ex`：补移植 `ding_end()` 定时恢复回调（`Combat.Buff` +
  `combat/buff-expire`，同 `pixie_jian/po`）。

## 已 PASS（无需处理）

全部 727 个受保护文件均通过严格判据，不再逐一列举（可用
`python scripts/perf_acceptance.py --all-pending` 反向核查：当前无未保护项）。

## 处理流程（每个文件）

1. 读对应 `.c`（上表末列；注意 `perform/`、`exert/`、`-`/`'` 变体）。
2. **逐条字面一致**修正 `.ex`：
   - 措辞差异（`难以施展`↔`无法施展`、`修为不够`↔`不够娴熟`、`真气不够`↔`真气不足`）**改成与 `.c` 完全一致**；
   - 名字插在字符串中间而被 `.c` 拆成多段时，`.ex` **必须同样拆段**：`"…手中" <> weapon_name <> "，发出…"`；
   - 中文弯引号 `“”‘’` 与直引号按 `.c` 原样保留。
3. `python scripts/perf_acceptance.py <rel>` 须 PASS。
4. `docker exec wuxia_mud_dev-app-1 sh -c "cd /app && mix compile"` 须 EXIT=0。
5. 文件本就在 `protected_performs.txt` 中，无需追加。

## 例外登记（判定为工具误报 / 无需修改）

| 文件 | 理由 | 处理 |
|---|---|---|
| beiming_shengong/suck.ex | .c 源文件第 143 行 `不能吸取对方的丹元！` 后的 `\n` 转义反斜杠已损坏为 U+FFFD + 字面 n（字节 ef bc 81 ef bf bd 6e），工具按字面抽出 `丹元！�n`；照抄会把乱码带进游戏文案，故保留正确转义 `！\n`。 | 保留正确文案，工具该条记为已知例外 |
