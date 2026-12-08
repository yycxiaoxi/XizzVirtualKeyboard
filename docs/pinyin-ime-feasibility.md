# 中文拼音输入法可行性研究

> 日期：2026-12-08  
> 对象：XizzVirtualKeyboard（Qt 5.15 / Qt 6，QML 虚拟键盘 + QPlatformInputContext 插件）  
> 目标板：RK3506 / Cortex-A7 1GHz / 512MB RAM / 4GB eMMC / linuxfb 或 X11 xcb  
> 结论：**可行，推荐 AOSP PinyinIME（Apache 2.0）+ 现有全屏编辑区内的候选条/预编辑。建议先做 edit-mode MVP，再补非 edit-mode 的宿主预编辑。**
>
> **落地状态（2026-12-08）**：已按推荐方案实现并验证：
> `src/ime/pinyin/`（引擎 + 词典 + Qt 包装）、`PinyinBar.qml`（卡片内/键盘顶部候选条）、
> `bridge.pinyin`（enabled/preedit/candidates/select）、`FullScreenEditor` 拼音路由、非 edit-mode 的
> `QInputMethodEvent` 预编辑、`chineseInput` 策略、充电领域词覆盖层；Qt 5.15.2 构建通过，
> 虚拟键/实体键/密码关闭/取消还原/自动策略均已用 QTest 覆盖。详见 README 的“中文拼音输入”。

---

## 1. 结论摘要

1. **技术上没有硬阻塞**。当前键盘已经具备中文输入所需的全部落点：
   - 全屏编辑区（`FullScreenEditor`）自己维护文本、光标、选区，可以直接插入中文；
   - `InputEngine` 已有 `buffer` / `candidates` 雏形，`CandidateBar.qml` 已存在但被 `visible: false` 关闭；
   - 插件是单一 `.so`，可以内嵌 IME 引擎和词典，不需要宿主链接、不需要网络、不需要额外进程。
2. **推荐引擎：AOSP PinyinIME**（Android Open Source Project，Apache License 2.0）。
   - 纯 C++，无 Boost/LevelDB/ICU 等重依赖；源码约 9.4k 行、约 450KB（含头文件）；
   - 系统词典 `dict_pinyin.dat` 约 1.1MB；
   - 本机 spike：加载 1.1ms、单次查询 0.0–0.4ms、进程 RSS 约 4MB（x86_64，含词典）；
   - ARMv7 / ARM64 交叉编译均通过；Cortex-A7 预计首次加载 10–30ms、查询 1–5ms 量级，512MB/4GB 板子完全够用。
3. **不要直接用 Qt VirtualKeyboard 的 Pinyin 插件**：Qt VirtualKeyboard 模块本身是 **GPLv3 / 商业许可**，与本项目 MIT 不兼容；但它的 Pinyin 3rdparty 代码正好就是 AOSP PinyinIME（Apache 2.0），可以只 vendor 这一部分，不要复制 Qt 的 GPL 包装层。
4. **不要用 libpinyin / ibus-pinyin**：GPLv3/GPLv2，数据也是 GPL，不能进入 MIT 库；且目标 linuxfb 环境没有 IBus。
5. **建议范围**：
   - **MVP（约 6–9 人日）**：只做全屏编辑区内的中文拼音输入——候选条、预编辑、中/英切换、领域词覆盖、按 `inputMethodHints` 关闭密码/拉丁/数字字段。覆盖宿主当前所有 QML 输入框。
   - **完整版（约 12–18 人日）**：补非 edit-mode 宿主的 `QInputMethodEvent` 预编辑、按 hints 自动中英文、用户词典/领域词典构建、设备性能与 UI 回归。

---

## 2. 现状与约束

### 2.1 现有输入链路

