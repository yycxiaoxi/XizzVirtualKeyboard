// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
#include "pinyinengine.h"

#include "pinyinime.h"

#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSet>
#include <QStandardPaths>
#include <QVector>
#include <QtGlobal>

namespace {

struct DomainEntry {
    const char *pinyin;
    const char *candidates[4];
};

// 充电业务词优先于系统词库。系统词库（2014）里“充电桩/充电枪/尖峰平谷”等
// 缺失或排序靠后，这里做一层轻量覆盖；覆盖层可随业务词表继续追加。
const QVector<DomainEntry> &domainTable()
{
    static const QVector<DomainEntry> table = {
        {"chongdianzhuang", {"充电桩", "充电装", nullptr, nullptr}},
        {"chongdianqiang", {"充电枪", "充电强", nullptr, nullptr}},
        {"chongdianji", {"充电机", nullptr, nullptr, nullptr}},
        {"chongdianjilu", {"充电记录", nullptr, nullptr, nullptr}},
        {"chongdianzhuangtai", {"充电状态", nullptr, nullptr, nullptr}},
        {"chongdianzhong", {"充电中", nullptr, nullptr, nullptr}},
        {"chongdianwancheng", {"充电完成", nullptr, nullptr, nullptr}},
        {"chongdiankaishi", {"充电开始", nullptr, nullptr, nullptr}},
        {"chongdiantingzhi", {"充电停止", nullptr, nullptr, nullptr}},
        {"jianfengpinggu", {"尖峰平谷", "剑锋评估", nullptr, nullptr}},
        {"xudian", {"需量", nullptr, nullptr, nullptr}},
        {"youxuchongdian", {"有序充电", nullptr, nullptr, nullptr}},
        {"tingchong", {"停充", nullptr, nullptr, nullptr}},
        {"qiangxian", {"枪线", nullptr, nullptr, nullptr}},
        {"gongdian", {"供电", nullptr, nullptr, nullptr}},
        {"fuzai", {"负载", nullptr, nullptr, nullptr}},
        {"yuyue", {"预约", nullptr, nullptr, nullptr}},
        {"dingdan", {"订单", nullptr, nullptr, nullptr}},
        {"feilv", {"费率", nullptr, nullptr, nullptr}},
        {"shiduan", {"时段", nullptr, nullptr, nullptr}},
        {"dianjia", {"电价", nullptr, nullptr, nullptr}},
        {"jiezhang", {"结算", nullptr, nullptr, nullptr}},
        {"tuikuan", {"退款", nullptr, nullptr, nullptr}},
        {"zhangdan", {"账单", nullptr, nullptr, nullptr}},
        {"shebei", {"设备", nullptr, nullptr, nullptr}},
        {"canshu", {"参数", nullptr, nullptr, nullptr}},
        {"guzhang", {"故障", nullptr, nullptr, nullptr}},
        {"baojing", {"告警", nullptr, nullptr, nullptr}},
        {"shengji", {"升级", nullptr, nullptr, nullptr}},
        {"rizhi", {"日志", nullptr, nullptr, nullptr}},
        {"peizhi", {"配置", nullptr, nullptr, nullptr}},
        {"wangluo", {"网络", nullptr, nullptr, nullptr}},
        {"fuwuqi", {"服务器", nullptr, nullptr, nullptr}},
        {"zhanghao", {"账号", nullptr, nullptr, nullptr}},
        {"mima", {"密码", nullptr, nullptr, nullptr}},
        {"yonghu", {"用户", nullptr, nullptr, nullptr}},
        {"guanliyuan", {"管理员", nullptr, nullptr, nullptr}},
        {"caozuo", {"操作", nullptr, nullptr, nullptr}},
        {"baocun", {"保存", nullptr, nullptr, nullptr}},
        {"quxiao", {"取消", nullptr, nullptr, nullptr}},
        {"queren", {"确认", nullptr, nullptr, nullptr}},
        {"shanchu", {"删除", nullptr, nullptr, nullptr}},
        {"tianjia", {"添加", nullptr, nullptr, nullptr}},
        {"xiugai", {"修改", nullptr, nullptr, nullptr}},
        {"chaxun", {"查询", nullptr, nullptr, nullptr}},
        {"daochu", {"导出", nullptr, nullptr, nullptr}},
        {"daoru", {"导入", nullptr, nullptr, nullptr}},
        {"shuaxin", {"刷新", nullptr, nullptr, nullptr}},
        {"zhuangtai", {"状态", nullptr, nullptr, nullptr}},
        {"lishi", {"历史", nullptr, nullptr, nullptr}},
        {"jilu", {"记录", nullptr, nullptr, nullptr}},
        {"baobiao", {"报表", nullptr, nullptr, nullptr}},
        {"tongji", {"统计", nullptr, nullptr, nullptr}},
        {"jine", {"金额", nullptr, nullptr, nullptr}},
        {"yue", {"余额", nullptr, nullptr, nullptr}},
        {"zhifu", {"支付", nullptr, nullptr, nullptr}},
        {"saoma", {"扫码", nullptr, nullptr, nullptr}},
        {"kahao", {"卡号", nullptr, nullptr, nullptr}},
        {"qianghao", {"枪号", nullptr, nullptr, nullptr}},
        {"zhuanghao", {"桩号", nullptr, nullptr, nullptr}},
        {"zhanhao", {"站号", nullptr, nullptr, nullptr}},
        {"zhandian", {"站点", nullptr, nullptr, nullptr}},
        {"pingtai", {"平台", nullptr, nullptr, nullptr}},
        {"shoudong", {"手动", nullptr, nullptr, nullptr}},
        {"zidong", {"自动", nullptr, nullptr, nullptr}},
        {"qidong", {"启动", nullptr, nullptr, nullptr}},
        {"jieshu", {"结束", nullptr, nullptr, nullptr}},
        {"fuwu", {"服务", nullptr, nullptr, nullptr}},
        {"lianjie", {"连接", nullptr, nullptr, nullptr}},
        {"duankai", {"断开", nullptr, nullptr, nullptr}},
        {"zaixian", {"在线", nullptr, nullptr, nullptr}},
        {"lixian", {"离线", nullptr, nullptr, nullptr}},
        {"zhengchang", {"正常", nullptr, nullptr, nullptr}},
        {"yichang", {"异常", nullptr, nullptr, nullptr}},
        {"baohu", {"保护", nullptr, nullptr, nullptr}},
        {"guoza", {"过载", nullptr, nullptr, nullptr}},
        {"guoya", {"过压", nullptr, nullptr, nullptr}},
        {"qianya", {"欠压", nullptr, nullptr, nullptr}},
        {"guowen", {"过温", nullptr, nullptr, nullptr}},
        {"jueyuan", {"绝缘", nullptr, nullptr, nullptr}},
        {"loudian", {"漏电", nullptr, nullptr, nullptr}},
        {"jiedi", {"接地", nullptr, nullptr, nullptr}},
        {"shibo", {"示波", nullptr, nullptr, nullptr}},
        {"shuju", {"数据", nullptr, nullptr, nullptr}},
        {"tongxin", {"通信", nullptr, nullptr, nullptr}},
        {"shuaxinpinlv", {"刷新频率", nullptr, nullptr, nullptr}},
        {"cunchu", {"存储", nullptr, nullptr, nullptr}},
        {"daochuwenjian", {"导出文件", nullptr, nullptr, nullptr}},
    };
    return table;
}

QString fromChar16(const ime_pinyin::char16 *buf, size_t maxLen)
{
    size_t len = 0;
    while (len < maxLen && buf[len] != 0)
        ++len;
#if QT_VERSION < QT_VERSION_CHECK(6, 0, 0)
    return QString::fromUtf16(reinterpret_cast<const ushort *>(buf), int(len));
#else
    return QString::fromUtf16(reinterpret_cast<const char16_t *>(buf), int(len));
#endif
}

bool isLetter(QChar c)
{
    const ushort u = c.toLower().unicode();
    return u >= 'a' && u <= 'z';
}

// Copy the dictionary out of qrc into a writable cache directory because
// PinyinIME opens the system dictionary with fopen().
QString extractDictionary(QString *error)
{
    QFile resource(QStringLiteral(":/qt/qml/XizzVirtualKeyboard/ime/dict_pinyin.dat"));
    const qint64 resourceSize = QFileInfo(resource).size();
    if (!resource.exists() || resourceSize <= 0) {
        *error = QStringLiteral("qrc dictionary not found");
        return QString();
    }

    QStringList dirs;
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    if (!cache.isEmpty())
        dirs << cache + QStringLiteral("/xizzvirtualkeyboard");
    dirs << QDir::tempPath() + QStringLiteral("/xizzvirtualkeyboard");

    for (const QString &dirPath : dirs) {
        if (!QDir().mkpath(dirPath))
            continue;
        const QString dst = dirPath + QStringLiteral("/dict_pinyin.dat");
        const QFileInfo info(dst);
        if (info.exists() && info.size() == resourceSize)
            return dst;
        QFile::remove(dst);
        if (resource.copy(dst)) {
            QFile::setPermissions(dst, QFileDevice::ReadOwner | QFileDevice::ReadUser
                                       | QFileDevice::ReadGroup | QFileDevice::ReadOther);
            return dst;
        }
    }

    *error = QStringLiteral("cannot copy dictionary to writable cache");
    return QString();
}

} // namespace

