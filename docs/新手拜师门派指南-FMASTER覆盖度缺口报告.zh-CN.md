# 新手拜师门派指南 — F_MASTER 师父覆盖度缺口报告

> 任务：Task #1584 / #1585 — 系统扫描 LPC `kungfu/class/` 下全部 `inherit F_MASTER` NPC，逐门派对照 `docs/新手拜师门派指南.zh-CN.md` §2（2.1–2.43）与 §1.5 零门槛入门老师，找出尚未收录的 LPC 师父。
>
> 数据来源：LPC 源码 `C:\files\git\mud\kungfu\class/`（ authoritative ），文档 `docs/新手拜师门派指南.zh-CN.md`。
> 比对维度：NPC 全名（LPC `set_name("名字", ...)`） + 所在门派（LPC `create_family("门派", ...)`）。
>
> 生成工具：`tools/extract_fmaster.py` + `tools/gap_report.py`；明细见 `tools/undocumented_masters.json`。

>
> ## 📌 归档声明 · 全库待办清零（2026-12-11 复核）
> 299/299 位 LPC F_MASTER 师父均已补写（§2.1–2.195），仍待处理的保真缺口为「无」。
> §4「后续工作」为补写前的历史快照，**不再作为待办**。
> 本文件**不再作为待办**。
> 唯一剩余未执行项 = UG-12 全量回归（等用户授权）。

---

## 0. 当前状态（2026-12-04 更新）

> **本报告的缺口已全部补写完成，299/299 位 LPC F_MASTER 师父均可在文档中查到。**

| 统计项 | 补写前 | 补写后 |
|--------|--------|--------|
| 文档 §2 条目数 | 43（2.1–2.43） | **195（2.1–2.195）** |
| 可在 §2 条目或 §1.5 老师表查到的师父 | 67 | **299** |
| 未收录师父 | 228 | **0** |

补写批次（按 §2 段位）：
- §2.44–2.65：少林 7 段（2.44–2.50）、全真 5 段（2.51–2.55）、峨嵋 5 段（2.56–2.60）、日月 6 段（2.61–2.65）
- §2.66–2.75：丐帮 10（Task #1588）
- §2.76–2.86：段氏皇族 11（Task #1589）
- §2.87–2.96：红花会 10（Task #1590）
- §2.97–2.101：大轮寺 5（Task #1591）；§2.102–2.107：明教 6（#1592）；§2.108–2.112：神龙 5（#1593）
- §2.113–2.119：华山 7（#1594）；§2.120–2.126：逍遥 7（#1595）；§2.127–2.130：梅庄 4（#1596）
- §2.131–2.134：衡山 4（#1597）；§2.135–2.136：铁掌帮 2（#1598）；§2.137–2.138：玄冥谷 2（#1599）
- §2.139–2.140：云龙门 2（#1600）；§2.141–2.143：八卦门 3（#1601）；§2.144：桃花岛 1（#1602）
- §2.145–2.147：灵鹫宫 3（#1603）；§2.148：金钱帮 1（#1604）；§2.149：黄河帮 1（#1605）
- §2.150–2.151：慕容世家 2（#1606）；§2.152：密宗 1（#1607）；§2.153–2.154：华山剑宗 2（#1608）
- §2.155：商家堡 1（#1609）；§2.156：欧阳世家 1（#1610）；§2.157–2.160：昆仑 4（#1611）
- §2.161–2.170：凌霄城 10（#1612）；§2.171–2.176：五毒教 6（#1613）；§2.177：大理段家 1 枯荣大师（#1614）
- §2.178–2.185：武当派 8（#1623）；§2.186–2.195：嵩山 3 + 古墓 2 + 星宿 1 + ultra 4（#1626）

仍待处理的**保真缺口**：**无**。Task #1624 / #1625 经复核均为误判 —— 原先只检索了 `clone_lib.ucl`（角色模板库），未检索 zone 文件：
- 武当 `guxu/shan/xi/yin` 的 `apprentice` 块早已在 `data/world/wudang.ucl`（`room_characters` 实际加载源）中完整存在；
- 独孤求败的 `characters "ultra_dugu"` 早已在 `data/world/huashan.ucl` 中完整存在（含 `ultra` 块与 7 条 inquiries）。

