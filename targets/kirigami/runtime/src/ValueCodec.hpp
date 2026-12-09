
#pragma once

#include <stdexcept>
#include <QCborValue>
#include <QJsonArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QString>
#include "wechselbalg.hpp"

inline QJsonValue valueToJson(const Value &v) {
    v.force();
    switch (v.type) {
    case Value::Type::Null:
        return QJsonValue(QJsonValue::Null);
    case Value::Type::Bool:
        return QJsonValue(v.asBool());
    case Value::Type::Int:
        return QJsonValue(static_cast<qint64>(v.asInt()));
    case Value::Type::Float:
        return QJsonValue(v.asFloat());
    case Value::Type::String:
        return QJsonValue(QString::fromStdString(v.asString()));
    case Value::Type::List: {
        QJsonArray arr;
        for (const auto &item : v.asList()) {
            arr.append(valueToJson(item));
        }
        return arr;
    }
    case Value::Type::Set: {
        QJsonObject obj;
        for (const auto &kv : v.asSet()) {
            obj.insert(QString::fromStdString(kv.first), valueToJson(kv.second));
        }
        return obj;
    }
    default:
        throw std::runtime_error("cannot serialize non-data value (e.g. function) to storage");
    }
}

inline Value jsonToValue(const QJsonValue &jv) {
    const QCborValue cv = QCborValue::fromJsonValue(jv);
    if (cv.isNull() || cv.isUndefined()) return Value::null_();
    if (cv.isBool()) return Value::fromBool(cv.toBool());
    if (cv.isInteger()) return Value::fromInt(cv.toInteger());
    if (cv.isDouble()) return Value::fromFloat(cv.toDouble());
    if (cv.isString()) return Value::fromString(cv.toString().toStdString());
    if (cv.isArray()) {
        Value::List list;
        const QJsonArray arr = jv.toArray();
        for (const auto &item : arr) {
            list.push_back(jsonToValue(item));
        }
        return Value::fromList(std::move(list));
    }
    if (cv.isMap()) {
        Value::Set set;
        const QJsonObject obj = jv.toObject();
        for (auto it = obj.constBegin(); it != obj.constEnd(); ++it) {
            set[it.key().toStdString()] = jsonToValue(it.value());
        }
        return Value::fromSet(std::move(set));
    }
    return Value::null_();
}