PinyinEngine::PinyinEngine(QObject *parent)
    : QObject(parent)
{
    // 资源可能在本对象构造之后才注册（插件 qrc 初始化顺序），所以先乐观置
    // available=true；首次 enable 时若词典缺失再降为 false。
    m_available = true;
}

PinyinEngine::~PinyinEngine()
{
    if (m_openOk)
        ime_pinyin::im_close_decoder();
}

bool PinyinEngine::ensureOpen()
{
    if (m_opened)
        return m_openOk;

    m_opened = true;
    QString error;
    const QString dict = extractDictionary(&error);
    if (dict.isEmpty()) {
        qWarning() << "XizzVirtualKeyboard: pinyin dictionary unavailable:" << error;
        m_available = false;
        m_openOk = false;
        emit availableChanged();
        return false;
    }

    const QString userDict = QFileInfo(dict).absolutePath()
            + QStringLiteral("/usr_dict.dat");
    m_openOk = ime_pinyin::im_open_decoder(dict.toUtf8().constData(),
                                           userDict.toUtf8().constData());
    if (!m_openOk) {
        qWarning() << "XizzVirtualKeyboard: im_open_decoder failed, dict=" << dict;
        m_available = false;
        emit availableChanged();
        return false;
    }

    ime_pinyin::im_set_max_lens(32, 32);
    ime_pinyin::im_reset_search();
    return true;
}