| 层 | 位置 | 现状 |
|---|---|---|
| 平台输入法插件 | `src/platforminputcontext/virtualkeyboardinputcontext.cpp` | 接管 `QPlatformInputContext`；非 edit 模式用 `QInputMethodEvent` commit 文本 |
| 桥接单例 | `src/bridge/virtualkeyboardbridge.*` | QML 与输入上下文之间的唯一通道；已有剪贴板、焦点、外接键盘捕获 |
| QML 键盘 | `XizzVirtualKeyboard/XizzVirtualKeyboard.qml` | 三套布局；`commitKey()` 在 editMode 下转给 `editor.insert()` |
| 输入引擎 | `XizzVirtualKeyboard/InputEngine.qml` | 只有 `buffer` / 假候选词，没有拼音状态机 |
| 候选条 | `XizzVirtualKeyboard/CandidateBar.qml` | 36px 白色候选行，当前 `visible: false` |
| 全屏编辑区 | `XizzVirtualKeyboard/components/FullScreenEditor.qml` | 自绘光标/选区，`insert/backspace/remove` 增量编辑；外接键盘已接入 |
| 宿主 | `ChargingPileTcuProject/apps/tcuapp2` | 全 QML TextField/TextArea；登录账号 `ImhLatinOnly`、密码 `ImhHiddenText`；分类名称/描述、参数名称/描述/单位、回滚原因、平台显示名称等中文字段存在 |

### 2.2 为什么现在能加

- 全屏编辑区是“自己实现的小编辑器”，不依赖宿主 TextInput 的原生预编辑，因此中文候选/上屏可以完全在 QML + 插件内完成。
- 候选条组件已经存在，只是被隐藏；键盘高度、宿主避让高度已有 `panelHeight` 回传机制。
- 外接键盘捕获已由 bridge 事件过滤器实现；中文输入法不会破坏这条链路。
- 目标板资源：512MB RAM / 4GB eMMC；PinyinIME 的 4MB 级内存和 1.1MB 词典没有压力。

### 2.3 约束

- **不能联网**：不能依赖云拼音、在线词库、在线更新。
- **不能引入 GPL**：项目 MIT；Qt VK / libpinyin 不可直接链接。
- **不能要求宿主改代码才能用**：至少 MVP 不改宿主；需要“默认中文”时再让宿主补 `ImhLatinOnly` / `ImhPreferLatin` 等 hints。
- **纯键面设计**：之前已移除顶部预览条；中文候选条应尽量放在全屏编辑区卡片内，不要重新加回常驻的“输入预览条”。
- **密码/账号安全**：`ImhHiddenText`、`ImhLatinOnly` 必须完全关闭拼音，不缓存、不写用户词典。
- **性能**：软件渲染、Cortex-A7；候选查询必须在按键事件内完成，不能卡 UI。

---

## 3. 候选方案对比

| 方案 | 许可证 | 体积/内存 | 候选质量 | 集成工作量 | 结论 |
|---|---|---|---|---|---|
| **AOSP PinyinIME** | Apache 2.0 | 源码 300KB + 词典 1.1MB；RSS ~4MB | 中等（2014 词库，常用词好，长句/新词弱） | **6–9 人日 MVP** | **推荐** |
| Qt VirtualKeyboard Pinyin | Qt VK 模块 GPLv3/商业；3rdparty PinyinIME 为 Apache | 模块大、依赖多 | 好 | 2–4 人日但**许可证不合规** | 拒绝 |
| libpinyin | GPLv3（数据 GPL） | 中等 | 好 | 中 | 拒绝（GPL） |
| Rime / librime | BSD-3（数据需单独确认） | 数 MB，Boost/LevelDB/OpenCC，冷启动重 | 很好 | 3–4 周 | 质量优先时的备选，当前过重 |
| 自研 QML/JS + 开放词表 | 词表许可证需逐项确认（MIT/CC0/Unicode） | 可做小（200–500KB） | 取决于词表和排序，长句弱 | 5–10 人日基础版 | 轻量备选；不推荐作为首选 |
| 系统 IBus/fcitx | 系统组件 | 需安装守护进程/包 | 好 | 大，且 linuxfb 没有 IBus | 拒绝 |
| 云端拼音 | 服务/隐私 | 网络依赖 | 很好 | 中 | 拒绝（离线/隐私） |

> **关键点**：Qt 的 `qtvirtualkeyboard-attribution-pinyin.html` 明确写明 PinyinIME 来自 AOSP、Apache 2.0。我们只 vendor AOSP 的 `jni/include`、`jni/share`、`res/raw/dict_pinyin.dat`、`NOTICE`；**不要复制** `src/plugins/pinyin/plugin/*`（Qt 包装层是 GPLv3/商业）。