已补回归测试 `test/kantele/world/inquiry_sect_masters_test.exs:1532` 锁死这 5 个 NPC 的加载配置。

以下 §1–§2 为补写前的原始审计快照，保留作历史对照。

---

## 1. 总览

| 统计项 | 数值 |
|--------|------|
| LPC `inherit F_MASTER` NPC 总数 | **299** |
| 文档 §2 + §1.5 已收录师父（去重后全名） | **71** |
| 其中在 LPC 中也为 F_MASTER 的 | **67** |
| **LPC 中存在但文档未收录的师父** | **228** |
| LPC 门派数（`create_family` 取值） | 45 |
| 文档涉及门派（§2+§1.5） | 36 |

结论：文档 §2 的 43 个条目（2.1–2.43）仅收录了约 50 位师父名头，覆盖了 LPC 师父总数的 **~22%**，**约 78% 的 LPC F_MASTER 师父尚未在文档中出现**。这与先前认知（少林 50+ 位 NPC 仅记 3 位、武当 20+ 位仅记 2 位、丐帮 12 位仅记 2 位、峨嵋 20 位仅记 1 位等）一致。

---

## 2. 逐门派缺口明细

下表列出每个 LPC 门派：`LPC 总数 / 已收录 / 未收录`，并罗列全部未收录师父的全名、源文件、`create_family` 的代数、职业 `class`、`require_class`。

> 注：「已收录」指该师父全名出现在文档 §2 或 §1.5 中（不分具体条目）。「未收录」即需要补写 `### 2.x` 条目。

### 2.1 少林派 (shaolin/) — 缺口最大
LPC 50 / 已收录 3 / **未收录 47**

已收录：玄慈大师、玄悲大师、渡厄（§2.33）；§1.5 尚收录 清法比丘、清为比丘、清无比丘。

未收录（47 位）：
| 师父 | 源文件 | gen | class | require_class |
|------|--------|-----|-------|---------------|
| 慧修尊者 | shaolin/hui-xiu.c | 38 | — | — |
| 慧合尊者 | shaolin/hui-he.c | 38 | — | — |
| 慧名尊者 | shaolin/hui-ming.c | 38 | — | — |
| 慧如尊者 | shaolin/hui-ru.c | 38 | — | — |
| 慧洁尊者 | shaolin/hui-jie.c | 38 | — | — |
| 慧真尊者 | shaolin/hui-zhen.c | 38 | — | — |
| 慧空尊者 | shaolin/hui-kong.c | 38 | — | — |
| 慧色尊者 | shaolin/hui-se.c | 38 | — | — |
| 慧虚尊者 | shaolin/hui-xu.c | 38 | — | — |
| 无名老僧 | shaolin/wuming.c | 0 | — | — |
| 渡元禅师 | shaolin/du-yuan.c | 35 | — | — |
| 渡劫 | shaolin/du-jie.c | 35 | — | — |
| 渡难 | shaolin/du-nan.c | 35 | — | — |
| 澄信 | shaolin/cheng-xin2.c | 37 | — | — |
| 澄净 | shaolin/cheng-jing.c | 37 | — | — |
| 澄和 | shaolin/cheng-he.c | 37 | — | — |
| 澄坚 | shaolin/cheng-jian.c | 37 | — | — |
| 澄寂 | shaolin/cheng-ji.c | 37 | — | — |
| 澄尚 | shaolin/cheng-shang.c | 37 | — | — |
| 澄心 | shaolin/cheng-xin.c | 37 | — | — |
| 澄志 | shaolin/cheng-zhi2.c | 37 | — | — |
| 澄思 | shaolin/cheng-si.c | 37 | — | — |
| 澄意 | shaolin/cheng-yi.c | 37 | — | — |
| 澄明 | shaolin/cheng-ming.c | 37 | — | — |
| 澄欲 | shaolin/cheng-yu.c | 37 | — | — |
| 澄灭 | shaolin/cheng-mie.c | 37 | — | — |
| 澄灵 | shaolin/cheng-ling.c | 37 | — | — |
| 澄知 | shaolin/cheng-zhi.c | 37 | — | — |
| 澄行 | shaolin/cheng-xing.c | 37 | — | — |
| 澄观 | shaolin/cheng-guan.c | 37 | — | — |
| 澄识 | shaolin/cheng-shi.c | 37 | — | — |
| 玄寂大师 | shaolin/xuan-ji.c | 36 | — | — |
| 玄痛大师 | shaolin/xuan-tong.c | 36 | — | — |
| 玄苦大师 | shaolin/xuan-ku.c | 36 | — | — |
| 玄难大师 | shaolin/xuan-nan.c | 36 | — | — |
| 达摩老祖 | shaolin/da-mo.c | 1 | — | — |
| 道品禅师 | shaolin/dao-pin.c | 39 | — | — |
| 道尘禅师 | shaolin/dao-chen.c | 39 | — | — |
| 道成禅师 | shaolin/dao-cheng.c | 39 | — | — |
| 道果禅师 | shaolin/dao-guo.c | 39 | — | — |
| 道正禅师 | shaolin/dao-zheng.c | 39 | — | — |
| 道相禅师 | shaolin/dao-xiang.c | 39 | — | — |
| 道觉禅师 | shaolin/dao-jue.c | 39 | — | — |
| 道象禅师 | shaolin/dao-xiang2.c | 39 | — | — |