void PinyinEngine::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    if (on && !ensureOpen()) {
        if (m_enabled) {
            m_enabled = false;
            emit enabledChanged();
        }
        return;
    }
    m_enabled = on;
    if (!on)
        reset();
    emit enabledChanged();
}

void PinyinEngine::toggleEnabled()
{
    setEnabled(!m_enabled);
}

bool PinyinEngine::input(const QString &text)
{
    if (!m_enabled || !ensureOpen())
        return false;

    bool changed = false;
    for (const QChar c : text) {
        if (!isLetter(c))
            continue;
        if (m_buffer.size() >= 32)
            break;
        m_buffer.append(c.toLower());
        changed = true;
    }
    if (!changed)
        return false;

    refreshCandidates();
    emit preeditChanged();
    emit stateChanged();
    return true;
}

bool PinyinEngine::backspace()
{
    if (!m_enabled || m_buffer.isEmpty())
        return false;

    m_buffer.chop(1);
    if (m_buffer.isEmpty()) {
        clearCandidates();
        if (m_openOk)
            ime_pinyin::im_reset_search();
    } else {
        refreshCandidates();
    }
    emit preeditChanged();
    emit stateChanged();
    return true;
}

void PinyinEngine::refreshCandidates()
{
    m_candidates.clear();
    QSet<QString> seen;

    for (const DomainEntry &entry : domainTable()) {
        if (m_buffer != QLatin1String(entry.pinyin))
            continue;
        for (const char *cand : entry.candidates) {
            if (!cand)
                break;
            const QString text = QString::fromUtf8(cand);
            if (!text.isEmpty() && !seen.contains(text)) {
                m_candidates.append(text);
                seen.insert(text);
            }
        }
    }

    if (!m_buffer.isEmpty() && m_openOk) {
        const QByteArray py = m_buffer.toLatin1();
        ime_pinyin::im_reset_search();
        ime_pinyin::im_search(py.constData(), size_t(py.size()));

        ime_pinyin::char16 buf[256];
        for (int i = 0; i < 48; ++i) {
            if (!ime_pinyin::im_get_candidate(size_t(i), buf, 256))
                break;
            const QString text = fromChar16(buf, 256);
            if (!text.isEmpty() && !seen.contains(text)) {
                m_candidates.append(text);
                seen.insert(text);
            }
        }
    }

    if (m_selectedIndex != 0) {
        m_selectedIndex = 0;
        emit selectionChanged();
    }
    emit candidatesChanged();
}

