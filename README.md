# XizzVirtualKeyboard

> QML 虚拟键盘 · 开箱即用 · **2 行集成**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Qt](https://img.shields.io/badge/Qt-5.15%20%7C%206.x-41CD52.svg)](https://www.qt.io)
[![CMake](https://img.shields.io/badge/CMake-%3E%3D3.16-064F8C.svg)](CMakeLists.txt)

为嵌入式 Qt Quick 项目准备的虚拟键盘。参考 Qt Virtual Keyboard 架构、自研 QML 实现，无需手动 `show()` / `hide()` —— 设为系统输入法后，任意 `TextField` 聚焦即自动弹出。

```qml
import XizzVirtualKeyboard 1.0
OpenInputPanel { parent: Overlay.overlay }
```

---

## 特性

- **零配置弹出** — 接管 `Qt.inputMethod`，`visible` / `keyboardRectangle` 全局联动
- **智能切页** — 随 `inputMethodHints` 自动切换 字母 / 数字 / 邮箱 / 密码
- **纯键面** — 已移除顶部输入预览条与收起按钮，键盘只保留按键区（800x480 设计基准下高度 320→276）；QML 文本控件的内容统一在全屏编辑区查看。中文拼音的候选条在全屏编辑卡片底部浮出，不占键盘高度；非编辑模式才贴键盘顶部
- **全屏编辑** — 聚焦即进入全屏编辑：键盘贴底、上方为卡片式滚动编辑区（标题优先显示宿主 `placeholderText`，缺省时按输入类型回退为“输入数字/邮箱/号码/网址/密码”），
  支持点按定位、长按拖拽选区、拖拽滚动；框选后可复制/剪切/粘贴，头部“粘贴”按钮或空白处长按也能粘贴；
  点“取消”丢弃本次编辑并还原为打开前的内容；单行输入框回车一次性回写并收起键盘，多行保留“完成”按钮提交。密码框按掩码显示，按住标题栏的眼睛图标临时查看明文
- **外接键盘** — 全屏编辑区 active 时接管实体键盘并直接写入编辑区：字符、退格/Delete、方向键、Shift 框选、
  Ctrl+A/C/X/V、回车提交（多行 Ctrl+Enter）、Esc 取消均可用；按键不会穿透去改写面板下方仍持有焦点的宿主输入框；
  实体键盘同样可以走拼音引擎
- **中文拼音** — 内置 AOSP PinyinIME（Apache 2.0），候选条放在全屏编辑卡片底部（不改变键盘高度）；
  支持全拼、候选翻页、空格/回车选首候选、中/英切换、充电业务领域词覆盖；密码/拉丁/数字/邮箱/URL 字段自动关闭拼音
- **跟随屏幕等比缩放** — 以 800x480 为设计基准整块缩放（键帽/字号/间距同比例），宽屏键帽不变形；
  面板实际高度回传平台输入法，宿主按 `keyboardRectangle.height` 做弹窗避让时数值准确
- **两套主题** — `compact` 还原设计稿、`default` 通用，`XIZZVIRTUALKEYBOARD_STYLE` 一键切换
- **中英双语界面** — 全屏编辑区文案默认跟随系统语言（`zh*` 中文、其余英文），可 `language: "en"` 强制英文；
  符号页/数字盘标点、数字盘“返回→ABC”与候选词同步切换，窄屏长标题按剩余宽度省略，不遮挡右侧按钮
- **单一产物** — 整个键盘（输入法插件 + QML 模块）是一个 `.so`：宿主**零链接、零头文件、零初始化调用**
- **Qt5 / Qt6 通用** — 同一套代码，CMake 自动适配 `qt_add_qml_module` 与 `qrc`

## 预览

纯键面布局（顶部输入预览条与收起按钮已移除）；中文输入时卡片底部浮出候选条：

| Qwerty | 数字（`ImhDigitsOnly` 自动切页） | 邮箱（`ImhEmailCharactersOnly` 自动大写） | 中文拼音 |
|---|---|---|---|
| ![Qwerty 键盘](docs/screenshots/qwerty.png) | ![数字键盘](docs/screenshots/number.png) | ![邮箱键盘](docs/screenshots/email.png) | ![中文拼音：←/→ 选词、↑/↓ 翻页](docs/screenshots/pinyin.gif) |

中文拼音动图演示：输入 `chongdianzhuang`，`←/→` 在「充电桩 / 充电装」之间移动高亮，回车提交；完整 GIF 见 [pinyin.gif](docs/screenshots/pinyin.gif)，静态截图见 [pinyin.png](docs/screenshots/pinyin.png)。

compact（默认）配色：`bg #EDEFF2` · `key #FFF` · `func #C9CDD3` · `accent #00C7A0`；default：`accent #3A7BFF`

> 主题定义见 `XizzVirtualKeyboard/styles/compact/Style.qml` 与 `XizzVirtualKeyboard/styles/default/Style.qml`

---

## 30 秒快速开始

### 1 — CMake：一行引入

```cmake
add_subdirectory(3rdparty/XizzVirtualKeyboard)
```

### 2 — `main.cpp`：一行选输入法

```cpp
int main(int argc, char *argv[])
{
    qputenv("QT_IM_MODULE", QByteArray("xizzvirtualkeyboard")); // 必须在 QGuiApplication 之前

    QGuiApplication app(argc, argv);
    QQmlApplicationEngine engine;
    engine.load(...);
    return app.exec();
}
```

### 3 — QML：全局放一个面板

```qml
import QtQuick
import QtQuick.Controls
import XizzVirtualKeyboard 1.0

ApplicationWindow {
    visible: true

    TextField { placeholderText: "点击即弹出键盘" }

    OpenInputPanel {
        parent: Overlay.overlay
        z: 9999
    }
}
```

就这样 — 没有 `target_link_libraries`，没有头文件，没有 setup 调用，没有 context property。Qt 按 `QT_IM_MODULE` 自动加载插件；加载即完成全部接线（QML 模块注册、桥接单例注入），详见[工作原理](#工作原理)。

> 若宿主可执行文件不在构建根目录（如多配置生成器或嵌套输出目录），在宿主 CMake 里加一行 `xizzvirtualkeyboard_deploy_to(your_app)`，把插件拷到 exe 旁的 `platforminputcontexts/`。

---

## 工作原理

整个键盘是**一个 Qt 平台输入法插件**（`platforminputcontexts/xizzvirtualkeyboard_platforminputcontext.so`），内部包含输入上下文、桥接单例和完整 QML 模块：

1. `QT_IM_MODULE=xizzvirtualkeyboard` 使 Qt 启动时在应用目录 `platforminputcontexts/` 自动 dlopen 插件 —— 宿主无需链接任何东西
2. 插件加载时静态初始化器完成接线：
   - 注册 QML 单例 `XizzVirtualKeyboardBridge`（模块 `XizzVirtualKeyboard.Internal`），面板 QML 因此无需宿主注入 context property
   - 注入 QML import 路径（Qt5 构建树走源码根 qmldir；Qt6 由 `qt_add_qml_module` 在加载时注册，qrc:/qt/qml 为默认 import path）
3. QML 模块（qmldir + 全部 QML + 图标）内嵌在插件资源中，`import XizzVirtualKeyboard 1.0` 由 Qt 直接解析
4. 键盘通过 `QInputMethodEvent` 与焦点对象通信，不直接修改 `text`

## 主题

```cpp
qputenv("XIZZVIRTUALKEYBOARD_STYLE", QByteArray("compact")); // compact | default
// 必须在 QGuiApplication 之前
```

| 变量 | compact | default |
|---|---|---|
| `bg` | `#EDEFF2` | `#F5F5F5` |
| `accentBg` | `#00C7A0` | `#3A7BFF` |
| `keyBg / funcBg` | `#FFF / #C9CDD3` | 同左 |

单例路径：`XizzVirtualKeyboard/styles/compact/Style.qml`、`XizzVirtualKeyboard/styles/default/Style.qml`，`KeyboardStyle.qml` 为兼容保留。

## 界面语言

`OpenInputPanel.language` 控制键盘内置文案（全屏编辑区按钮、符号页标点、默认候选词）：

| 值 | 行为 |
|---|---|
| `"auto"`（默认） | 系统 locale 为 `zh*` 时中文，其它英文 |
| `"zh"` | 强制中文 |
| `"en"` | 强制英文 |

```qml
OpenInputPanel {
    parent: Overlay.overlay
    language: "en"   // auto | zh | en
}
```

宿主输入框自己的 `placeholderText` 不会被翻译——编辑区标题会原样显示宿主给的占位文本，只有键盘内置按钮等使用中英文案。

## 中文拼音输入

`OpenInputPanel.chineseInput` 控制拼音策略：

| 值 | 行为 |
|---|---|
| `"toggle"`（默认） | 允许拼音的字段先以英文开局，底部 `中/EN` 键切换；避免 IP/ID/URL 等字段误入中文 |
| `"auto"` | 中文界面（`language` 非 en）且 hints 未标记拉丁时默认拼音；宿主需给纯拉丁字段加 `ImhLatinOnly` / `ImhPreferLatin` |
| `"on"` | hints 允许的字段强制默认拼音 |
| `"off"` | 关闭拼音（只保留原键盘） |

```qml
OpenInputPanel {
    parent: Overlay.overlay
    language: "zh"
    chineseInput: "toggle"   // toggle | auto | on | off
}
```

- **自动关闭**：`ImhHiddenText`（密码）、`ImhLatinOnly`、`ImhEmailCharactersOnly`、`ImhUrlCharactersOnly`、
  `ImhDigitsOnly`、`ImhFormattedNumbersOnly`、`ImhDialableCharactersOnly` 字段不出现 `中/EN` 键，不写候选、不缓存拼音。
- **操作**：字母键输入拼音；实体键盘 `←/→` 移动候选高亮（跨页自动翻页）、`↑/↓` 翻页；空格/回车上屏高亮候选，数字 1–6 选当前页第 N 个；候选条 `‹ ›` 翻页、`原/abc` 把拼音串原样上屏；退格删拼音；`中/EN` 切换；
  Esc 先清拼音再退出；点“取消”丢弃拼音并还原宿主原内容。
- **实体键盘**：编辑区 active 时实体字母同样进入拼音引擎，`←/→` 选词、`↑/↓` 翻页、空格/回车提交高亮候选；
  OS 输入法直接上屏中文时按普通文本提交并清空拼音组合。
- **领域词**：`src/ime/pinyin/pinyinengine.cpp` 的 `domainTable()` 内置充电桩/充电枪/充电记录/尖峰平谷/需量等词，
  可继续追加；系统词库不重建。
- **非全屏编辑**：候选条贴在键盘顶部，拼音预编辑通过 `QInputMethodEvent` 发给宿主焦点控件；全屏编辑则由卡片内候选条承载。
- **首次使用**：1.1MB 词典从 qrc 复制到 `QStandardPaths::CacheLocation/xizzvirtualkeyboard/`，不可写时回退 `/tmp`；之后复用。

## 构建与安装

```bash
cmake -B build -DCMAKE_PREFIX_PATH=/path/to/Qt/5.15.2/gcc_64
cmake --build build
```

安装 = 装进 Qt 目录，装完 Qt 原生发现插件与 QML：

```bash
cmake -B build -DXIZZVIRTUALKEYBOARD_INSTALL=ON
cmake --install build --prefix /path/to/Qt/5.15.2/gcc_64
# → <Qt>/plugins/platforminputcontexts/  与  <Qt>/qml/XizzVirtualKeyboard/
```

## 目录

```
XizzVirtualKeyboard/             # QML 模块（对外唯一入口 OpenInputPanel）
  OpenInputPanel.qml      #   跟随 Overlay 置顶、自动弹出
  XizzVirtualKeyboard.qml / InputEngine.qml / CandidateBar.qml
  layouts/                # Qwerty / Symbols / Number
  styles/                 # compact / default 单例主题
  components/             # KeyButton / TextKey / PinyinBar / FullScreenEditor / ...
src/
  bridge/                 # XizzVirtualKeyboardBridge 单例（插件内部）
  ime/pinyin/             # AOSP PinyinIME（Apache 2.0）+ Qt 包装 + 词典
  platforminputcontext/   # QPlatformInputContext 插件 (key: xizzvirtualkeyboard)
example/                  # 最简宿主：全项目仅一行 qputenv
```

中文候选/领域词由 `bridge.pinyin` 提供；`InputEngine.candidates` 仍是旧的演示候选，不参与拼音。

## 已知边界

- **Qt6 6.2–6.4** 且未安装到 Qt 目录的宿主：`qrc:/qt/qml` 尚非默认 import path，需补一行 `engine.addImportPath("qrc:/qt/qml")`；Qt6 ≥6.5 与全部 Qt5 构建树零配置
- `OpenInputPanel` 依赖输入法插件处于活动状态（`QT_IM_MODULE=xizzvirtualkeyboard`），纯 QML 环境下仅作降级显示
- 插件构建依赖 `Qt::GuiPrivate`（`qpa/qplatforminputcontext.h`），Qt 官方不保证私有 ABI 跨版本兼容

## 常用选项

```bash
-DXIZZVIRTUALKEYBOARD_BUILD_EXAMPLE=ON/OFF   # 被 add_subdirectory 时默认 OFF
-DXIZZVIRTUALKEYBOARD_INSTALL=ON             # 生成安装规则（装入 Qt 目录）
```

---

<details>
<summary><b>许可</b></summary>

- 本库 **MIT** — 见 [LICENSE](LICENSE)，`SPDX-License-Identifier: MIT`。允许商用、闭源分发，需保留版权与许可声明。
- Qt QML 运行时为 **LGPL**。本库为应用层 QML，不修改 Qt 源码，不触发源码分发义务。
- 插件动态链接 `Qt5GuiPrivate`（`qpa/qplatforminputcontext.h`），仅 `#include` 未复制源码；以 `add_subdirectory` 源码编译或保持动态链接即满足 LGPL 可重链接要求，无需开放宿主业务源码。
- 中文引擎为 **AOSP PinyinIME**（Apache 2.0），位于 `src/ime/pinyin/`，保留 `NOTICE`；未使用 GPL 的 Qt VirtualKeyboard 包装层或 libpinyin。详见 [docs/third-party.md](docs/third-party.md)。

</details>
