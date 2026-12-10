#pragma once

#include <vector>
#include <QObject>
#include <QString>
#include <QVariantMap>
#include <QHash>
#include <QtQml/qqmlregistration.h>
#include "StorageManager.hpp"
#include "wechselbalg.hpp"

class QTimer;

class AppBridge : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString title READ title CONSTANT)
    Q_PROPERTY(QVariantMap tree READ tree NOTIFY treeChanged)

public:
    explicit AppBridge(QObject *parent = nullptr);

    QString title() const { return m_title; }
    QVariantMap tree() const { return m_tree; }

    // Called by QML with a handler id from a node's handlers map (onClick, onChange, ...).
    Q_INVOKABLE void dispatch(int handlerId, const QVariant &payload = QVariant());

signals:
    void treeChanged();

private slots:
    void onStorageEntriesChanged(const std::vector<StorageChangeEvent> &events);

private:
    struct SubscriptionSpec {
        QString subKey;
        QString provider;
        QString type;
        QString ns;
        QString key;
        bool hasKey = false;
        QString prefix;
        bool emitInitial = false;
        bool includeLocal = false;
        Value callback;
        qint64 intervalMs = 0; // Time/Every only
    };

    // Everything derived from one state. Built completely before anything is committed.
    struct Frame {
        Value value;                              // result of reactive(state)
        QVariantMap tree;                         // view converted for QML
        std::vector<Value> handlers;              // handler id == index
        std::vector<SubscriptionSpec> subscriptions;
    };

    Frame renderFrame(const Value &state);
    QVariantMap convertNode(const Value &node, std::vector<Value> &handlers);
    std::vector<SubscriptionSpec> parseSubscriptions(const Value &subsVal);
    void commit(const Value &state, Frame &&frame);
    void runEffect(const Value &effect);
    void applyTransitionResult(const Value &resIn);
    void deliverInitialStorageSubscriptions(const std::vector<QString> &subKeys);
    void dispatchStorageEvent(const std::vector<QString> &subKeys, const StorageChangeEvent &ev);
    void syncTimeSubscriptions();

    QString m_title;
    Value m_state;
    Value m_reactiveFn;
    Value m_resolveEffect;
    QVariantMap m_tree;
    std::vector<Value> m_handlers;
    std::vector<SubscriptionSpec> m_activeSubs;
    QHash<QString, QTimer *> m_timeTimers;
    StorageManager m_storage;
};
