#include "StorageManager.hpp"
#include "ValueCodec.hpp"

#include <algorithm>
#include <cstdlib>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QSaveFile>
#include <QStandardPaths>

namespace {

constexpr auto kEnvelopeFormat = "undia-storage-v1";

QByteArray canonicalizeValueJson(const QJsonValue &val) {
    QJsonObject wrapper;
    wrapper.insert(QStringLiteral("v"), val);
    return QJsonDocument(wrapper).toJson(QJsonDocument::Compact);
}

QString sanitizePrefix(const QString &raw, int maxLen) {
    QString out;
    out.reserve(std::min<int>(raw.size(), maxLen));
    for (QChar ch : raw) {
        if (out.size() >= maxLen) break;
        if (ch.isLetterOrNumber() || ch == QLatin1Char('_') || ch == QLatin1Char('-')) {
            out.append(ch);
        } else {
            out.append(QLatin1Char('_'));
        }
    }
    while (out.startsWith(QLatin1Char('_'))) out.remove(0, 1);
    while (out.endsWith(QLatin1Char('_'))) out.chop(1);
    return out;
}

bool isCleanSimpleIdentifier(const QString &s) {
    if (s.isEmpty() || s.size() > 64) return false;
    for (QChar ch : s) {
        if (!ch.isLetterOrNumber() && ch != QLatin1Char('_') && ch != QLatin1Char('-')) {
            return false;
        }
    }
    return true;
}

} // namespace

StorageManager::StorageManager(QObject *parent) : QObject(parent) {
    m_watcherDebounce.setSingleShot(true);
    m_watcherDebounce.setInterval(40);
    connect(&m_watcherDebounce, &QTimer::timeout, this, &StorageManager::processDirtyNamespaces);

    m_localFlushTimer.setSingleShot(true);
    m_localFlushTimer.setInterval(0);
    connect(&m_localFlushTimer, &QTimer::timeout, this, &StorageManager::flushLocalEvents);

    connect(&m_watcher, &QFileSystemWatcher::directoryChanged,
            this, &StorageManager::onDirectoryChanged);
}

void StorageManager::initialize(const QString &rootOverride) {
    m_rootDir = rootOverride;
}

QString StorageManager::ensureRootDir() {
    if (!m_rootDir.isEmpty()) return m_rootDir;

    const char *envDir = std::getenv("UNDIA_STORAGE_DIR");
    if (envDir && *envDir) {
        m_rootDir = QString::fromUtf8(envDir);
    } else {
        QString appData = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
        if (appData.isEmpty()) {
            const QString appName = QCoreApplication::applicationName().isEmpty()
                                        ? QStringLiteral("undia-app")
                                        : QCoreApplication::applicationName();
            appData = QDir::homePath() + QStringLiteral("/.local/share/") + appName;
        }
        m_rootDir = appData + QStringLiteral("/storage");
    }
    return m_rootDir;
}

QString StorageManager::normalizeNamespace(const QString &ns) const {
    return ns.isEmpty() ? QStringLiteral("default") : ns;
}

QString StorageManager::namespaceDir(const QString &ns) {
    const QString norm = normalizeNamespace(ns);
    QString dirName;
    if (isCleanSimpleIdentifier(norm)) {
        dirName = norm;
    } else {
        const QString prefix = sanitizePrefix(norm, 32);
        const QByteArray hash = QCryptographicHash::hash(norm.toUtf8(), QCryptographicHash::Sha256).toHex();
        dirName = (prefix.isEmpty() ? QStringLiteral("ns") : prefix) + QLatin1Char('_')
                  + QString::fromLatin1(hash.left(16));
    }
    return QDir(ensureRootDir()).filePath(dirName);
}

QString StorageManager::filePathForKey(const QString &ns, const QString &key) {
    const QString safe = sanitizePrefix(key, 40);
    const QByteArray hash = QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha256).toHex();
    const QString fileName = (safe.isEmpty() ? QStringLiteral("key") : safe)
                             + QLatin1Char('_') + QString::fromLatin1(hash.left(24))
                             + QStringLiteral(".json");
    return QDir(namespaceDir(ns)).filePath(fileName);
}

