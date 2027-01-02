#include "AppBridge.hpp"
#include "ValueCodec.hpp"
#include "app_interface.hpp"

#include <algorithm>
#include <bit>
#include <cstdlib>
#include <dlfcn.h>
#include <limits>
#include <stdexcept>
#include <QCoreApplication>
#include <QDebug>
#include <QFileInfo>
#include <QRandomGenerator>
#include <QSet>
#include <QTimer>

static QVariant toVariant(const Value &v) {
    v.force();
    switch (v.type) {
    case Value::Type::Null:   return QVariant();
    case Value::Type::Bool:   return v.asBool();
    case Value::Type::Int:    return static_cast<qint64>(v.asInt());
    case Value::Type::Float:  return v.asFloat();
    case Value::Type::String: return QString::fromStdString(v.asString());
    case Value::Type::List: {
        QVariantList list;
        for (const auto &item : v.asList()) list.append(toVariant(item));
        return list;
    }
    case Value::Type::Set: {
        QVariantMap map;
        for (const auto &kv : v.asSet()) map[QString::fromStdString(kv.first)] = toVariant(kv.second);
        return map;
    }
    default: return QVariant();
    }
}

static Value fromVariant(const QVariant &v) {
    if (!v.isValid() || v.isNull()) return Value::null_();
    switch (v.typeId()) {
    case QMetaType::Bool:
        return Value::fromBool(v.toBool());
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
        return Value::fromInt(v.toLongLong());
    case QMetaType::Float:
    case QMetaType::Double:
        return Value::fromFloat(v.toDouble());
    case QMetaType::QString:
        return Value::fromString(v.toString().toStdString());
    case QMetaType::QVariantList: {
        Value::List list;
        for (const auto &item : v.toList()) list.push_back(fromVariant(item));
        return Value::fromList(std::move(list));
    }
    case QMetaType::QVariantMap: {
        Value::Set set;
        const QVariantMap map = v.toMap();
        for (auto it = map.cbegin(); it != map.cend(); ++it) {
            set[it.key().toStdString()] = fromVariant(it.value());
        }
        return Value::fromSet(std::move(set));
    }
    default:
        return Value::fromString(v.toString().toStdString());
    }
}

static QString getString(const Value &set, const std::string &key, const QString &def) {
    set.force();
    if (!set.isSet() || !set.hasAttr(key)) return def;
    Value v = set[key];
    v.force();
    return v.isString() ? QString::fromStdString(v.asString()) : def;
}

static bool getBool(const Value &set, const std::string &key, bool def) {
    set.force();
    if (!set.isSet() || !set.hasAttr(key)) return def;
    Value v = set[key];
    v.force();
    return (v.type == Value::Type::Bool) ? v.asBool() : def;
}

static QVariantMap errorTree(const QString &msg) {
    QVariantMap props;
    props[QStringLiteral("text")] = msg;
    QVariantMap node;
    node[QStringLiteral("component")] = QStringLiteral("Text");
    node[QStringLiteral("props")] = props;
    node[QStringLiteral("children")] = QVariantList();
    return node;
}

struct LoadedApp {
    void *handle;
    const Value *meta;
    const Value *init;
    const Value *reactive;
};

static const LoadedApp &loadApp() {
    static LoadedApp app = []() -> LoadedApp {
        const char *path = std::getenv("UNDIA_APP_LIB");
        if (!path || !*path) {
            throw std::runtime_error("UNDIA_APP_LIB environment variable is not set");
        }

        dlerror();
        void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
        if (!handle) {
            const char *err = dlerror();
            throw std::runtime_error(std::string("dlopen failed for ") + path + ": "
                                     + (err ? err : "unknown error"));
        }

        auto lookup = [&](const char *sym) -> const Value * {
            dlerror();
            void *ptr = dlsym(handle, sym);
            const char *err = dlerror();
            if (err || !ptr) {
                throw std::runtime_error(std::string("dlsym failed for ") + sym + ": "
                                         + (err ? err : "null symbol"));
            }
            return static_cast<const Value *>(ptr);
        };

        // Itanium C++ ABI mangled names for UndiaApp::{meta, init, reactive}.
        return LoadedApp{
            handle,
            lookup("_ZN8UndiaApp4metaE"),
            lookup("_ZN8UndiaApp4initE"),
            lookup("_ZN8UndiaApp8reactiveE"),
        };
    }();
    return app;
}

