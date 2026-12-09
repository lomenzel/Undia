#pragma once

#include <vector>
#include <QByteArray>
#include <QFileSystemWatcher>
#include <QHash>
#include <QJsonValue>
#include <QObject>
#include <QSet>
#include <QString>
#include <QTimer>
#include "wechselbalg.hpp"

struct StorageChangeEvent {
    QString key;
    QString ns;
    bool exists = false;
    QJsonValue value;
    qint64 updatedAtMs = 0;
    QString source; // "initial", "local", or "external"
};

class StorageManager : public QObject {
    Q_OBJECT

public:
    explicit StorageManager(QObject *parent = nullptr);

    void initialize(const QString &rootOverride = QString());

    Value get(const QString &ns, const QString &key);
    Value set(const QString &ns, const QString &key, const Value &value);
    Value remove(const QString &ns, const QString &key);
    Value list(const QString &ns, const QString &prefix, bool includeValues);
    Value clear(const QString &ns, const QString &prefix);

    void updateWatchedNamespaces(const QSet<QString> &namespaces);
    std::vector<StorageChangeEvent> initialMatches(const QString &ns,
                                                   bool hasKey,
                                                   const QString &key,
                                                   const QString &prefix);

signals:
    void entriesChanged(const std::vector<StorageChangeEvent> &events);

private slots:
    void onDirectoryChanged(const QString &path);
    void processDirtyNamespaces();
    void flushLocalEvents();

private:
    struct StoredEntry {
        QString key;
        QString filePath;
        QJsonValue value;
        QByteArray canonicalValueJson;
        QByteArray fileHash;
        qint64 updatedAtMs = 0;
    };

    enum class ReadStatus {
        Ok,
        NotFound,
        NotUndiaFormat,
        ParseError,
        IoError,
    };

    struct ReadResult {
        ReadStatus status = ReadStatus::NotFound;
        StoredEntry entry;
        QString error;
    };

    QString ensureRootDir();
    QString normalizeNamespace(const QString &ns) const;
    QString namespaceDir(const QString &ns);
    QString filePathForKey(const QString &ns, const QString &key);
    ReadResult readEnvelopeFromFile(const QString &filePath) const;
    std::vector<StoredEntry> scanNamespaceDisk(const QString &ns, bool *hadTransientError = nullptr);
    void rescanNamespace(const QString &ns, bool emitExternal);
    void queueLocalEvent(StorageChangeEvent &&ev);

    QString m_rootDir;
    QFileSystemWatcher m_watcher;
    QTimer m_watcherDebounce;
    QTimer m_localFlushTimer;

    QHash<QString, QString> m_dirToNamespace;
    QSet<QString> m_watchedNamespaces;
    QSet<QString> m_dirtyNamespaces;
    QHash<QString, int> m_retryCounts;

    // namespace -> (key -> StoredEntry)
    QHash<QString, QHash<QString, StoredEntry>> m_snapshots;
    std::vector<StorageChangeEvent> m_pendingLocalEvents;
};