StorageManager::ReadResult StorageManager::readEnvelopeFromFile(const QString &filePath) const {
    QFile file(filePath);
    if (!file.exists()) {
        return {ReadStatus::NotFound, {}, QString()};
    }
    if (!file.open(QIODevice::ReadOnly)) {
        return {ReadStatus::IoError, {}, file.errorString()};
    }
    const QByteArray bytes = file.readAll();
    if (file.error() != QFile::NoError) {
        return {ReadStatus::IoError, {}, file.errorString()};
    }

    QJsonParseError parseErr;
    const QJsonDocument doc = QJsonDocument::fromJson(bytes, &parseErr);
    if (parseErr.error != QJsonParseError::NoError || !doc.isObject()) {
        return {ReadStatus::ParseError, {}, parseErr.errorString()};
    }

    const QJsonObject root = doc.object();
    if (root.value(QStringLiteral("format")).toString() != QLatin1String(kEnvelopeFormat)
        || !root.value(QStringLiteral("key")).isString()) {
        return {ReadStatus::NotUndiaFormat, {}, QStringLiteral("Not an Undia storage entry")};
    }

    StoredEntry entry;
    entry.key = root.value(QStringLiteral("key")).toString();
    entry.filePath = filePath;
    entry.value = root.contains(QStringLiteral("value"))
                      ? root.value(QStringLiteral("value"))
                      : QJsonValue(QJsonValue::Null);
    entry.canonicalValueJson = canonicalizeValueJson(entry.value);
    entry.fileHash = QCryptographicHash::hash(bytes, QCryptographicHash::Sha256);
    entry.updatedAtMs = root.value(QStringLiteral("updatedAtMs")).toInteger(0);
    return {ReadStatus::Ok, std::move(entry), QString()};
}

std::vector<StorageManager::StoredEntry> StorageManager::scanNamespaceDisk(const QString &ns,
                                                                           bool *hadTransientError) {
    if (hadTransientError) *hadTransientError = false;
    std::vector<StoredEntry> result;
    const QDir dir(namespaceDir(ns));
    if (!dir.exists()) return result;

    QHash<QString, StoredEntry> byKey;
    const QFileInfoList files = dir.entryInfoList({QStringLiteral("*.json")},
                                                  QDir::Files | QDir::Readable,
                                                  QDir::Name);
    for (const QFileInfo &fi : files) {
        ReadResult rr = readEnvelopeFromFile(fi.absoluteFilePath());
        if (rr.status == ReadStatus::Ok) {
            const QString canonicalPath = filePathForKey(ns, rr.entry.key);
            if (!byKey.contains(rr.entry.key) || rr.entry.filePath == canonicalPath) {
                byKey.insert(rr.entry.key, std::move(rr.entry));
            }
        } else if (rr.status == ReadStatus::ParseError || rr.status == ReadStatus::IoError) {
            if (hadTransientError) *hadTransientError = true;
        }
    }

    result.reserve(byKey.size());
    for (auto it = byKey.begin(); it != byKey.end(); ++it) {
        result.push_back(std::move(it.value()));
    }
    std::sort(result.begin(), result.end(), [](const StoredEntry &a, const StoredEntry &b) {
        return a.key < b.key;
    });
    return result;
}

Value StorageManager::get(const QString &nsIn, const QString &key) {
    const QString ns = normalizeNamespace(nsIn);
    if (key.isEmpty()) {
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"exists", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"value", Value::null_()},
            {"updatedAtMs", Value::fromInt(0)},
            {"error", Value::fromString("Storage key must not be empty")},
        });
    }

    const QString expectedPath = filePathForKey(ns, key);
    ReadResult rr = readEnvelopeFromFile(expectedPath);
    if (rr.status == ReadStatus::NotFound) {
        // Fallback: support externally dropped *.json files whose envelope claims this key
        const auto entries = scanNamespaceDisk(ns);
        for (const auto &entry : entries) {
            if (entry.key == key) {
                rr.status = ReadStatus::Ok;
                rr.entry = entry;
                break;
            }
        }
    }

    if (rr.status == ReadStatus::Ok) {
        try {
            Value decoded = jsonToValue(rr.entry.value);
            return Value::fromSet({
                {"ok", Value::fromBool(true)},
                {"exists", Value::fromBool(true)},
                {"key", Value::fromString(key.toStdString())},
                {"namespace", Value::fromString(ns.toStdString())},
                {"value", std::move(decoded)},
                {"updatedAtMs", Value::fromInt(rr.entry.updatedAtMs)},
                {"error", Value::null_()},
            });
        } catch (const std::exception &e) {
            return Value::fromSet({
                {"ok", Value::fromBool(false)},
                {"exists", Value::fromBool(false)},
                {"key", Value::fromString(key.toStdString())},
                {"namespace", Value::fromString(ns.toStdString())},
                {"value", Value::null_()},
                {"updatedAtMs", Value::fromInt(0)},
                {"error", Value::fromString(e.what())},
            });
        }
    }

    if (rr.status == ReadStatus::NotFound) {
        return Value::fromSet({
            {"ok", Value::fromBool(true)},
            {"exists", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"value", Value::null_()},
            {"updatedAtMs", Value::fromInt(0)},
            {"error", Value::null_()},
        });
    }

    return Value::fromSet({
        {"ok", Value::fromBool(false)},
        {"exists", Value::fromBool(false)},
        {"key", Value::fromString(key.toStdString())},
        {"namespace", Value::fromString(ns.toStdString())},
        {"value", Value::null_()},
        {"updatedAtMs", Value::fromInt(0)},
        {"error", Value::fromString(rr.error.toStdString())},
    });
}

