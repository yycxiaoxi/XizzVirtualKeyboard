# 第三方组件与许可

本库自身为 MIT（见根目录 `LICENSE`）。中文拼音引擎包含以下第三方代码：

## AOSP PinyinIME

- **来源**：Android Open Source Project，
  `platform/packages/inputmethods/PinyinIME`
- **固定版本**：`49aebad1c1cfbbcaa9288ffed5161e79e57c3679`（2014-05-14）
- **位置**：`src/ime/pinyin/include/`、`src/ime/pinyin/share/`、
  `src/ime/pinyin/dict_pinyin.dat`
- **许可证**：Apache License 2.0，完整文本见 `src/ime/pinyin/NOTICE`
- **本地改动**：
  - 新增 `src/ime/pinyin/cutils/log.h`，用空宏替代 Android `liblog`（引擎只在
    可选性能调试宏里使用 `ALOGD`）。
  - 新增 `src/ime/pinyin/pinyinengine.h/.cpp`、`pinyin.qrc`：Qt/QML 包装、
    词典 qrc 嵌入、充电业务领域词覆盖层。包装层为 MIT。
  - 未复制 Qt VirtualKeyboard 的 `src/plugins/pinyin/plugin/*`（该包装层是
    GPLv3/商业许可），也未使用 Qt VirtualKeyboard 模块或 libpinyin。

## 词典

`dict_pinyin.dat` 来自 AOSP PinyinIME 仓库，随该仓库以 Apache License 2.0
分发。若产品需要更高强度的合规审核，请让法务确认词典数据随 AOSP 仓库的
许可覆盖范围；本项目的理解是 Apache 2.0。

## Qt

- Qt 5 / Qt 6 运行时为 LGPL/GPL/商业多许可；本项目只动态链接 Qt 公共库。
- 平台输入上下文使用 `Qt::GuiPrivate` 的 `qpa/qplatforminputcontext.h`，
  仅包含头文件，不复制 Qt 源码。
