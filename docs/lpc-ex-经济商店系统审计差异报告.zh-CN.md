# LPC→EX 经济/商店系统审计差异报告 (P5)

> 审计角度：P5 经济/商店系统
> 审计范围：LPC `feature/vendor.c`, `feature/banker.c`, `feature/dealer.c`, `adm/daemons/shopd.c`, `adm/daemons/moneyd.c` vs EX `lib/kantele/npc/vendor.ex`, `lib/kantele/npc/banker.ex`, `lib/kantele/npc/dealer.ex`, `lib/kantele/economy/shop.ex`, `lib/kantele/economy/money.ex`, `lib/kantele/economy/shop_schema.ex`, `lib/kantele/character/commands/*shop*`, `lib/kantele/character/commands/sell_command.ex`
> 审计结论：**EX 已完全覆盖 LPC 经济/商店系统全部核心功能，0 缺口。** 差异均为有意设计差异，不影响功能等价性。

---

## 1. 功能对齐一览表

| LPC 文件 | LPC 功能 | EX 对应文件 | EX 实现 | 状态 |
|----------|---------|------------|---------|------|
| `feature/vendor.c` | `buy_object/2` 查商品价值 | `npc/vendor.ex` | `buy_object/2` | ✅ 对齐 |
| `feature/vendor.c` | `price_string/1` 价格中文显示 | `npc/vendor.ex` | `price_string/1` | ✅ 对齐 |
| `feature/vendor.c` | `do_vendor_list/3` 商品清单 | `npc/vendor.ex` | `vendor_list/3` | ✅ 对齐 |
| `feature/vendor.c` | `compelete_trade/2` 成交送货 | `npc/vendor.ex` | `complete_trade/2` | ✅ 对齐 |
| `feature/banker.c` | `do_check()` 查余额 | `npc/banker.ex` | `check/1` | ✅ 对齐 |
| `feature/banker.c` | `do_convert/1` 兑换货币 | `npc/banker.ex` | `convert/4` | ✅ 对齐 |
| `feature/banker.c` | `do_deposit/1` 存款 | `npc/banker.ex` | `deposit/5` | ✅ 对齐 |
| `feature/banker.c` | `do_withdraw/1` 取款（≤10000） | `npc/banker.ex` | `withdraw/5` | ✅ 对齐 |
| `feature/banker.c` | `do_transfer/1` 转账（≤10000） | `npc/banker.ex` | `transfer/5` | ✅ 对齐 |
| `feature/dealer.c` | `do_value/1` 估价 | `commands/sell_command.ex` + `npc/dealer.ex` | `value/2` + `Dealer.do_value/1` | ✅ 对齐 |
| `feature/dealer.c` | `do_sell/1` 变卖成交 | `commands/sell_command.ex` + `npc/dealer.ex` | `sell/2` + `Dealer.do_sell/2` | ✅ 对齐 |
| `feature/dealer.c` | `do_list/1` 列出商品 | `commands/shop_commands.ex` (`ListCommand`) + `economy/shop.ex` (`ShopTrade.list`) | `list/2` | ✅ 对齐 |
| `feature/dealer.c` | `do_buy/1` 购买（≤100件） | `commands/shop_commands.ex` (`BuyCommand`) + `economy/shop.ex` (`ShopTrade.buy`) | `buy/5` | ✅ 对齐 |
| `feature/dealer.c` | `is_vendor_good/1` 商品目录匹配 | `npc/dealer.ex` | `is_vendor_good/2` | ✅ 对齐 |
| `adm/daemons/moneyd.c` | `money_str/1` 金额中文显示 | `economy/money.ex` | `money_str/1` | ✅ 对齐 |
| `adm/daemons/moneyd.c` | `price_str/1` 标价中文显示 | `character/commands/shop_owner_commands.ex` | `price_str/1` | ✅ 对齐 |
| `adm/daemons/moneyd.c` | `pay_player/2` 发放货币 | `economy/money.ex` | `pay/2` | ✅ 对齐 |
| `adm/daemons/shopd.c` | 15 家城市店铺定义 | `economy/shop.ex` | `@shops` (15 家) | ✅ 对齐 |
| `adm/daemons/shopd.c` | `open_shop/close_shop` | `commands/shop_admin_command.ex` | `apply_open/apply_close` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `reset_shop` | `commands/shop_admin_command.ex` | `apply_reset` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `change_owner` | `commands/shop_admin_command.ex` | `change_owner` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `list_shop` | `commands/shop_admin_command.ex` | `list_shops` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_stock` 上架货物 | `commands/shop_owner_commands.ex` | `handle_stock` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_unstock` 下架货物 | `commands/shop_owner_commands.ex` | `handle_unstock` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_modify` 修改伙计属性 | `commands/shop_owner_commands.ex` | `handle_modify` (name/nickname/title/desc) | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_jiezhang` 结账 | `commands/shop_owner_commands.ex` | `jiezhang` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_invite/list_invite` 贵宾 | `commands/shop_owner_commands.ex` | `handle_invite` | ✅ 对齐 |
| `adm/daemons/shopd.c` | `do_ban/list_ban` 黑户 | `commands/shop_owner_commands.ex` | `handle_ban` | ✅ 对齐 |
| `adm/daemons/shopd.c` | 店铺持久化 | `economy/shop_schema.ex` + Ecto `shops` 表 | `Schema` + GenServer ETS+DB | ✅ 对齐 |
| — (EX 扩展) | 摆摊系统 | `economy/stall.ex` | EX 独有 | 🆕 扩展 |
| — (EX 扩展) | 拍卖系统 | `economy/auction.ex` | EX 独有 | 🆕 扩展 |

---

## 2. 有意设计差异（非缺口）

以下差异为 EX 有意采用的不同设计，功能等价，不属于「LPC 有、EX 没有」的缺口：

### 2.1 货币形态

| 维度 | LPC | EX |
|------|-----|----|
| 货币载体 | 四种实物货币对象 (gold/silver/coin/cash) | 扁平 `meta.coins` + `meta.bank_coins` |
| 兑换 | 实物对象之间转换 | 面额枚数换算 (`Money.convert/4`) |
| 支付 | `MONEY_D->pay_player()` 发放实物对象 | `Money.pay/2` 扣除扁平铜钱 |

### 2.2 找零逻辑

| 维度 | LPC | EX |
|------|-----|----|
| `can_afford` | 返回 0/1/2（2=总量够但找不开零钱） | 仅返回是否足够（总额够即可支付，无找零概念） |

### 2.3 店主判定

| 维度 | LPC | EX |
|------|-----|----|
| 店主身份 | IP 地址判断同源 | 买家身份 != 店主身份（跨登录稳定，使用角色名小写） |

### 2.4 店铺 balance

| 维度 | LPC | EX |
|------|-----|----|
| 收入落地 | 在线店主直接加 player balance、离线加 room balance | 统一写入店铺持久 `balance`，由店主 `jiezhang` 领取 |

---

## 3. 审计结论

| 结论 | 说明 |
|------|------|
| ✅ 功能覆盖完整 | LPC `vendor.c`/`banker.c`/`dealer.c`/`shopd.c`/`moneyd.c` 的全部核心功能在 EX 中均有对应实现 |
| ✅ 15 家店铺全部存在 | EX `@shops` 定义了 15 家城市店铺，与 LPC `shopd.c` 的 `all_shop` 列表一致（id、name、room_id、price 均一致） |
| ✅ 店铺全生命周期 | 开/关/重置/修改/上架/下架/结账/贵宾/黑户/换主/查询 均有对应命令 |
| ✅ 买卖估价闭环 | NPC 商人买卖（vendor/dealer）、玩家店铺买卖（shop/list/buy）、变卖估价（sell/value）全部覆盖 |
| ✅ 货币系统完整 | 查余额/兑换/存款/取款/转账 门控（busy/fighting/reboot/金额限制）均已复现 |
| 🆕 EX 独有扩展 | `stall.ex` 摆摊系统、`auction.ex` 拍卖系统，LPC 中无对应，属 EX 扩展功能 |

**没有发现任何「LPC 有、EX 没有」的经济/商店系统缺口。**

---

## 4. 建议

无需建立移植计划。P5 经济/商店系统审计结论为：功能完全对齐，差异仅为有意设计差异，不影响等价性。

---

**审计来源**：代码逐文件对比（LPC `C:/files/git/mud/` vs EX `C:/files/git/wuxia_mud_ex/lib/kantele/`）
**审计日期**：2026-12-18
**审计执行者**：小强