Value StorageManager::set(const QString &nsIn, const QString &key, const Value &value) {
    const QString ns = normalizeNamespace(nsIn);
    if (key.isEmpty()) {
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"updatedAtMs", Value::fromInt(0)},
            {"error", Value::fromString("Storage key must not be empty")},
        });
    }

    try {
        const QJsonValue jsonVal = valueToJson(value);
        const QByteArray canonicalJson = canonicalizeValueJson(jsonVal);
        const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();

        const QString dirPath = namespaceDir(ns);
        if (!QDir().mkpath(dirPath)) {
            throw std::runtime_error("failed to create storage directory: " + dirPath.toStdString());
        }

        const QString filePath = filePathForKey(ns, key);
        QJsonObject envelope;
        envelope.insert(QStringLiteral("format"), QString::fromLatin1(kEnvelopeFormat));
        envelope.insert(QStringLiteral("key"), key);
        envelope.insert(QStringLiteral("namespace"), ns);
        envelope.insert(QStringLiteral("updatedAtMs"), nowMs);
        envelope.insert(QStringLiteral("value"), jsonVal);

        const QByteArray bytes = QJsonDocument(envelope).toJson(QJsonDocument::Indented);
        const QByteArray fileHash = QCryptographicHash::hash(bytes, QCryptographicHash::Sha256);

        QSaveFile file(filePath);
        if (!file.open(QIODevice::WriteOnly)) {
            throw std::runtime_error(file.errorString().toStdString());
        }
        if (file.write(bytes) != bytes.size() || !file.commit()) {
            throw std::runtime_error(file.errorString().toStdString());
        }

        auto &snap = m_snapshots[ns];
        const bool hadOld = snap.contains(key);
        const bool valueChanged = !hadOld || (snap.value(key).canonicalValueJson != canonicalJson);

        StoredEntry entry{key, filePath, jsonVal, canonicalJson, fileHash, nowMs};
        snap.insert(key, entry);

        if (valueChanged) {
            queueLocalEvent(StorageChangeEvent{
                key,
                ns,
                true,
                jsonVal,
                nowMs,
                QStringLiteral("local"),
            });
        }

        return Value::fromSet({
            {"ok", Value::fromBool(true)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"updatedAtMs", Value::fromInt(nowMs)},
            {"error", Value::null_()},
        });
    } catch (const std::exception &e) {
        qWarning() << "undia: Storage.set failed for key" << key << ":" << e.what();
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"updatedAtMs", Value::fromInt(0)},
            {"error", Value::fromString(e.what())},
        });
    }
}

Value StorageManager::remove(const QString &nsIn, const QString &key) {
    const QString ns = normalizeNamespace(nsIn);
    if (key.isEmpty()) {
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"existed", Value::fromBool(false)},
            {"error", Value::fromString("Storage key must not be empty")},
        });
    }

    QString targetPath = filePathForKey(ns, key);
    if (!QFile::exists(targetPath)) {
        const auto entries = scanNamespaceDisk(ns);
        for (const auto &entry : entries) {
            if (entry.key == key) {
                targetPath = entry.filePath;
                break;
            }
        }
    }

    bool existed = QFile::exists(targetPath);
    if (existed && !QFile::remove(targetPath)) {
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"key", Value::fromString(key.toStdString())},
            {"namespace", Value::fromString(ns.toStdString())},
            {"existed", Value::fromBool(true)},
            {"error", Value::fromString("Failed to delete storage entry")},
        });
    }

    m_snapshots[ns].remove(key);
    if (existed) {
        queueLocalEvent(StorageChangeEvent{
            key,
            ns,
            false,
            QJsonValue(QJsonValue::Null),
            0,
            QStringLiteral("local"),
        });
    }

    return Value::fromSet({
        {"ok", Value::fromBool(true)},
        {"key", Value::fromString(key.toStdString())},
        {"namespace", Value::fromString(ns.toStdString())},
        {"existed", Value::fromBool(existed)},
        {"error", Value::null_()},
    });
}