AppBridge::AppBridge(QObject *parent) : QObject(parent) {
    connect(&m_storage, &StorageManager::entriesChanged,
            this, &AppBridge::onStorageEntriesChanged);

    try {
        const LoadedApp &app = loadApp();

        Value meta = *app.meta;
        m_title = getString(meta, "title", QStringLiteral("Undia App"));
        QCoreApplication::setApplicationName(getString(meta, "name", QStringLiteral("undia-app")));
        m_storage.initialize();

        m_reactiveFn = UndiaCore::_reactive(*app.reactive);

        const QStringList all = QCoreApplication::arguments();
        Value::List argList;
        for (int i = 1; i < all.size(); ++i) argList.push_back(Value::fromString(all[i].toStdString()));
        Value flags = Value::fromSet({
            {"executable_name", Value::fromString(QFileInfo(all.value(0)).fileName().toStdString())},
            {"args", Value::fromList(std::move(argList))},
            {"headless", Value::fromBool(false)},
        });

        Value init = *app.init;
        Value initResult = init(Value::fromSet({{"flags", flags}, {"target", Value::fromSet({})}}));
        initResult.force();

        Value state = initResult["state"];
        Frame frame = renderFrame(state);

        Value effect = Value::null_();
        if (initResult.hasAttr("effect")) {
            effect = initResult["effect"];
            effect.force();
            if (effect.isFunction()) effect = frame.value["resolveEffect"](effect);
        }

        commit(state, std::move(frame));
        runEffect(effect);
    } catch (const std::exception &e) {
        qCritical() << "undia: startup failed:" << e.what();
        m_tree = errorTree(QStringLiteral("Startup failed: ") + QString::fromUtf8(e.what()));
    }
}

AppBridge::Frame AppBridge::renderFrame(const Value &state) {
    Value result = m_reactiveFn(state);
    result.force();

    std::vector<Value> handlers;
    QVariantMap tree = convertNode(result["view"], handlers);

    std::vector<SubscriptionSpec> subs;
    if (result.hasAttr("subscriptions")) {
        subs = parseSubscriptions(result["subscriptions"]);
    }

    return Frame{result, tree, std::move(handlers), std::move(subs)};
}

QVariantMap AppBridge::convertNode(const Value &node, std::vector<Value> &handlers) {
    node.force();
    if (!node.isSet() || !node.hasAttr("component"))
        throw std::runtime_error("view contains something that is not a UI component");

    QVariantMap out;
    out[QStringLiteral("component")] = getString(node, "component", QString());

    QVariantMap props;
    Value p = node["props"];
    p.force();
    for (const auto &kv : p.asSet()) {
        const QString key = QString::fromStdString(kv.first);
        Value v = kv.second;
        v.force();
        if (v.isFunction())
            throw std::runtime_error("component prop '" + key.toStdString()
                                     + "' is a closure, but not declared as a handler");
        props[key] = toVariant(v);
    }
    out[QStringLiteral("props")] = props;

    QVariantMap handlerIds;
    Value hs = node["handlers"];
    hs.force();
    for (const auto &kv : hs.asSet()) {
        Value v = kv.second;
        v.force();
        handlerIds[QString::fromStdString(kv.first)] = static_cast<int>(handlers.size());
        handlers.push_back(v);
    }
    out[QStringLiteral("handlers")] = handlerIds;

    QVariantList children;
    Value ch = node["children"];
    ch.force();
    for (const auto &child : ch.asList()) children.append(convertNode(child, handlers));
    out[QStringLiteral("children")] = children;
    return out;
}