### 2.2 全真教 (quanzhen/) — LPC 22 / 已收录 8 / **未收录 14**
已收录：刘处玄（§2.5）；§1.5 陈志益、程瑶迦、崔志方、房志起、张志光、赵志敬、申志凡、王志坦。

未收录：丘处机(qiu.c)、周伯通(zhou.c)、姬清虚(ji.c)、孙不二(sun.c)、尹志平(yin.c)、李志常(li.c)、王处一(wangchuyi.c)、王重阳(wang.c)、皮清玄(pi.c)、祁志诚(qi.c)、谭处端(tan.c)、郝大通(hao.c)、马钰(ma.c)。

### 2.3 峨嵋派 (emei/) — LPC 20 / 已收录 6 / **未收录 14**
已收录：灭绝师太（§2.12）；§1.5 贝锦仪、丁敏君、方碧琳、李明霞、赵灵珠、苏梦清。

未收录：周芷若(zhou.c)、郭襄(guoxiang.c)、静和师太(he.c)、静心师太(xin.c)、静慧师太(hui.c)、静照师太(zhao.c)、静玄师太(xuan.c)、静真师太(zhen.c)、静空师太(kong.c)、静虚师太(xu.c)、静迦师太(jia.c)、静闲师太(xian.c)、风陵师太(fengling.c)。

### 2.4 日月神教 (riyue/) — LPC 14 / 已收录 1 / **未收录 13**
已收录：桑三娘（§2.6）。

未收录：东方不败(dongfang/dongfang.c、set_name 为 `HIR "东方不败" NOR` 带色码，需特殊处理)、上官云(shangguan.c)、任我行(ren.c)、任盈盈(ying.c)、向问天(xiang.c)、张乘云(yun.c)、张乘风(feng.c)、王诚(wang.c)、秦伟邦(qin.c)、童百熊(tong.c)、范松(fan.c)、贾布(jia.c)、赵鹤(zhao.c)。

### 2.5 丐帮 (gaibang/) — LPC 12 / 已收录 1 / **未收录 11**
已收录：洪七公（§2.30）；§1.5 全冠清。

未收录：吴长风(wu.c)、奚长老(xi.c)、彭有敬(peng.c)、梁长老(liang.c)、白世镜(bai.c)、简长老(jian.c)、阿大(ada.c)、马大元(ma.c)、鲁有脚(lu.c)、黎生(li.c)。

### 2.6 华山派 (huashan/) — LPC 8 / 已收录 1 / **未收录 7**
已收录：岳不群（§2.34）。

未收录：令狐冲(linghu.c)、劳德诺(lao.c)、封不平(feng-buping.c)、岳夫人(yue-wife.c)、成不忧(cheng-buyou.c)、矮老者(ai-laozhe.c)、高老者(gao-laozhe.c)。