Value StorageManager::list(const QString &nsIn, const QString &prefix, bool includeValues) {
    const QString ns = normalizeNamespace(nsIn);
    try {
        const auto allEntries = scanNamespaceDisk(ns);
        Value::List keys;
        Value::List entries;

        for (const auto &entry : allEntries) {
            if (!entry.key.startsWith(prefix)) continue;
            keys.push_back(Value::fromString(entry.key.toStdString()));
            if (includeValues) {
                entries.push_back(Value::fromSet({
                    {"key", Value::fromString(entry.key.toStdString())},
                    {"value", jsonToValue(entry.value)},
                    {"updatedAtMs", Value::fromInt(entry.updatedAtMs)},
                }));
            }
        }

        return Value::fromSet({
            {"ok", Value::fromBool(true)},
            {"namespace", Value::fromString(ns.toStdString())},
            {"prefix", Value::fromString(prefix.toStdString())},
            {"keys", Value::fromList(std::move(keys))},
            {"entries", Value::fromList(std::move(entries))},
            {"error", Value::null_()},
        });
    } catch (const std::exception &e) {
        return Value::fromSet({
            {"ok", Value::fromBool(false)},
            {"namespace", Value::fromString(ns.toStdString())},
            {"prefix", Value::fromString(prefix.toStdString())},
            {"keys", Value::fromList({})},
            {"entries", Value::fromList({})},
            {"error", Value::fromString(e.what())},
        });
    }
}

Value StorageManager::clear(const QString &nsIn, const QString &prefix) {
    const QString ns = normalizeNamespace(nsIn);
    const auto allEntries = scanNamespaceDisk(ns);
    qint64 removedCount = 0;

    for (const auto &entry : allEntries) {
        if (!entry.key.startsWith(prefix)) continue;
        if (QFile::remove(entry.filePath)) {
            ++removedCount;
            m_snapshots[ns].remove(entry.key);
            queueLocalEvent(StorageChangeEvent{
                entry.key,
                ns,
                false,
                QJsonValue(QJsonValue::Null),
                0,
                QStringLiteral("local"),
            });
        }
    }

    return Value::fromSet({
        {"ok", Value::fromBool(true)},
        {"namespace", Value::fromString(ns.toStdString())},
        {"prefix", Value::fromString(prefix.toStdString())},
        {"removedCount", Value::fromInt(removedCount)},
        {"error", Value::null_()},
    });
}

void StorageManager::updateWatchedNamespaces(const QSet<QString> &namespaces) {
    QSet<QString> normalized;
    for (const QString &ns : namespaces) {
        normalized.insert(normalizeNamespace(ns));
    }

    for (const QString &oldNs : m_watchedNamespaces) {
        if (!normalized.contains(oldNs)) {
            const QString dirPath = namespaceDir(oldNs);
            if (m_watcher.directories().contains(dirPath)) {
                m_watcher.removePath(dirPath);
            }
            m_dirToNamespace.remove(dirPath);
        }
    }

    for (const QString &ns : normalized) {
        if (!m_watchedNamespaces.contains(ns)) {
            const QString dirPath = namespaceDir(ns);
            QDir().mkpath(dirPath);
            rescanNamespace(ns, /*emitExternal=*/false);
            m_dirToNamespace.insert(dirPath, ns);
            if (!m_watcher.directories().contains(dirPath)) {
                m_watcher.addPath(dirPath);
            }
        }
    }

    m_watchedNamespaces = std::move(normalized);
}