std::vector<AppBridge::SubscriptionSpec> AppBridge::parseSubscriptions(const Value &subsVal) {
    subsVal.force();
    if (subsVal.isNull()) return {};
    if (subsVal.type != Value::Type::List) {
        throw std::runtime_error("reactive.subscriptions must be a list");
    }

    std::vector<SubscriptionSpec> specs;
    QHash<QString, int> seenCounts;

    for (const auto &item : subsVal.asList()) {
        item.force();
        if (!item.isSet()) {
            throw std::runtime_error("subscription entry must be an attrset");
        }
        const QString provider = getString(item, "provider", QString());
        const QString type = getString(item, "type", QString());

        if (provider == QLatin1String("Storage") && type == QLatin1String("OnChange")) {
            if (!item.hasAttr("onChange")) {
                throw std::runtime_error("Sub.Storage requires an 'onChange' callback");
            }
            Value cb = item["onChange"];
            cb.force();
            if (!cb.isFunction()) {
                throw std::runtime_error("Sub.Storage 'onChange' must be a function");
            }

            QString ns = getString(item, "namespace", QStringLiteral("default"));
            if (ns.isEmpty()) ns = QStringLiteral("default");

            bool hasKey = false;
            QString key;
            if (item.hasAttr("key")) {
                Value kv = item["key"];
                kv.force();
                if (!kv.isNull()) {
                    if (!kv.isString()) {
                        throw std::runtime_error("Sub.Storage 'key' must be a string or null");
                    }
                    key = QString::fromStdString(kv.asString());
                    if (key.isEmpty()) {
                        throw std::runtime_error("Sub.Storage 'key' must not be empty");
                    }
                    hasKey = true;
                }
            }

            const QString prefix = getString(item, "prefix", QString());
            const bool emitInitial = getBool(item, "emitInitial", false);
            const bool includeLocal = getBool(item, "includeLocal", false);
            const QString customId = getString(item, "id", QString());

            const QString baseKey =
                !customId.isEmpty()
                    ? (QStringLiteral("Storage:OnChange:id:") + customId)
                    : (QStringLiteral("Storage:OnChange:") + ns + QLatin1Char(':')
                       + (hasKey ? (QStringLiteral("key:") + key)
                                 : (QStringLiteral("prefix:") + prefix)));

            const int occ = seenCounts.value(baseKey, 0);
            seenCounts[baseKey] = occ + 1;
            const QString subKey = baseKey + QLatin1Char('#') + QString::number(occ);

            specs.push_back(SubscriptionSpec{
                subKey,
                provider,
                type,
                ns,
                key,
                hasKey,
                prefix,
                emitInitial,
                includeLocal,
                cb,
            });
        } else if (provider == QLatin1String("Time") && type == QLatin1String("Every")) {
            if (!item.hasAttr("onTick")) {
                throw std::runtime_error("Sub.Time requires an 'onTick' callback");
            }
            Value cb = item["onTick"];
            cb.force();
            if (!cb.isFunction()) {
                throw std::runtime_error("Sub.Time 'onTick' must be a function");
            }
            if (!item.hasAttr("intervalMs")) {
                throw std::runtime_error("Sub.Time requires an 'intervalMs' number");
            }
            Value iv = item["intervalMs"];
            iv.force();
            if (iv.type != Value::Type::Int && iv.type != Value::Type::Float) {
                throw std::runtime_error("Sub.Time 'intervalMs' must be a number");
            }
            const qint64 intervalMs =
                iv.type == Value::Type::Int ? iv.asInt()
                                            : static_cast<qint64>(iv.asFloat());
            if (intervalMs <= 0) {
                throw std::runtime_error("Sub.Time 'intervalMs' must be positive");
            }
            if (intervalMs > std::numeric_limits<int>::max()) {
                throw std::runtime_error("Sub.Time 'intervalMs' exceeds QTimer's maximum supported interval");
            }

            const QString baseKey =
                QStringLiteral("Time:Every:") + QString::number(intervalMs);
            const int occ = seenCounts.value(baseKey, 0);
            seenCounts[baseKey] = occ + 1;

            SubscriptionSpec spec;
            spec.subKey = baseKey + QLatin1Char('#') + QString::number(occ);
            spec.provider = provider;
            spec.type = type;
            spec.callback = cb;
            spec.intervalMs = intervalMs;
            specs.push_back(std::move(spec));
        } else {
            qWarning() << "undia: subscription not supported:" << provider << type;
        }
    }

    return specs;
}