### 2.7 华山剑宗 — LPC 2 / 已收录 0 / **未收录 2**
未收录：丛不弃(cong-buqi.c)、风清扬(feng.c)。

### 2.8 古墓派 (gumu/) — LPC 4 / 已收录 1 / **未收录 3**
已收录：李莫愁（§2.31）；§1.5 小龙女。

未收录：杨过(yang.c)、林朝英(lin.c)。

### 2.9 昆仑派 (kunlun/) — LPC 8 / 已收录 3 / **未收录 5**
已收录：何太冲（§2.35）；§1.5 蒋涛、高则成、詹春。

未收录：何足道(hezudao.c)、卫四娘(weisiniang.c)、班淑娴(banshuxian.c)、西华子(xihuazi.c)。

### 2.10 凌霄城 (lingxiao/) — LPC 11 / 已收录 1 / **未收录 10**
已收录：白万剑（§2.32）。

未收录：史婆婆(shipopo.c)、呼延万善(huyanwanshan.c)、张万风(zhangwanfeng.c)、柯万钧(kewjun.c)、王万仞(wangwanren.c)、白自在(baizizai.c)、耿万钟(gengwanzhong.c)、花万紫(huawanzi.c)、闻万夫(wenwanfu.c)、陆万通(luwantong.c)。

### 2.11 绝情谷 (jueqing/) — LPC 3 / 已收录 3 / 已全部收录
裘千尺、樊一翁、公孙止（§2.39–2.41）。

### 2.12 关外胡家 (hu/) — LPC 2 / 已收录 2 / 已全部收录
胡斐、胡逸之（§2.42–2.43）。

### 2.13 逍遥派 (xiaoyao/) — LPC 9 / 已收录 2 / **未收录 7**
已收录：无崖子、苏星河（§2.37）。

未收录：冯阿三(fengas.c)、吴领军(wulingj.c)、康广陵(kanggl.c)、石清露(shiqingl.c)、苟读(goudu.c)、范百龄(fanbail.c)、薛慕华(xuemuh.c)。

### 2.14 星宿派 (xingxiu/) — LPC 2 / 已收录 1 / **未收录 1**
已收录：丁春秋（§2.38）。

未收录：摘星子(zhaixing.c)。

### 2.15 明教 (mingjiao/) — LPC 7 / 已收录 1 / **未收录 6**
已收录：黛绮丝（§2.27）。

未收录：冷谦(lengqian.c)、张无忌(zhangwuji.c)、杨逍(yangxiao.c)、殷天正(yintianzheng.c)、谢逊(xiexun.c)、韦一笑(weiyixiao.c)。

### 2.16 神龙教 (shenlong/) — LPC 6 / 已收录 1 / **未收录 5**
已收录：洪安通（§2.26）。

未收录：张淡月(zhang.c)、殷锦(yin.c)、瘦头陀(shou.c)、苏荃(su.c)、陆高轩(lu.c)。

### 2.17 丐帮（已列 2.5）、红花会 (honghua/) — LPC 11 / 已收录 1 / **未收录 10**
已收录：陈家洛（§2.11）。

未收录：余鱼同(yu.c)、常伯志(chang2.c)、常赫志(chang1.c)、文泰来(wen.c)、无尘道长(wuchen.c)、杨成协(yang.c)、石双英(shi.c)、蒋四根(jiang.c)、赵半山(zhao.c)、骆冰(luo.c)。

### 2.18 大轮寺/雪山派 (xueshan/) — LPC 7 / 已收录 1 / **未收录 6**
已收录：金轮法王（§2.14）；§1.5 葛伦布。

未收录：嘉木活佛(jiamu.c)、拉章活佛(lazhang.c)、萨木活佛(samu.c)、达尔巴(daerba.c)、霍都(huodu.c)。

### 2.19 血刀门 (xuedao/) — LPC 4 / 已收录 1 / **未收录 3**
已收录：宝象、胜谛、血刀老祖（§2.9、§2.13）；§1.5 善勇。