std::vector<StorageChangeEvent> StorageManager::initialMatches(const QString &nsIn,
                                                               bool hasKey,
                                                               const QString &key,
                                                               const QString &prefix) {
    const QString ns = normalizeNamespace(nsIn);
    const auto diskEntries = scanNamespaceDisk(ns);
    std::vector<StorageChangeEvent> events;

    if (hasKey) {
        for (const auto &entry : diskEntries) {
            if (entry.key == key) {
                events.push_back(StorageChangeEvent{
                    entry.key,
                    ns,
                    true,
                    entry.value,
                    entry.updatedAtMs,
                    QStringLiteral("initial"),
                });
                return events;
            }
        }
        events.push_back(StorageChangeEvent{
            key,
            ns,
            false,
            QJsonValue(QJsonValue::Null),
            0,
            QStringLiteral("initial"),
        });
        return events;
    }

    for (const auto &entry : diskEntries) {
        if (entry.key.startsWith(prefix)) {
            events.push_back(StorageChangeEvent{
                entry.key,
                ns,
                true,
                entry.value,
                entry.updatedAtMs,
                QStringLiteral("initial"),
            });
        }
    }
    return events;
}

void StorageManager::onDirectoryChanged(const QString &path) {
    const QString ns = m_dirToNamespace.value(path);
    if (ns.isEmpty()) return;
    m_dirtyNamespaces.insert(ns);
    m_watcherDebounce.start();
}

void StorageManager::processDirtyNamespaces() {
    const QSet<QString> dirty = std::move(m_dirtyNamespaces);
    m_dirtyNamespaces.clear();

    for (const QString &ns : dirty) {
        rescanNamespace(ns, /*emitExternal=*/true);
    }
}

void StorageManager::rescanNamespace(const QString &ns, bool emitExternal) {
    bool hadTransientError = false;
    const auto diskEntries = scanNamespaceDisk(ns, &hadTransientError);

    auto &oldSnap = m_snapshots[ns];
    QHash<QString, StoredEntry> newSnap;
    std::vector<StorageChangeEvent> events;

    for (const auto &entry : diskEntries) {
        newSnap.insert(entry.key, entry);
        if (!emitExternal) continue;

        auto oldIt = oldSnap.constFind(entry.key);
        if (oldIt == oldSnap.constEnd()) {
            events.push_back(StorageChangeEvent{
                entry.key,
                ns,
                true,
                entry.value,
                entry.updatedAtMs,
                QStringLiteral("external"),
            });
        } else if (oldIt->fileHash != entry.fileHash) {
            // Only notify if logical value changed (suppresses self-writes and metadata-only touches)
            if (oldIt->canonicalValueJson != entry.canonicalValueJson) {
                events.push_back(StorageChangeEvent{
                    entry.key,
                    ns,
                    true,
                    entry.value,
                    entry.updatedAtMs,
                    QStringLiteral("external"),
                });
            }
        }
    }

    // Detect deletions (only if not transiently unreadable mid-write)
    for (auto it = oldSnap.constBegin(); it != oldSnap.constEnd(); ++it) {
        if (!newSnap.contains(it.key())) {
            if (hadTransientError && QFile::exists(it.value().filePath)) {
                // Keep previous snapshot while retrying external partial write
                newSnap.insert(it.key(), it.value());
            } else if (emitExternal) {
                events.push_back(StorageChangeEvent{
                    it.key(),
                    ns,
                    false,
                    QJsonValue(QJsonValue::Null),
                    0,
                    QStringLiteral("external"),
                });
            }
        }
    }

    oldSnap = std::move(newSnap);

    if (hadTransientError) {
        const int retries = m_retryCounts.value(ns, 0);
        if (retries < 3) {
            m_retryCounts[ns] = retries + 1;
            m_dirtyNamespaces.insert(ns);
            m_watcherDebounce.start();
        } else {
            m_retryCounts.remove(ns);
            qWarning() << "undia: skipping unreadable JSON entry in storage namespace" << ns;
        }
    } else {
        m_retryCounts.remove(ns);
    }

    if (!events.empty()) {
        emit entriesChanged(events);
    }
}

void StorageManager::queueLocalEvent(StorageChangeEvent &&ev) {
    m_pendingLocalEvents.push_back(std::move(ev));
    if (!m_localFlushTimer.isActive()) {
        m_localFlushTimer.start();
    }
}

void StorageManager::flushLocalEvents() {
    if (m_pendingLocalEvents.empty()) return;
    std::vector<StorageChangeEvent> batch = std::move(m_pendingLocalEvents);
    m_pendingLocalEvents.clear();
    emit entriesChanged(batch);
}