---

## 4. 推荐架构

### 4.1 分层

```
QML 键盘按键
   │  （拼音模式：字母键不直接 insert，先喂引擎）
   ▼
InputEngine.qml（拼音状态：buffer / candidates / composing / page / 中英）
   │  Q_INVOKABLE
   ▼
Bridge（XizzVirtualKeyboardBridge）
   │
   ├─ PinyinEngine（C++，PinyinIME 封装，懒加载）
   │     ├─ im_open_decoder(dict, userDict)
   │     ├─ im_search / im_add_letter / im_delsearch
   │     ├─ im_get_candidate / im_choose / im_reset_search
   │     └─ 领域词覆盖层（充电桩/充电枪/尖峰平谷…）
   │
   ├─ editMode：候选选中 → FullScreenEditor.insert(中文)
   └─ 非 editMode：Phase 2 → QInputMethodEvent 预编辑/提交
```

### 4.2 引擎放置

- 新增 `src/ime/pinyin/`：
  - `include/`、`share/`：AOSP PinyinIME（Apache 2.0）；
  - `dict_pinyin.dat`：系统词典；
  - `NOTICE` / `LICENSE-APACHE`：随源码保留；
  - `pinyinengine.h/.cpp`：本项目自己的封装（QObject / Q_INVOKABLE），**不复制 Qt GPL 包装层**。
- 在 `XizzVirtualKeyboardBridge` 上暴露 QML 可调用方法：
  - `pinyinOpen()` / `pinyinClose()`（懒加载）；
  - `pinyinInput(QString letters)` 或 `pinyinKey(QString ch)`；
  - `pinyinBackspace()`；
  - `pinyinCandidates()` -> `QStringList`；
  - `pinyinChoose(int index)` -> `QString`（中文上屏）；
  - `pinyinReset()` / `pinyinCommitRaw()`；
  - `pinyinComposing` / `pinyinPreedit`（属性 + changed 信号）。
- 词典懒加载：首次进入拼音模式时再 `im_open_decoder`，不要拖慢键盘整体启动。
- 单例、UI 线程调用；用户词典默认关闭（见 §7）。

### 4.3 词典打包与加载

PinyinIME 的 `im_open_decoder` 使用 `fopen` 读系统词典，不能直接读 Qt qrc。推荐：

1. `dict_pinyin.dat` 进 Qt 资源（Qt5 `virtualkeyboard.qrc`；Qt6 `qt_add_resources` / `qt_add_qml_module RESOURCES`）；
2. 首次使用时 `QFile::copy(":/XizzVirtualKeyboard/ime/dict_pinyin.dat", cachePath)`；
3. `cachePath` 优先 `QStandardPaths::writableLocation(QStandardPaths::CacheLocation)`，不可写则回退 `/tmp/xizz-vk/dict_pinyin.dat`；
4. 已存在且大小/哈希匹配则直接复用；
5. 用户词典路径默认传一个不存在/不可写的临时路径（AOSP 加载失败会禁用它），并且不调用 flush，避免 kiosk 持久化用户输入；若需彻底关闭，可在封装层跳过 user dict 加载。

> 目标板 `/var/lib/tcu` 可写、`/tmp` 是 tmpfs；1.1MB 复制一次成本可接受。若正式版要求只读根文件系统，可预置词典到 `/usr/share/xizzvk/dict_pinyin.dat`，直接传真实路径，连复制都省掉。

### 4.4 UI 形态（建议）

**候选条放在全屏编辑区卡片内，不放进键盘 `mainCol`**：

- 卡片底部（紧贴键盘上方）新增 36px 候选条：
  - 左侧：拼音串（`chongdianzhuang`）；
  - 中间：6–8 个候选（首个高亮）；
  - 右侧：翻页 `‹ ›` + `中/英` 切换；