void PinyinEngine::clearCandidates()
{
    if (m_candidates.isEmpty())
        return;
    m_candidates.clear();
    if (m_selectedIndex != 0) {
        m_selectedIndex = 0;
        emit selectionChanged();
    }
    emit candidatesChanged();
}

bool PinyinEngine::select(int index)
{
    if (index < 0 || index >= m_candidates.size())
        return false;

    const QString text = m_candidates.at(index);
    emit textCommitted(text);
    reset();
    return true;
}

bool PinyinEngine::selectCurrent()
{
    if (m_selectedIndex < 0 || m_selectedIndex >= m_candidates.size())
        return false;
    return select(m_selectedIndex);
}

bool PinyinEngine::moveSelection(int delta)
{
    if (m_candidates.isEmpty())
        return false;
    const int next = qBound(0, m_selectedIndex + delta, m_candidates.size() - 1);
    if (next != m_selectedIndex) {
        m_selectedIndex = next;
        emit selectionChanged();
    }
    return true;
}

bool PinyinEngine::movePage(int delta)
{
    if (m_candidates.isEmpty())
        return false;
    const int pageCount = (m_candidates.size() + CandidatePageSize - 1) / CandidatePageSize;
    const int page = m_selectedIndex / CandidatePageSize;
    const int next = qBound(0, page + delta, pageCount - 1);
    if (next != page) {
        m_selectedIndex = next * CandidatePageSize;
        emit selectionChanged();
    }
    return true;
}

bool PinyinEngine::commitRaw()
{
    if (m_buffer.isEmpty())
        return false;

    const QString text = m_buffer;
    emit textCommitted(text);
    reset();
    return true;
}

void PinyinEngine::reset()
{
    const bool hadBuffer = !m_buffer.isEmpty();
    const bool hadCandidates = !m_candidates.isEmpty();
    m_buffer.clear();
    m_candidates.clear();
    if (m_selectedIndex != 0) {
        m_selectedIndex = 0;
        emit selectionChanged();
    }
    if (m_openOk)
        ime_pinyin::im_reset_search();
    if (hadCandidates)
        emit candidatesChanged();
    if (hadBuffer) {
        emit preeditChanged();
        emit stateChanged();
    }
}

void PinyinEngine::setHostPreedit(bool on)
{
    if (m_hostPreedit == on)
        return;
    m_hostPreedit = on;
    emit hostPreeditChanged();
}