void AppBridge::commit(const Value &state, Frame &&frame) {
    QSet<QString> oldSubKeys;
    for (const auto &s : m_activeSubs) {
        oldSubKeys.insert(s.subKey);
    }

    m_state = state;
    if (frame.value.hasAttr("resolveEffect")) {
        m_resolveEffect = frame.value["resolveEffect"];
    }
    m_tree = std::move(frame.tree);
    m_handlers = std::move(frame.handlers);
    m_activeSubs = std::move(frame.subscriptions);

    QSet<QString> watchedNamespaces;
    std::vector<QString> newInitialSubKeys;
    for (const auto &s : m_activeSubs) {
        if (s.provider == QLatin1String("Storage") && s.type == QLatin1String("OnChange")) {
            watchedNamespaces.insert(s.ns);
            if (s.emitInitial && !oldSubKeys.contains(s.subKey)) {
                newInitialSubKeys.push_back(s.subKey);
            }
        }
    }
    m_storage.updateWatchedNamespaces(watchedNamespaces);

    syncTimeSubscriptions();

    emit treeChanged();

    if (!newInitialSubKeys.empty()) {
        QTimer::singleShot(0, this, [this, keys = std::move(newInitialSubKeys)]() {
            deliverInitialStorageSubscriptions(keys);
        });
    }
}

void AppBridge::dispatch(int handlerId, const QVariant &payload) {
    if (handlerId < 0 || handlerId >= static_cast<int>(m_handlers.size())) return;
    bool stateCommitted = false;
    try {
        Value handler = m_handlers[handlerId];
        Value arg = (!payload.isValid() || payload.isNull())
                        ? Value::fromSet({})
                        : fromVariant(payload);
        Value result = handler.isFunction() ? handler(arg) : handler;
        result.force();

        Value next = result["state"];
        Frame frame = renderFrame(next); // throws before anything is committed
        commit(next, std::move(frame));
        stateCommitted = true;

        if (result.hasAttr("effect")) {
            Value eff = result["effect"];
            eff.force();
            if (eff.isFunction() && m_resolveEffect.isFunction()) {
                eff = m_resolveEffect(eff);
            }
            runEffect(eff);
        }
    } catch (const std::exception &e) {
        if (stateCommitted)
            qWarning() << "undia: transition effect failed after state commit:" << e.what();
        else
            qWarning() << "undia: transition failed, keeping previous state:" << e.what();
        // Re-sync widgets that mirror state, especially after a rejected edit.
        emit treeChanged();
    }
}

void AppBridge::applyTransitionResult(const Value &resIn) {
    Value res = resIn;
    res.force();
    if (res.isFunction()) {
        res = res(m_state);
        res.force();
    }
    if (res.isSet() && res.hasAttr("state")) {
        Value next = res["state"];
        Frame frame = renderFrame(next);
        commit(next, std::move(frame));
        if (res.hasAttr("effect")) {
            Value nextEff = res["effect"];
            nextEff.force();
            if (nextEff.isFunction() && m_resolveEffect.isFunction()) {
                nextEff = m_resolveEffect(nextEff);
            }
            runEffect(nextEff);
        }
    }
}