- 键盘 `implicitHeight` 不变（仍 276），不会触发宿主的 `keyboardRectangle` 跳动；
- 候选条只在“拼音组合中”显示，不组合时隐藏，卡片正文高度用动画过渡；
- 如果不想动 `FullScreenEditor` 布局，也可以把候选条做成卡片底部的浮层（overlay），但优先建议占位布局，避免遮挡正文。

**预编辑（preedit）**：

- MVP：候选条左侧显示完整拼音串，编辑区只显示已上屏中文；简单、稳定、对现有 `TextEdit` 零侵入。
- 增强：在光标位置显示带下划线的拼音 preedit（需要额外的 `Text` 覆盖层或临时插入标记）；建议 MVP 后再做。
- 非 edit-mode 宿主（Phase 2）：由 C++ 输入上下文发送 `QInputMethodEvent` 的 `setPreeditString`，宿主原生 TextInput 会显示下划线预编辑。

### 4.5 按键与交互

| 场景 | 行为 |
|---|---|
| 拼音模式，字母键 | 追加到拼音 buffer，刷新候选；不直接 insert |
| 空格 | 选第一个候选；无候选时插入空格 |
| 1–6 / 点击候选 | 选中对应候选，上屏中文，清空 buffer |
| Backspace | buffer 非空：删一个拼音字母；buffer 空：正常退格 |
| Enter | buffer 非空：上屏当前首个候选（或原始拼音，按配置）；空：原有提交逻辑 |
| Esc / 点“取消” | 先清空拼音 buffer，不退出编辑区；再按才取消编辑 |
| `‹ ›` | 候选翻页 |
| `中/英` | 拼音模式 ↔ 英文模式；英文模式完全回到当前行为 |
| 标点（, . 等） | buffer 非空时先选首个候选，再插入标点；避免拼音串后直接跟句号 |
| 长按提示条 | 拼音模式下**关闭**字母长按数字/符号弹条，避免把 `1` 喂进拼音；或改为候选数字选择 |
| Shift | 拼音模式忽略大小写；中英切换由 `中/英` 控制 |

### 4.6 模式与 `inputMethodHints`

新增 `pinyinAvailable` / `pinyinMode`：

- **强制关闭拼音**：`ImhHiddenText`、`ImhLatinOnly`、`ImhEmailCharactersOnly`、`ImhUrlCharactersOnly`、`ImhDigitsOnly`、`ImhFormattedNumbersOnly`、`ImhDialableCharactersOnly`；
- **可开启拼音**：`ImhNone`、`ImhMultiLine`、普通文本 hints；
- 密码框永远不显示候选条，不缓存拼音；
- 账号框（`ImhLatinOnly`）保持拉丁，不受影响。

**默认模式**有两种策略，需要产品确认：

| 策略 | 行为 | 宿主改动 | 适用 |
|---|---|---|---|
| **A. 默认英文 + 中/英切换**（推荐 MVP） | 所有可拼音字段默认英文，用户点 `中` 才进入拼音；IP/ID/URL 等拉丁字段不会被中文打扰 | 零改动 | 最安全，先上线 |
| **B. 按 hints 自动中文** | hints=0 且 UI 为中文时默认拼音；拉丁意图字段由宿主补 `ImhLatinOnly` / `ImhPreferLatin` | 需要审计并给 IP、串口数据、ID、URL 等字段加 hints | 中文录入体验最好 |

宿主已有中文字段（分类名称/描述、参数名称/描述/单位、回滚原因、平台显示名称、`KeyBoardTest.qml` 的“请输入中文姓名”），很适合作为验收用例。

### 4.7 非 edit-mode（Phase 2）

当前宿主所有字段都是 QML `TextField`/`TextArea`，`keyboardView.canEdit` 为 true，自动进入全屏编辑，因此 **MVP 只做 edit-mode 就能覆盖宿主**。

对非 QML 宿主（自定义 QWidget / 只有 `inputMethodHints` 的对象），需要：

- `XizzVirtualKeyboardInputContext` 增加 `sendPreedit(text, cursor)` / `commitPreedit()`；
- 拼音状态在 C++ 引擎中维护，QML 候选条通过 bridge 绑定；
- 每次 buffer 变化向焦点对象发 `QInputMethodEvent` 预编辑；选候选时 commit；
- 注意 `setFocusObject` 清理、密码/Latin 关闭、键盘矩形高度。