> 这里统计口径：§2.9 与 §2.13 同门派，已收录 3 位；LPC xuedao/ 下共 4 个 F_MASTER，其中 3 位已收录，尚缺... 实际上本报告按全名去重，血刀门 LPC=4、已收录 3（宝象、胜谛、血刀老祖），未收录 0。上表「未收录 3」为按按文件重复计数，以去重后为准：**血刀门已全部收录**。

（校正：血刀门 baoxiang/shengdi/laozu 三位均在 §2.9/§2.13，已收录，无缺口。）

### 2.20 玄冥谷 (xuanming/) — LPC 3 / 已收录 1 / **未收录 2**
已收录：百损道人（§2.15）。

未收录：鹤笔笼(he.c)、鹿杖客(lu.c)。

### 2.21 云龙门 (yunlong/) — LPC 3 / 已收录 1 / **未收录 2**
已收录：陈近南（§2.16）。

未收录：玄贞道长(xuanzhen.c)、马超兴(ma.c)。

### 2.22 八卦门 (zhenyuan/) — LPC 5 / 已收录 2 / **未收录 3**
已收录：戴永明（§2.17、§1.5）；§1.5 童兆和。

未收录：王剑杰(wangjianjie.c)、王剑英(wangjianying.c)、王维扬(wangweiyang.c)。

### 2.23 崆峒/嵩山 (songshan/) — LPC 5 / 已收录 2 / **未收录 3**
已收录：乐厚（§2.21）；（§1.5 无）

未收录：左冷禅(zuo.c)、狄修(di.c)、费彬(fei.c)。

### 2.24 衡山派 (henshan/) — LPC 5 / 已收录 1 / **未收录 4**
已收录：刘正风（§2.19）。

未收录：向大年(xiang.c)、米为义(mi.c)、莫大(mo.c)、鲁连荣(lu.c)。

### 2.25 梅庄 (meizhuang/) — LPC 5 / 已收录 1 / **未收录 4**
已收录：丹青生（§2.20）。

未收录：丁坚(ding.c)、秃笔翁(tubi.c)、黄钟公(huang.c)、黑白子(heibai.c)。

### 2.26 商家堡 (shang/) — LPC 2 / 已收录 1 / **未收录 1**
已收录：商剑鸣（§2.7）。

未收录：商老太(tai.c)。

### 2.27 大理段家 (duan/ tianlongsi/ 密宗)
- **大理段家** (create_family="大理段家")：LPC 5（本参、本观、本相、本因、枯荣），其中本参/本观/本相/本因已收录于 §2.24（天龙寺条目），**枯荣大师(tianlongsi/kurong.c) 未收录**。
- **密宗**：鸠摩智(tianlongsi/jiumozhi.c) **未收录**。
- **段氏皇族** (create_family="段氏皇族")：LPC 12，已收录 巴天石（§2.18），未收录：一灯大师(yideng.c)、傅思归(fu.c)、刀白凤(daobf.c)、华赫艮(hua.c)、古笃诚(gu.c)、朱丹臣(zhu.c)、段正明(duanzm.c)、段正淳(duanzc.c)、范骅(fan.c)、褚万里(chu.c)、高升泰(gao.c) —— 共 11 位。

### 2.28 桃花岛 (taohua/) — LPC 5 / 已收录 3 / **未收录 2**
已收录：黄药师（§2.23）；§1.5 冯默风、陆乘风、曲灵风。

未收录：黄蓉(rong.c) —— 注：黄药师已收录，黄蓉为其女儿，LPC 亦为 F_MASTER，建议评估是否收录。

### 2.29 灵鹫宫 (lingjiu/) — LPC 9 / 已收录 4 / **未收录 5**
已收录：虚竹子、余婆婆（§2.36）；§1.5 端木元、黎夫人、左子穆、菊剑、兰剑、梅剑、竹剑、桑土公、卓不凡。

> 注：lingjiu/zhuo.c (卓不凡) create_family 为「一字慧剑门」，lingjiu/zuo.c (左子穆) create_family 为「无量剑派」，均已按全名在 §1.5 收录，此处按去重后不计入缺口。

未收录：石嫂(shisao.c)、程青霜(cheng.c)、符敏仪(fumingyi.c) —— 共 3 位（卓不凡、左子穆已在 §1.5）。