void AppBridge::runEffect(const Value &effect) {
    effect.force();
    if (effect.isNull() || !effect.isSet() || !effect.hasAttr("type")) return;
    const QString type = getString(effect, "type", QString());
    if (type == QLatin1String("Noop")) return;

    if (type == QLatin1String("Batch")) {
        if (!effect.hasAttr("effects")) return;
        Value list = effect["effects"];
        list.force();
        for (const auto &sub : list.asList()) {
            Value subEff = sub;
            subEff.force();
            if (subEff.isFunction() && m_resolveEffect.isFunction()) {
                subEff = m_resolveEffect(subEff);
            }
            runEffect(subEff);
        }
        return;
    }

    if (type == QLatin1String("RandomInt")) {
        Value minValue = Value::fromInt(1);
        if (effect.hasAttr("min")) minValue = effect["min"];
        minValue.force();
        Value maxValue = Value::fromInt(2147483646);
        if (effect.hasAttr("max")) maxValue = effect["max"];
        maxValue.force();

        const qint64 minVal = minValue.asInt();
        const qint64 maxVal = maxValue.asInt();
        const qint64 lo = std::min(minVal, maxVal);
        const qint64 hi = std::max(minVal, maxVal);
        const quint64 span = static_cast<quint64>(hi) - static_cast<quint64>(lo) + 1ULL;
        const quint64 rnd = QRandomGenerator::global()->generate64();
        const quint64 offset = span == 0 ? rnd : rnd % span;
        const quint64 generatedBits = static_cast<quint64>(lo) + offset;
        const qint64 generated = std::bit_cast<qint64>(generatedBits);

        if (!effect.hasAttr("onResult")) return;
        Value cb = effect["onResult"];
        cb.force();
        if (!cb.isFunction()) return;

        applyTransitionResult(cb(Value::fromInt(generated)));
        return;
    }

    auto invokeOptionalCallback = [&](const Value &resPayload) {
        if (!effect.hasAttr("onResult")) return;
        Value cb = effect["onResult"];
        cb.force();
        if (cb.isNull() || !cb.isFunction()) return;
        applyTransitionResult(cb(resPayload));
    };

    if (type == QLatin1String("StorageGet")) {
        const QString ns = getString(effect, "namespace", QStringLiteral("default"));
        const QString key = getString(effect, "key", QString());
        invokeOptionalCallback(m_storage.get(ns, key));
        return;
    }

    if (type == QLatin1String("StorageSet")) {
        const QString ns = getString(effect, "namespace", QStringLiteral("default"));
        const QString key = getString(effect, "key", QString());
        Value val = effect.hasAttr("value") ? effect["value"] : Value::null_();
        invokeOptionalCallback(m_storage.set(ns, key, val));
        return;
    }

    if (type == QLatin1String("StorageRemove")) {
        const QString ns = getString(effect, "namespace", QStringLiteral("default"));
        const QString key = getString(effect, "key", QString());
        invokeOptionalCallback(m_storage.remove(ns, key));
        return;
    }

    if (type == QLatin1String("StorageList")) {
        const QString ns = getString(effect, "namespace", QStringLiteral("default"));
        const QString prefix = getString(effect, "prefix", QString());
        const bool includeValues = getBool(effect, "includeValues", false);
        invokeOptionalCallback(m_storage.list(ns, prefix, includeValues));
        return;
    }

    if (type == QLatin1String("StorageClear")) {
        const QString ns = getString(effect, "namespace", QStringLiteral("default"));
        const QString prefix = getString(effect, "prefix", QString());
        invokeOptionalCallback(m_storage.clear(ns, prefix));
        return;
    }

    if (type == QLatin1String("TimeAfter")) {
        if (!effect.hasAttr("delayMs")) return;
        Value d = effect["delayMs"];
        d.force();
        if (d.type != Value::Type::Int && d.type != Value::Type::Float) {
            qWarning() << "undia: TimeAfter 'delayMs' must be a number";
            return;
        }
        const qint64 delayMs =
            d.type == Value::Type::Int ? d.asInt() : static_cast<qint64>(d.asFloat());
        if (delayMs < 0) {
            qWarning() << "undia: TimeAfter 'delayMs' must not be negative";
            return;
        }
        if (delayMs > std::numeric_limits<int>::max()) {
            qWarning() << "undia: TimeAfter 'delayMs' exceeds QTimer's maximum supported interval";
            return;
        }

        if (!effect.hasAttr("onResult")) return;
        Value cb = effect["onResult"];
        cb.force();
        if (cb.isNull() || !cb.isFunction()) return;

        // Asynchronous by design: the callback runs on a later event-loop
        // turn, so applyTransitionResult injects the then-current m_state.
        QTimer::singleShot(static_cast<int>(delayMs), this, [this, cb]() {
            try {
                applyTransitionResult(cb(Value::fromSet({})));
            } catch (const std::exception &e) {
                qWarning() << "undia: TimeAfter callback failed:" << e.what();
            }
        });
        return;
    }

    qWarning() << "undia: effect not supported:" << type;
}