这部分建议放二期，不影响宿主当前上线。

---

## 5. 实测数据（PinyinIME spike）

本机用 AOSP PinyinIME `49aebad1c1cfbbcaa9288ffed5161e79e57c3679`（2014-05-14）做了独立 CLI 验证，未改动本仓库业务代码：

| 指标 | 实测 |
|---|---|
| 引擎源码 | `jni/include` + `jni/share`，约 9.4k 行 / 约 450KB（含头文件） |
| 系统词典 | `res/raw/dict_pinyin.dat`，1,068,442 字节（约 1.1MB） |
| CLI 体积 | x86_64 132KB（含 QtCore 输出）/ 纯引擎版 126KB；ARM64 124KB；ARMv7 102KB |
| 内存 | 无 Qt 引擎进程最大 RSS **4096KB** |
| 词典加载 | **1.1ms**（x86_64，含文件读取） |
| 单次查询 | **0.0–0.4ms**（`nihao` / `zhongguo` / `shurufa` 等） |
| ARM 交叉编译 | ARM64 通过（`aarch64-linux-gnu-g++`）；ARMv7 通过（Buildroot `arm-buildroot-linux-gnueabihf-g++`） |
| 目标板资源 | 512MB / 4GB，余量充足；Cortex-A7 预计 10–30ms 首次加载、1–5ms/键 |

候选质量示例（AOSP 原词典）：

```text
nihao            -> 你好 | 你 | 拟 | 尼 | 呢 | 泥 | ...
zhongguo         -> 中国 | 中 | 种 | 重 | 钟 | ...
shurufa          -> 输入法 | 输入 | 书 | 数 | 树 | ...
chongdianjilu    -> 充电记录 | 充电 | 冲 | 重 | 充 | ...
feilv            -> 费率 | 非 | 飞 | 费 | ...
guzhang          -> 故障 | 鼓掌 | 股 | 故 | ...
canshu           -> 参数 | 惨 | 残 | 餐 | ...
```

领域词缺口（需要覆盖层或重建词典）：

```text
chongdianzhuang  -> 充电装（缺“充电桩”）
chongdianqiang   -> 充电强（缺“充电枪”）
jianfengpinggu   -> 剑锋评估（缺“尖峰平谷”）
```

> 结论：**通用词足够，充电业务词必须补**。建议 MVP 用“领域词覆盖层”（见 §6），而不是一上来改系统词典。

---

## 6. 领域词与词典策略

### 6.1 MVP：领域词覆盖层（推荐）

在 C++ 或 QML 中维护一张小表，例如 100–500 条：

```text
chongdianzhuang  -> 充电桩
chongdianqiang   -> 充电枪
chongdianji      -> 充电机
chongdianjilu    -> 充电记录
chongdianzhuangtai -> 充电状态
jianfengpinggu   -> 尖峰平谷
xudian           -> 需量
youxuchongdian   -> 有序充电
tingchong        -> 停充
...

规则：
1. 先查领域表；命中则把领域候选放在引擎候选最前（去重）；
2. 其余候选继续用 PinyinIME；
3. 领域表可按业务配置更新，不需要重编词典；
4. 表项带频率/排序，避免“充电桩”压过更常用词。
```

优点：零词典构建工具风险、可随业务迭代、体积极小；缺点：词表需人工维护，不能覆盖全部长句。

### 6.2 二期：系统词典重建（可选）

AOSP 自带 `command/pinyinime_dictbuilder`，可从 `jni/data/rawdict_utf16_65105_freq.txt` 重建 `dict_pinyin.dat`。本次 spike 中 builder 能成功产出文件，但重建词典被 loader 拒绝（原词典可加载），说明**版本/构建宏/数据格式还有一个待排查点**；如果正式版需要把领域词并入系统词典，建议预留 1 人日排查，或继续用覆盖层。

### 6.3 用户词典

- 目标机是 kiosk，建议**默认关闭**用户学习词典，避免持久化用户输入、避免只读文件系统问题；
- 如产品需要学习，写到 `/var/lib/tcu/...` 或应用数据目录，提供清空入口；
- 密码/Latin 模式绝不写入用户词典。