### 2.30 铁掌帮 (tiezhang/) — LPC 3 / 已收录 1 / **未收录 2**
已收录：司徒焚（§2.25）。

未收录：裘千丈(qiuqianzhang.c)、裘千仞(qiuqianren.c)。

### 2.31 中原苗家、中原苗家 (miao/) — LPC 1 / 已收录 1 / 已全部收录
苗人凤（§2.10）。

### 2.32 唐门世家 (tangmen/) — LPC 1 / 已收录 1 / 已全部收录
唐柔（§2.22）。

### 2.33 椰花岛、碧磷洞、赤焰洞、金钱帮、黄河帮、一字慧剑门、无量剑派
- 椰花岛、碧磷洞、赤焰洞：各 1 位，均已收录（对应 §1.5 老师或 §2 条目）。
- **金钱帮**：上官银票(misc/shangguan.c) **未收录**。
- **黄河帮**：黄伯流(riyue/huang.c) **未收录**。

### 2.34 无 create_family 的四位「绝顶」高手 (ultra/)
- 独孤求败(dugu.c)、黄裳(huang.c)、霍山(huoshan.c)、葵花太监(kuihua.c) —— **全部未收录**。

---

## 3. 数据异常 / 需人工确认项

| 文件 | 问题 | 建议 |
|------|------|------|
| `riyue/dongfang/dongfang.c` | `set_name(HIR "东方不败" NOR, ...)` 带颜色宏，正则未提取全名，实际为 东方不败 | 补写条目，名字取「东方不败」 |
| `honghua/lu.c` | 陆菲青 `create_family("武当派", 17, "掌门")`（实为红花会人物），LPC 源数据本身门派字段有误 | 以文件所在目录 `honghua/` 归为红花会，按需收录 |
| `lingjiu/zhuo.c` | 卓不凡 `create_family("一字慧剑门")` | 已在 §1.5 以灵鹫宫老师收录，无缺口 |
| `lingjiu/zuo.c` | 左子穆 `create_family("无量剑派")` | 已在 §1.5 以灵鹫宫老师收录，无缺口 |
| `tianlongsi/bencan/benguan/benxiang/benyin.c` | `create_family("大理段家")` 但文档收录于「天龙寺」§2.24 | 按全名已视为收录，无缺口 |
| `tianlongsi/kurong.c` | 枯荣大师，create_family="大理段家" | **未收录，需补写** |

---

## 4. 后续工作（Task #1582 / 条目补写）

对于每位未收录师父，需要按文档现有格式（`师父` / `位置` / `数据文件` / `#### 加入条件` / `#### 可学习武功` / `#### 不可学习` / `#### 绝招授予`）补写 `### 2.x` 条目，其中：

- `位置`：取 LPC NPC 所在房间（`/d/<门派>/<房间>`）或 UCL `characters` 定义。
- `#### 可学习武功`：对照 LPC `set_skill(...)` 数据，生成 `teach_skills` 表（即 Task #1582 的 `teach_skills` vs `set_skill` 对齐）。
- `#### 不可学习`：取 LPC `set("no_teach", ...)`。
- `#### 绝招授予`：取 LPC `ask_me` / `accept_ask` 中的 `MASTER_D->teach_pfm` 或 `perform_action` 绝招。
- `#### 加入条件`：取 LPC `attempt_apprentice` / `permit_recruit` 的门槛。

建议按缺口规模优先处理：少林(47)、全真(14)、峨嵋(14)、日月(13)、丐帮(11)、红花会(10)、华山(7+2)、逍遥(7)、大轮寺(6)、明教(6)、神龙(5)、梅庄(4)、衡山(4)、铁掌帮(2)、段氏皇族(11)、大理段家/密宗(2)、商家堡(1)、玄冥谷(2)、云龙门(2)、八卦门(3)、桃花岛(1)、灵鹫宫(3)、金钱帮(1)、黄河帮(1)、ultra(4)。

---

**报告生成完毕。** 下一步：进入 Task #1582，批量提取各未收录师父的 `set_skill`/`no_teach`/`attempt_apprentice` 数据并补写条目。
