### 2.152 密宗 (Mizong Sect) — 鸠摩智 (Jiumozhi)

**师父**：鸠摩智
**位置**：密宗（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "tianlongsi_jiumozhi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/tianlongsi/jiumozhi.c`

#### 加入条件 (`apprentice` 块)

- LPC `tianlongsi/jiumozhi.c` 未定义 `attempt_apprentice` (`attempt_apprentice: null`)，无自定义收徒逻辑，无 min_exp/min_skills/shen/gender 门控。
  UCL `characters "tianlongsi_jiumozhi"` 块：无 `teach` 块、无 `apprentice` 块，有 `inquiries` 块（2 项：焚身、天寰神炎，sect_master_grant）和 `accept` 块（接受六脉神剑谱，授火焰刀）。
  门神：无 `apprentice` 块，无正式收徒门控；鸠摩智不收徒弟，亦不授常规武功。

> 鸠摩智为密宗 gen=1 掌门（class=bonze，男性，绰号「大轮明王」，原雪山寺掌门）。**不收徒**（UCL 无 `apprentice` 块，LPC 未定义 `attempt_apprentice`，无正式拜师流程）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 UCL `inquiries` 块授予：焚身 (`huoyan-dao/fen`, gate_order `lpc_jiumozhi_fen`)、天寰神炎 (`huoyan-dao/yan`, gate_order `lpc_jiumozhi_yan`)。另接受「六脉神剑谱」计数授火焰刀（`accept` 块）。自身武功 21 项（见下表）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功。

#### 鸠摩智 (tianlongsi_jiumozhi) 自身武功 (LPC `tianlongsi/jiumozhi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| xiaowuxiang (小无相功) | 260 |
| mizong-neigong (迷踪内功) | 260 |
| dodge (轻功) | 260 |
| shenkong-xing (身轻如燕) | 260 |
| parry (招架) | 260 |
| unarmed (拳脚) | 260 |
| sword (剑法) | 260 |
| mingwang-jian (明王剑) | 260 |
| hammer (锤法) | 260 |
| dali-chu (无上大力杵) | 260 |
| xiangmo-chu (金刚降魔杵) | 260 |
| lamaism (密宗心法) | 260 |
| literate (读书写字) | 260 |
| strike (掌法) | 600 |
| huoyan-dao (火焰刀) | 260 |
| cuff (拳法) | 260 |
| yujiamu-quan (金刚甲拳) | 260 |
| hand (手法) | 260 |
| dashou-yin (大手印) | 260 |
| martial-cognize (武学修养) | 260 |
| longxiang-gong (龙象般若功) | 260 |
| huoyan-dao (火焰刀) | 10 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `焚身` → `sect_master_grant` 授予 `huoyan-dao/fen`（「焚身」），gate_order `lpc_jiumozhi_fen`，no_family_check=true，min_levels={huoyan_dao:180}，max_shen=-65000，min_gongxian=600/cost_gongxian=600，improve_skills=[strike, huoyan-dao, martial-cognize]，learned="你通晓了焚身的奥妙。"
  2. `天寰神炎` → `sect_master_grant` 授予 `huoyan-dao/yan`（「天寰神炎」），gate_order `lpc_jiumozhi_yan`，no_family_check=true，min_levels={force:220, max_neili:5000, huoyan_dao:220}，level_order=[force, max_neili, huoyan_dao]，max_shen=-120000，min_gongxian=1200/cost_gongxian=1200，improve_skills=[strike, huoyan-dao, martial-cognize]，learned="你学会了「天寰神炎」。"

---