---

## 7. 许可证与合规

| 组件 | 许可证 | 处理 |
|---|---|---|
| AOSP PinyinIME `jni/include`、`jni/share`、`dict_pinyin.dat` | Apache 2.0 | 可以 vendor；保留 `NOTICE` / Apache 文本；README 加第三方声明 |
| Qt VirtualKeyboard Pinyin 包装层（`src/plugins/pinyin/plugin/*`） | GPLv3 / 商业 | **不要复制/链接** |
| Qt VirtualKeyboard 模块 | GPLv3 / 商业 | 不使用 |
| libpinyin / ibus-pinyin | GPLv3 / GPLv2 | 不使用 |
| Rime / librime | BSD-3（数据另核） | 备选时才评估 |

Apache 2.0 与 MIT 兼容：可以分发，但必须保留 Apache 许可证、NOTICE、修改说明；本项目整体仍可 MIT，第三方目录单独标注 Apache 2.0。建议新增：

```text
src/ime/pinyin/NOTICE
src/ime/pinyin/LICENSE-APACHE-2.0
docs/third-party.md（列出 PinyinIME 来源、版本、许可证）
```

> 正式发布前让法务/产品确认词典数据随 AOSP 仓库的 Apache 2.0 覆盖范围；本报告按 AOSP NOTICE 理解。

---

## 8. 工作量与阶段

### Phase 0：技术验证（1–2 人日）

- 把 PinyinIME 引擎编进插件（临时分支/构建目标），验证 Qt5/Qt6、ARMv7/ARM64；
- 词典 qrc → cache 复制、懒加载；
- `bridge` 暴露 `pinyinInput/Candidates/Choose`；
- 真机/桌面跑一次候选与上屏，测首次加载/按键延迟。

### Phase 1：MVP（5–7 人日）

- 候选条放进 `FullScreenEditor` 卡片底部（36px，组合时显示）；
- 拼音状态机：字母、空格、退格、Enter、候选点击、翻页、中/英切换；
- 编辑区插入中文；`ImhHiddenText`/`ImhLatinOnly`/数字/邮箱/URL 强制关闭；
- 领域词覆盖层（充电业务词）；
- `KeyBoardTest.qml` 中文姓名 + 分类/参数描述/回滚原因验收；
- 回归：英文、数字、密码、外接键盘、取消/完成、宿主登录流。

### Phase 2：完整版（4–6 人日）

- 非 edit-mode 的 `QInputMethodEvent` 预编辑/提交；
- 按 hints 自动中英文 + 宿主拉丁字段 hints 审计；
- 候选条动画、内联 preedit（可选）、无障碍/键盘导航；
- 用户词典/系统词典重建（按需）；
- 设备性能、内存、长时间稳定性、OTA 包体检查；
- 文档、第三方声明、截图。

**合计：MVP 约 1.5 周；完整版约 2–3 周**（单人投入，含自测）。

---

## 9. 风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| PinyinIME 词库 2014 年，长句/新词弱 | 候选不理想 | 领域覆盖层；必要时评估 Rime；收集用户词 |
| 系统词典重建 spike 失败 | 无法把领域词并入主词典 | MVP 用覆盖层；二期排查 builder/格式 |
| 候选条占空间 | 编辑区变矮/布局回归 | 放卡片内，键盘高度不变；36px；小屏 800x480 实测 |
| 默认中文误伤 IP/ID 字段 | 输入体验变差 | MVP 默认英文 + 中/英切换；二期按 hints 自动 |
| 密码/隐私 | 拼音缓存/用户词泄露 | `ImhHiddenText` 强制关闭；用户词典默认关；不写日志 |
| C++ 旧代码编译警告/Android 依赖 | 构建摩擦 | 去掉 `cutils/log.h`/JNI 包装；只编 `share`；修 format warning |
| 首次加载/词典复制 | 首键卡顿 | 懒加载；缓存文件；预置词典路径；ARM 实测 |
| 非 edit-mode 预编辑 | 二期复杂度 | MVP 不承诺；宿主当前全 QML，edit-mode 已覆盖 |
| 许可证 | 分发风险 | 只 vendor Apache 2.0；保留 NOTICE；不碰 Qt GPL 包装 |
| Qt6 资源打包差异 | 词典丢失 | Qt5 qrc + Qt6 `qt_add_resources` 双路径，CI 各跑一次 |

