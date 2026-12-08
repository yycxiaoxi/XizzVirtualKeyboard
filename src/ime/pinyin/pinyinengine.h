// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
#pragma once
#include <QObject>
#include <QString>
#include <QStringList>

// Thin Qt/QML wrapper around AOSP PinyinIME (Apache 2.0).
//
// The engine is a process-wide C API (im_open_decoder / im_search ...), so this
// class is a singleton owned by XizzVirtualKeyboardBridge. It loads the 1.1MB
// dictionary lazily on first enable, from qrc into a writable cache file.
class PinyinEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool composing READ composing NOTIFY stateChanged)
    Q_PROPERTY(QString preedit READ preedit NOTIFY preeditChanged)
    Q_PROPERTY(QStringList candidates READ candidates NOTIFY candidatesChanged)
    // 候选高亮下标（实体键盘左右移动；QML 候选条据此自动翻页）
    Q_PROPERTY(int selectedIndex READ selectedIndex NOTIFY selectionChanged)
    Q_PROPERTY(int pageSize READ pageSize CONSTANT)
    // 非全屏编辑模式（宿主自己持有焦点）时，把预编辑串通过输入上下文发给宿主。
    Q_PROPERTY(bool hostPreedit READ hostPreedit WRITE setHostPreedit NOTIFY hostPreeditChanged)

public:
    explicit PinyinEngine(QObject *parent = nullptr);
    ~PinyinEngine() override;

    bool available() const { return m_available; }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    bool composing() const { return !m_buffer.isEmpty(); }
    QString preedit() const { return m_buffer; }
    QStringList candidates() const { return m_candidates; }
    int selectedIndex() const { return m_selectedIndex; }
    static constexpr int CandidatePageSize = 6;
    int pageSize() const { return CandidatePageSize; }
    bool hostPreedit() const { return m_hostPreedit; }
    void setHostPreedit(bool on);

    Q_INVOKABLE bool input(const QString &text);
    Q_INVOKABLE bool backspace();
    Q_INVOKABLE bool select(int index);
    Q_INVOKABLE bool selectCurrent();
    Q_INVOKABLE bool moveSelection(int delta);
    Q_INVOKABLE bool movePage(int delta);
    Q_INVOKABLE bool commitRaw();
    Q_INVOKABLE void reset();
    Q_INVOKABLE void toggleEnabled();

signals:
    void availableChanged();
    void enabledChanged();
    void stateChanged();
    void preeditChanged();
    void candidatesChanged();
    void selectionChanged();
    void hostPreeditChanged();
    // 选词/原串上屏。QML 负责写入 FullScreenEditor 或转交 bridge.commitText()。
    void textCommitted(const QString &text);

private:
    bool ensureOpen();
    void refreshCandidates();
    void clearCandidates();

    bool m_available = true;
    bool m_enabled = false;
    bool m_opened = false;
    bool m_openOk = false;
    bool m_hostPreedit = false;
    QString m_buffer;
    QStringList m_candidates;
    int m_selectedIndex = 0;
};