void AppBridge::syncTimeSubscriptions() {
    // Keep one QTimer per active Time/Every subscription, keyed by subKey.
    // A subKey encodes the interval, so a changed interval means a new key:
    // the old timer is stopped and removed, the new one starts fresh.
    QSet<QString> activeKeys;
    for (const auto &s : m_activeSubs) {
        if (s.provider != QLatin1String("Time") || s.type != QLatin1String("Every"))
            continue;
        activeKeys.insert(s.subKey);
        if (m_timeTimers.contains(s.subKey))
            continue;

        QTimer *timer = new QTimer(this);
        timer->setInterval(static_cast<int>(s.intervalMs));
        const QString key = s.subKey;
        connect(timer, &QTimer::timeout, this, [this, key]() {
            auto it = std::find_if(m_activeSubs.begin(), m_activeSubs.end(),
                                   [&](const SubscriptionSpec &sp) { return sp.subKey == key; });
            if (it == m_activeSubs.end())
                return; // unsubscribed between commit and timeout
            try {
                Value cb = it->callback;
                applyTransitionResult(cb(Value::fromSet({})));
            } catch (const std::exception &e) {
                qWarning() << "undia: time subscription callback failed:" << e.what();
            }
        });
        timer->start();
        m_timeTimers.insert(s.subKey, timer);
    }

    for (auto it = m_timeTimers.begin(); it != m_timeTimers.end();) {
        if (!activeKeys.contains(it.key())) {
            it.value()->stop();
            it.value()->deleteLater();
            it = m_timeTimers.erase(it);
        } else {
            ++it;
        }
    }
}

void AppBridge::dispatchStorageEvent(const std::vector<QString> &subKeys,
                                     const StorageChangeEvent &ev) {
    if (subKeys.empty()) return;

    Value payload = Value::fromSet({
        {"key", Value::fromString(ev.key.toStdString())},
        {"namespace", Value::fromString(ev.ns.toStdString())},
        {"exists", Value::fromBool(ev.exists)},
        {"value", ev.exists ? jsonToValue(ev.value) : Value::null_()},
        {"updatedAtMs", Value::fromInt(ev.updatedAtMs)},
        {"source", Value::fromString(ev.source.toStdString())},
    });

    for (const QString &subKey : subKeys) {
        auto it = std::find_if(m_activeSubs.begin(), m_activeSubs.end(),
                               [&](const SubscriptionSpec &s) { return s.subKey == subKey; });
        if (it == m_activeSubs.end()) continue; // unsubscribed by an earlier callback

        try {
            Value cb = it->callback;
            applyTransitionResult(cb(payload));
        } catch (const std::exception &e) {
            qWarning() << "undia: storage subscription callback failed:" << e.what();
        }
    }
}

void AppBridge::deliverInitialStorageSubscriptions(const std::vector<QString> &subKeys) {
    for (const QString &subKey : subKeys) {
        auto it = std::find_if(m_activeSubs.begin(), m_activeSubs.end(),
                               [&](const SubscriptionSpec &s) { return s.subKey == subKey; });
        if (it == m_activeSubs.end()) continue;

        const auto initialEvents =
            m_storage.initialMatches(it->ns, it->hasKey, it->key, it->prefix);
        for (const auto &ev : initialEvents) {
            dispatchStorageEvent({subKey}, ev);
        }
    }
}

void AppBridge::onStorageEntriesChanged(const std::vector<StorageChangeEvent> &events) {
    for (const auto &ev : events) {
        std::vector<QString> targetSubKeys;
        for (const auto &sub : m_activeSubs) {
            if (sub.provider != QLatin1String("Storage") || sub.type != QLatin1String("OnChange"))
                continue;
            if (sub.ns != ev.ns) continue;
            if (sub.hasKey ? (ev.key != sub.key) : (!ev.key.startsWith(sub.prefix))) continue;
            if (ev.source == QLatin1String("local") && !sub.includeLocal) continue;
            targetSubKeys.push_back(sub.subKey);
        }
        dispatchStorageEvent(targetSubKeys, ev);
    }
}