---

## 10. 待产品/团队决策

1. **范围**：只做 edit-mode（覆盖当前宿主）还是完整非 edit-mode？
2. **默认模式**：默认英文 + 中/英切换（零宿主改动），还是按 hints 默认中文（需宿主补拉丁字段 hints）？
3. **字段清单**：哪些字段必须中文？建议先覆盖分类名称/描述、参数名称/描述/单位、回滚原因、平台显示名称、备注；IP/端口/URL/卡号/ID 明确拉丁。
4. **候选条形态**：卡片内 36px（推荐）还是键盘顶部常驻条？
5. **领域词**：谁提供业务词表（充电桩/枪/记录/尖峰平谷/需量/有序充电…）？是否接受覆盖层维护？
6. **用户词典**：kiosk 是否允许学习/持久化？默认建议关闭。
7. **质量预期**：接受 PinyinIME 的候选水平，还是必须上 Rime（工期和体积增加）？
8. **许可证**：确认 Apache 2.0 PinyinIME + AOSP 词典可用于产品分发。

---

## 11. 验证计划（建议）

- **引擎单测**：加载、输入、退格、候选、翻页、choose、reset、密码模式关闭、词典缺失降级。
- **QML 交互**：中文姓名“张三”、分类“充电桩”、描述“直流快充”、回滚原因；候选点击/空格/数字/Enter/Esc。
- **回归**：英文登录、密码掩码、数字参数、IP/URL、外接键盘、取消还原、完成提交。
- **UI**：800x480 与 1024x600 截图；候选条出现/消失不导致键盘高度跳变；宿主 `XuiKeyboardAwareView` 不抖动。
- **性能**：Cortex-A7 首次加载、连续输入 100 字、内存 RSS、长时间待机；目标 <50ms/键、无泄漏。
- **许可证**：`NOTICE`/Apache 文本/第三方说明随包；二进制不含 Qt VK / libpinyin 符号。

---

## 12. 附录：本次 spike 的可复现命令（本机，不入库）

```bash
# 1. 获取 AOSP PinyinIME（Apache 2.0）
git clone --depth 1 https://android.googlesource.com/platform/packages/inputmethods/PinyinIME

# 2. 去 Android 依赖（仅 spike）：给 userdict.cpp 的 cutils/log.h 提供空 stub
mkdir -p stub/cutils && printf '#pragma once\n#define ALOGD(...) do {} while (0)\n#define ALOGE(...) do {} while (0)\n#define ALOGI(...) do {} while (0)\n#define ALOGW(...) do {} while (0)\n' > stub/cutils/log.h

# 3. 编译 CLI（x86_64）
g++ -std=c++17 -O2 -fPIC -Istub -IPinyinIME/jni/include \
    main.cpp PinyinIME/jni/share/*.cpp -o pinyin_cli -lpthread
./pinyin_cli PinyinIME/res/raw/dict_pinyin.dat

# 4. ARM64 交叉编译
aarch64-linux-gnu-g++ -std=c++17 -O2 -fPIC -Istub \
    -IPinyinIME/jni/include main.cpp PinyinIME/jni/share/*.cpp \
    -o pinyin_cli_arm64 -lpthread
```

核心 API：

```cpp
ime_pinyin::im_open_decoder(sysDictPath, userDictPath);
ime_pinyin::im_set_max_lens(32, 32);
ime_pinyin::im_reset_search();
size_t n = ime_pinyin::im_search("chongdianjilu", 13);
char16 buf[256];
ime_pinyin::im_get_candidate(0, buf, 256);   // UTF-16 候选
ime_pinyin::im_choose(0);                    // 选中/固定候选
ime_pinyin::im_delsearch(...);               // 退格
ime_pinyin::im_close_decoder();
```

> 注：`im_open_decoder` 走 `fopen`，正式集成需要 qrc → 可写缓存文件（见 §4.3），不能直接把 `:/...` 路径传进去。
