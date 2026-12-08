// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
#pragma once
#include <QObject>
#include <QPointer>
#include <QRectF>
#include <QLocale>

class QEvent;
class PinyinEngine;

#if __has_include("virtualkeyboard_export.h")
#include "virtualkeyboard_export.h"
#elif __has_include("XizzVirtualKeyboard/virtualkeyboard_export.h")
#include "XizzVirtualKeyboard/virtualkeyboard_export.h"
#else
#ifndef XIZZVIRTUALKEYBOARD_EXPORT
#define XIZZVIRTUALKEYBOARD_EXPORT
#endif
#endif

class XIZZVIRTUALKEYBOARD_EXPORT XizzVirtualKeyboardBridge : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool visible READ visible NOTIFY visibleChanged)
    // QML 面板回传的实际高度（逻辑像素）；0 = 尚未上报，输入上下文回退旧默认。
    Q_PROPERTY(qreal panelHeight READ panelHeight WRITE setPanelHeight NOTIFY panelHeightChanged)
    Q_PROPERTY(QRectF keyboardRect READ keyboardRect NOTIFY keyboardRectChanged)
    Q_PROPERTY(QString styleName READ styleName NOTIFY styleNameChanged)
    Q_PROPERTY(QLocale locale READ locale NOTIFY localeChanged)
    Q_PROPERTY(QString surroundingText READ surroundingText NOTIFY surroundingChanged)
    Q_PROPERTY(bool isPassword READ isPassword NOTIFY isPasswordChanged)
    Q_PROPERTY(int inputMethodHints READ inputMethodHints NOTIFY inputMethodHintsChanged)
    // 全屏编辑区打开时接管实体键盘：宿主输入框保持焦点不动，此处先在应用层
    // 截获按键，再由 QML 编辑区消费，避免实体键盘改写被面板盖住的宿主控件。
    Q_PROPERTY(bool externalKeyCapture READ externalKeyCapture NOTIFY externalKeyCaptureChanged)
    // 当前焦点文本控件（QML TextInput/TextEdit 时可直接读写 text/cursor/selection）。
    // 全屏编辑模式据此回写宿主输入框；非 QML 宿主为 QWidget，无 text 属性，面板自动隐藏入口。
    Q_PROPERTY(QObject *focusItem READ focusItem NOTIFY focusItemChanged)
    // 中文拼音引擎（AOSP PinyinIME 封装）；QML 通过 bridge.pinyin 访问
    // enabled / composing / preedit / candidates 等属性。
    Q_PROPERTY(QObject *pinyin READ pinyinObject CONSTANT)

public:
    static XizzVirtualKeyboardBridge *instance();

    // Publishes instance() to every QML engine as the singleton
    // "xizzVirtualKeyboardBridge" in module XizzVirtualKeyboard.Internal, so panel QML
    // resolves it without any host-side context property. Idempotent.
    static void registerQmlSingleton();

    bool visible() const { return m_visible; }
    qreal panelHeight() const { return m_panelHeight; }
    QRectF keyboardRect() const { return m_keyboardRect; }
    QString styleName() const { return m_styleName; }
    QLocale locale() const { return m_locale; }

    void setVisible(bool v);
    void setPanelHeight(qreal h);
    void setKeyboardRect(const QRectF &r);
    void setStyleName(const QString &name);
    void setLocale(const QLocale &locale);

    Q_INVOKABLE void commitText(const QString &text);
    Q_INVOKABLE void deleteSurrounding(int chars);
    // ×键整框清空: 与 deleteSurrounding(循环退格, 受光标位置限制)区分,
    // 单事件替换整个文本, 光标在中段/开头也能清干净。
    Q_INVOKABLE void clearAll();
    Q_INVOKABLE void hideKeyboard();
    Q_INVOKABLE void submit();
    // feat-331: 通知宿主"键盘已真收起, 可顺手清旧输入焦点"。
    // 库只发意图不碰宿主窗口焦点(插件拿不到 QML engine, C++ 直接清易重入且抢新焦点)。
    Q_INVOKABLE void requestFocusClear();
    Q_INVOKABLE void setSurroundingText(const QString &text);
    Q_INVOKABLE void refreshFocus();
    // 全屏编辑的复制/粘贴：QML 没有剪贴板 API，统一走 bridge
    Q_INVOKABLE QString clipboardText() const;
    Q_INVOKABLE void setClipboardText(const QString &text);
    // 实体键盘捕获开关：全屏编辑区 active 时开，关闭/取消/完成后关。
    // 打开时安装应用级事件过滤器（幂等），此后仅开关标志，不再反复装/卸。
    Q_INVOKABLE void setExternalKeyCapture(bool on);
    QString surroundingText() const { return m_surroundingText; }
    bool isPassword() const { return m_isPassword; }
    int inputMethodHints() const { return m_inputMethodHints; }
    bool externalKeyCapture() const { return m_externalKeyCapture; }
    void setIsPassword(bool v);
    void setInputMethodHints(int hints);
    QObject *focusItem() const { return m_focusItem; }
    void setFocusItem(QObject *item);
    PinyinEngine *pinyin() const { return m_pinyin; }
    QObject *pinyinObject() const;

signals:
    void visibleChanged();
    void panelHeightChanged();
    void keyboardRectChanged();
    void styleNameChanged();
    void localeChanged();
    void commitRequested(const QString &text);
    void deleteRequested(int chars);
    void clearAllRequested();
    void hideRequested();
    void submitRequested();
    // feat-331: hideInputPanel 真收起时发射, 宿主订阅后经 callLater 清旧焦点
    void focusClearRequested();
    void surroundingChanged(const QString &text);
    void isPasswordChanged();
    void inputMethodHintsChanged();
    void focusItemChanged();
    // QML 直写宿主文本后请求输入上下文重新查询 surrounding/cursor。
    void refreshFocusRequested();
    // 实体键盘按键/输入法提交文本：参数为 Qt::Key、Qt::KeyboardModifiers 与
    // QKeyEvent::text()；autoRepeat 供编辑区按需区分长按连发。
    void externalKeyPressed(int key, int modifiers, const QString &text, bool autoRepeat);
    void externalTextCommitted(const QString &text);
    void externalKeyCaptureChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    explicit XizzVirtualKeyboardBridge(QObject *parent = nullptr);
    bool m_visible = false;
    qreal m_panelHeight = 0;
    QRectF m_keyboardRect;
    QString m_styleName = QStringLiteral("compact");
    QLocale m_locale;
    QString m_surroundingText;
    QPointer<QObject> m_focusItem;
    bool m_isPassword = false;
    int m_inputMethodHints = 0;
    bool m_externalKeyCapture = false;
    bool m_keyFilterInstalled = false;
    PinyinEngine *m_pinyin = nullptr;
};
