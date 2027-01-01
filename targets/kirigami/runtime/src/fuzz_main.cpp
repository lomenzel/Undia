#include "AppBridge.hpp"

#include <QCoreApplication>
#include <QDebug>
#include <QEvent>
#include <QMetaType>
#include <QMessageLogContext>
#include <QRegularExpression>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariant>
#include <QVariantList>
#include <QVariantMap>
#include <QtGlobal>

#include <algorithm>
#include <cmath>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <iostream>
#include <limits>
#include <random>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include <signal.h>
#include <unistd.h>

namespace {

struct Options {
    quint64 steps = 50;
    quint64 seed = 42;
};

struct Action {
    QString component;
    QVariantMap props;
    QString handlerName;
    int handlerId = -1;
    QString location;
};

struct TraceEntry {
    quint64 step;
    QString component;
    QString handlerName;
    QVariant payload;
    QString location;
};

struct Diagnostic {
    QtMsgType type;
    QString message;
};

struct NumericRange {
    double from = 0;
    double to = 100;
    double step = 1;
    QVariant fromValue;
    QVariant toValue;
};

std::vector<Diagnostic> g_diagnostics;
std::vector<TraceEntry> g_trace;
std::vector<std::string> g_traceLines;
std::set<std::string> g_handlersSeen;
std::string g_crashHeader;
quint64 g_seed = 42;
quint64 g_steps = 50;
quint64 g_currentStep = 0;
QString g_appName;
QtMessageHandler g_previousMessageHandler = nullptr;

constexpr int kCrashSignals[] = {SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGABRT};

std::string utf8(const QString &value) {
    return value.toUtf8().toStdString();
}

QString quoteNixString(const QString &value) {
    QString result = QStringLiteral("\"");
    for (const QChar ch : value) {
        switch (ch.unicode()) {
        case '\\':
            result += QStringLiteral("\\\\");
            break;
        case '"':
            result += QStringLiteral("\\\"");
            break;
        case '\n':
            result += QStringLiteral("\\n");
            break;
        case '\r':
            result += QStringLiteral("\\r");
            break;
        case '\t':
            result += QStringLiteral("\\t");
            break;
        default:
            result += ch;
        }
    }
    result += QLatin1Char('"');
    return result;
}

QString formatNixKey(const QString &key) {
    static const QRegularExpression identifier(
        QStringLiteral("^[A-Za-z_][A-Za-z0-9_'-]*$"));
    return identifier.match(key).hasMatch() ? key : quoteNixString(key);
}

QString formatNixValue(const QVariant &value) {
    if (!value.isValid() || value.isNull())
        return QStringLiteral("(no argument)");

    switch (value.typeId()) {
    case QMetaType::QString:
        return quoteNixString(value.toString());
    case QMetaType::Bool:
        return value.toBool() ? QStringLiteral("true") : QStringLiteral("false");
    case QMetaType::Int:
        return QString::number(value.toInt());
    case QMetaType::UInt:
        return QString::number(value.toUInt());
    case QMetaType::LongLong:
        return QString::number(value.toLongLong());
    case QMetaType::ULongLong:
        return QString::number(value.toULongLong());
    case QMetaType::Float:
    case QMetaType::Double:
        return QString::number(value.toDouble(), 'g', 17);
    case QMetaType::QVariantList: {
        QStringList entries;
        for (const QVariant &item : value.toList())
            entries.append(formatNixValue(item));
        if (entries.isEmpty())
            return QStringLiteral("[ ]");
        return QStringLiteral("[ ") + entries.join(QStringLiteral(" ")) + QStringLiteral(" ]");
    }
    case QMetaType::QVariantMap: {
        QStringList entries;
        const QVariantMap map = value.toMap();
        for (auto it = map.cbegin(); it != map.cend(); ++it) {
            entries.append(formatNixKey(it.key()) + QStringLiteral(" = ")
                           + formatNixValue(it.value()) + QStringLiteral(";"));
        }
        if (entries.isEmpty())
            return QStringLiteral("{ }");
        return QStringLiteral("{ ") + entries.join(QStringLiteral(" ")) + QStringLiteral(" }");
    }
    default:
        return QStringLiteral("<%1>").arg(
            value.typeName() ? QString::fromLatin1(value.typeName()) : QStringLiteral("unknown"));
    }
}

QString formatNixPayload(const QVariant &value) {
    QString result = formatNixValue(value);
    if (value.isValid() && !value.isNull() && value.typeId() == QMetaType::QString)
        result += QStringLiteral(" (string)");
    return result;
}

QString cleanTransitionError(const QString &reason) {
    const QString prefix = QStringLiteral(
        "undia: transition failed, keeping previous state: ");
    if (reason.startsWith(prefix))
        return reason.mid(prefix.size());
    return reason;
}

std::string traceLine(const TraceEntry &entry) {
    std::ostringstream out;
    out << "  step=" << entry.step
        << " component=" << utf8(entry.component)
        << " location=" << utf8(entry.location)
        << " handler=" << utf8(entry.handlerName)
        << " input=" << utf8(formatNixPayload(entry.payload));
    return out.str();
}

const char *messageTypeName(QtMsgType type) {
    switch (type) {
    case QtDebugMsg:
        return "debug";
    case QtInfoMsg:
        return "info";
    case QtWarningMsg:
        return "warning";
    case QtCriticalMsg:
        return "critical";
    case QtFatalMsg:
        return "fatal";
    }
    return "unknown";
}

void printFailure(quint64 step, const QString &reason) {
    const QString cleanReason = cleanTransitionError(reason);
    std::cerr << "fuzz: seed=" << g_seed << " step=" << step << "\n";
    if (!cleanReason.isEmpty())
        std::cerr << "fuzz: " << utf8(cleanReason) << "\n";

    for (const auto &diagnostic : g_diagnostics) {
        const QString diagnosticReason = cleanTransitionError(diagnostic.message);
        if (diagnosticReason == cleanReason)
            continue;
        std::cerr << "fuzz: diagnostic (" << messageTypeName(diagnostic.type) << "): "
                  << utf8(diagnosticReason) << "\n";
    }

    std::cerr << "fuzz: action trace (" << g_traceLines.size() << " entries):\n";
    if (g_traceLines.empty())
        std::cerr << "  <empty>\n";
    for (const auto &line : g_traceLines)
        std::cerr << line << "\n";

    // Nix shows only the tail of a failed build log. Keep the actionable
    // summary last, after the full trace for `nix log` users.
    std::cerr << "\n=== Undia automatic smoke test failed ===\n";
    std::cerr << "Undia ";
    if (!g_appName.isEmpty())
        std::cerr << "app " << utf8(g_appName) << " ";
    std::cerr << "ran a deterministic interaction test (seed=" << g_seed
              << ", step=" << step << ")";
    if (!g_trace.empty())
        std::cerr << " and a UI handler threw an error";
    std::cerr << ".\n\n";

    if (g_trace.empty()) {
        std::cerr << "  Location: startup/view validation\n";
    } else {
        const TraceEntry &entry = g_trace.back();
        std::cerr << "  Location: " << utf8(entry.location) << "\n";
        std::cerr << "  Handler: " << utf8(entry.handlerName) << "\n";
        std::cerr << "  Input: " << utf8(formatNixPayload(entry.payload)) << "\n";
    }
    std::cerr << "  Error: "
              << utf8(cleanReason.isEmpty() ? QStringLiteral("unknown error") : cleanReason)
              << "\n\n";
    std::cerr << "Note: This checks that UI handlers don't crash on edge-case inputs during checkPhase.\n"
              << "  • If pure Nix evaluates this handler fine, it may be a wechselbalg/runtime bug.\n"
              << "  • Skip this check: <app>.overrideAttrs { doCheck = false; }\n"
              << "  • Re-run full log: undia-kirigami-fuzz --steps " << g_steps
              << " --seed " << g_seed << "\n";
    std::cerr.flush();
}

int fail(quint64 step, const QString &reason) {
    printFailure(step, reason);
    return 1;
}

class CrashSignalBlocker {
public:
    CrashSignalBlocker() {
        sigemptyset(&m_blocked);
        for (int signal : kCrashSignals)
            sigaddset(&m_blocked, signal);
        sigprocmask(SIG_BLOCK, &m_blocked, &m_previous);
    }

    ~CrashSignalBlocker() {
        sigprocmask(SIG_SETMASK, &m_previous, nullptr);
    }

private:
    sigset_t m_blocked{};
    sigset_t m_previous{};
};

std::string crashHeader(quint64 step) {
    return "fuzz: seed=" + std::to_string(g_seed) + " step=" + std::to_string(step) + "\n";
}

void setCrashHeader(quint64 step) {
    CrashSignalBlocker blocker;
    g_crashHeader = crashHeader(step);
}

void writeStderr(const char *data, size_t size) {
    while (size > 0) {
        const ssize_t written = write(STDERR_FILENO, data, size);
        if (written <= 0)
            return;
        data += written;
        size -= static_cast<size_t>(written);
    }
}

void crashHandler(int) {
    static const char message[] = "\nfuzz: crash; seed/step and action trace follow\n";
    writeStderr(message, sizeof(message) - 1);
    writeStderr(g_crashHeader.data(), g_crashHeader.size());
    if (g_traceLines.empty()) {
        static const char empty[] = "  <empty>\n";
        writeStderr(empty, sizeof(empty) - 1);
    }
    for (const auto &line : g_traceLines) {
        writeStderr(line.data(), line.size());
        writeStderr("\n", 1);
    }
    _Exit(1);
}

void installCrashHandlers() {
    struct sigaction action {};
    action.sa_handler = crashHandler;
    sigemptyset(&action.sa_mask);
    action.sa_flags = 0;
    for (int signal : kCrashSignals)
        sigaction(signal, &action, nullptr);
}

void messageHandler(QtMsgType type, const QMessageLogContext &context, const QString &message) {
    const bool isUndiaDiagnostic = message.startsWith(QStringLiteral("undia:"));
    const bool isFailureType = type == QtWarningMsg || type == QtCriticalMsg || type == QtFatalMsg;

    if (isUndiaDiagnostic && isFailureType) {
        g_diagnostics.push_back(Diagnostic{type, message});
        if (type == QtFatalMsg) {
            printFailure(g_currentStep, message);
            std::_Exit(1);
        }
        return;
    }

    if (type == QtFatalMsg) {
        printFailure(g_currentStep, message);
        std::_Exit(1);
    }

    if (g_previousMessageHandler)
        g_previousMessageHandler(type, context, message);
    else {
        const QByteArray text = message.toUtf8();
        std::fprintf(stderr, "%s\n", text.constData());
    }
}

bool parseUnsigned(const QString &text, quint64 maximum, quint64 &result) {
    bool ok = false;
    const qulonglong value = text.toULongLong(&ok);
    if (!ok || value > maximum)
        return false;
    result = static_cast<quint64>(value);
    return true;
}

bool parseOptions(const QStringList &arguments, Options &options, bool &help, QString &error) {
    for (int i = 1; i < arguments.size(); ++i) {
        const QString argument = arguments.at(i);
        if (argument == QStringLiteral("--help") || argument == QStringLiteral("-h")) {
            help = true;
            continue;
        }

        QString option;
        QString value;
        if (argument == QStringLiteral("--steps") || argument == QStringLiteral("--seed")) {
            option = argument;
            if (i + 1 >= arguments.size()) {
                error = QStringLiteral("missing value for ") + argument;
                return false;
            }
            value = arguments.at(++i);
        } else if (argument.startsWith(QStringLiteral("--steps="))) {
            option = QStringLiteral("--steps");
            value = argument.mid(QStringLiteral("--steps=").size());
        } else if (argument.startsWith(QStringLiteral("--seed="))) {
            option = QStringLiteral("--seed");
            value = argument.mid(QStringLiteral("--seed=").size());
        } else if (argument.startsWith(QStringLiteral("--"))) {
            error = QStringLiteral("unknown option: ") + argument;
            return false;
        } else {
            // Positional arguments are application flags and remain visible to AppBridge.
            continue;
        }

        if (option == QStringLiteral("--steps")) {
            if (!parseUnsigned(value, std::numeric_limits<quint64>::max(), options.steps)) {
                error = QStringLiteral("invalid --steps value: ") + value;
                return false;
            }
        } else if (!parseUnsigned(value, std::numeric_limits<quint64>::max(), options.seed)) {
            error = QStringLiteral("invalid --seed value: ") + value;
            return false;
        }
    }
    return true;
}

QString nonEmptyStringProp(const QVariantMap &props, const QString &key) {
    const QVariant value = props.value(key);
    return value.typeId() == QMetaType::QString ? value.toString() : QString();
}

QString nodeLabel(const QString &component, const QVariantMap &props) {
    QString key;
    if (component == QStringLiteral("Page")) {
        if (!nonEmptyStringProp(props, QStringLiteral("id")).isEmpty())
            key = QStringLiteral("id");
        else if (!nonEmptyStringProp(props, QStringLiteral("title")).isEmpty())
            key = QStringLiteral("title");
    } else if (component == QStringLiteral("Section") || component == QStringLiteral("Card")) {
        if (!nonEmptyStringProp(props, QStringLiteral("title")).isEmpty())
            key = QStringLiteral("title");
    } else if (component == QStringLiteral("Button")
               || component == QStringLiteral("TextField")
               || component == QStringLiteral("CheckBox")
               || component == QStringLiteral("Slider")
               || component == QStringLiteral("RangeSlider")) {
        if (!nonEmptyStringProp(props, QStringLiteral("label")).isEmpty())
            key = QStringLiteral("label");
        else if (!nonEmptyStringProp(props, QStringLiteral("placeholder")).isEmpty())
            key = QStringLiteral("placeholder");
    } else if (!nonEmptyStringProp(props, QStringLiteral("label")).isEmpty()) {
        key = QStringLiteral("label");
    }

    if (key.isEmpty())
        return component;
    return QStringLiteral("%1(%2=%3)")
        .arg(component)
        .arg(key)
        .arg(formatNixValue(props.value(key)));
}

bool inspectNode(const QVariant &value,
                 const QString &path,
                 std::vector<Action> &actions,
                 QSet<int> &handlerIds,
                 QString &error,
                 const QString &breadcrumb,
                 int depth = 0) {
    if (depth > 1024) {
        error = QStringLiteral("invalid view tree at %1: recursion limit exceeded").arg(path);
        return false;
    }
    if (value.typeId() != QMetaType::QVariantMap) {
        error = QStringLiteral("invalid view tree at %1: node is not a QVariantMap").arg(path);
        return false;
    }

    const QVariantMap node = value.toMap();
    if (node.isEmpty()) {
        error = QStringLiteral("invalid view tree at %1: node is empty").arg(path);
        return false;
    }

    const QVariant componentValue = node.value(QStringLiteral("component"));
    if (componentValue.typeId() != QMetaType::QString || componentValue.toString().isEmpty()) {
        error = QStringLiteral("invalid view tree at %1: component must be a non-empty string").arg(path);
        return false;
    }

    const QVariant propsValue = node.value(QStringLiteral("props"));
    if (propsValue.typeId() != QMetaType::QVariantMap) {
        error = QStringLiteral("invalid view tree at %1: props must be a QVariantMap").arg(path);
        return false;
    }

    const QVariant handlersValue = node.value(QStringLiteral("handlers"));
    if (handlersValue.typeId() != QMetaType::QVariantMap) {
        error = QStringLiteral("invalid view tree at %1: handlers must be a QVariantMap").arg(path);
        return false;
    }

    const QVariant childrenValue = node.value(QStringLiteral("children"));
    if (childrenValue.typeId() != QMetaType::QVariantList) {
        error = QStringLiteral("invalid view tree at %1: children must be a QVariantList").arg(path);
        return false;
    }

    const QString component = componentValue.toString();
    const QVariantMap props = propsValue.toMap();
    const QVariantMap handlers = handlersValue.toMap();
    const QString label = nodeLabel(component, props);
    const QString currentBreadcrumb = breadcrumb.isEmpty()
                                         ? label
                                         : breadcrumb + QStringLiteral(" > ") + label;
    for (auto it = handlers.cbegin(); it != handlers.cend(); ++it) {
        bool ok = false;
        const qlonglong id = it.value().toLongLong(&ok);
        if (!ok || id < 0 || id > std::numeric_limits<int>::max()) {
            error = QStringLiteral("invalid view tree at %1: handler %2 is not a valid int ID")
                        .arg(path, it.key());
            return false;
        }
        const int handlerId = static_cast<int>(id);
        if (handlerIds.contains(handlerId)) {
            error = QStringLiteral("invalid view tree at %1: duplicate handler ID %2")
                        .arg(path)
                        .arg(handlerId);
            return false;
        }
        handlerIds.insert(handlerId);
        actions.push_back(Action{component, props, it.key(), handlerId, currentBreadcrumb});
    }

    const QVariantList children = childrenValue.toList();
    for (qsizetype i = 0; i < children.size(); ++i) {
        const QString childPath = QStringLiteral("%1.children[%2]")
                                      .arg(path)
                                      .arg(static_cast<qulonglong>(i));
        if (!inspectNode(children.at(i), childPath, actions, handlerIds, error,
                         currentBreadcrumb, depth + 1))
            return false;
    }
    return true;
}

bool inspectTree(const QVariantMap &tree, std::vector<Action> &actions, QString &error) {
    actions.clear();
    if (tree.isEmpty()) {
        error = QStringLiteral("invalid view tree: root must be a non-empty QVariantMap");
        return false;
    }

    QSet<int> handlerIds;
    if (!inspectNode(QVariant::fromValue(tree), QStringLiteral("root"), actions, handlerIds, error,
                     QString()))
        return false;

    if (actions.size() > static_cast<size_t>(std::numeric_limits<int>::max())) {
        error = QStringLiteral("invalid view tree: too many handlers");
        return false;
    }
    for (size_t i = 0; i < actions.size(); ++i) {
        if (!handlerIds.contains(static_cast<int>(i))) {
            error = QStringLiteral("invalid view tree: handler IDs must be contiguous from zero");
            return false;
        }
    }
    return true;
}

void rememberHandlers(const std::vector<Action> &actions) {
    for (const auto &action : actions)
        g_handlersSeen.insert(utf8(action.component) + "/" + utf8(action.handlerName));
}

bool checkState(AppBridge &bridge, quint64 step, std::vector<Action> &actions) {
    QString error;
    const bool valid = inspectTree(bridge.tree(), actions, error);
    if (!g_diagnostics.empty()) {
        printFailure(step, g_diagnostics.front().message);
        return false;
    }
    if (!valid) {
        printFailure(step, error);
        return false;
    }
    rememberHandlers(actions);
    return true;
}

bool isNumeric(const QVariant &value) {
    switch (value.typeId()) {
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Float:
    case QMetaType::Double:
        return true;
    default:
        return false;
    }
}

double numberProp(const QVariantMap &props, const char *key, double fallback) {
    bool ok = false;
    const double value = props.value(QString::fromLatin1(key)).toDouble(&ok);
    return ok && std::isfinite(value) ? value : fallback;
}

NumericRange numericRange(const QVariantMap &props) {
    NumericRange range;
    range.from = numberProp(props, "from", 0);
    range.to = numberProp(props, "to", 100);
    range.step = numberProp(props, "stepSize", 1);
    if (range.step < 0)
        range.step = 1;

    range.fromValue = props.value(QStringLiteral("from"));
    range.toValue = props.value(QStringLiteral("to"));
    if (!isNumeric(range.fromValue))
        range.fromValue = QVariant(range.from);
    if (!isNumeric(range.toValue))
        range.toValue = QVariant(range.to);

    if (range.to < range.from) {
        std::swap(range.from, range.to);
        std::swap(range.fromValue, range.toValue);
    }
    return range;
}

double randomUnit(std::mt19937_64 &rng) {
    // Use 53 random bits directly rather than a library distribution so the
    // sequence does not depend on a standard-library distribution algorithm.
    return static_cast<double>(rng() >> 11) / 9007199254740992.0;
}

double randomSteppedValue(const NumericRange &range, std::mt19937_64 &rng) {
    long double from = range.from;
    long double to = range.to;
    const long double step = range.step;
    long double value = from + (to - from) * randomUnit(rng);

    if (step > 0) {
        const long double stepCount = std::floor((to - from) / step);
        if (stepCount >= 0 && stepCount <= 1000000) {
            const quint64 count = static_cast<quint64>(stepCount) + 1;
            value = from + static_cast<long double>(rng() % count) * step;
        } else {
            value = from + std::round((value - from) / step) * step;
        }
    }

    if (value < from)
        value = from;
    if (value > to)
        value = to;

    if (step >= 1) {
        const long double firstInteger = std::ceil(from);
        const long double lastInteger = std::floor(to);
        if (firstInteger <= lastInteger) {
            value = std::round(value);
            if (value < firstInteger)
                value = firstInteger;
            if (value > lastInteger)
                value = lastInteger;
        }
    }
    return static_cast<double>(value);
}

QVariant numberVariant(double value, bool integer) {
    if (integer && std::isfinite(value) && std::floor(value) == value
        && value >= static_cast<double>(std::numeric_limits<qint64>::min())
        && value <= static_cast<double>(std::numeric_limits<qint64>::max())) {
        return QVariant(static_cast<qint64>(value));
    }
    return QVariant(value);
}

QString randomText(std::mt19937_64 &rng) {
    static const QString edgeCases[] = {
        QStringLiteral(""),
        QStringLiteral("0"),
        QStringLiteral("-1"),
        QStringLiteral("42"),
        QStringLiteral("+7"),
        QStringLiteral("007"),
        QStringLiteral("12.5"),
        QStringLiteral("abc"),
        QStringLiteral("   "),
        QStringLiteral("99999999999999999999999"),
        QString::fromUtf8("äöü 🚀"),
    };

    if (rng() % 3 != 0)
        return edgeCases[static_cast<size_t>(rng() % (sizeof(edgeCases) / sizeof(edgeCases[0])))];

    const int length = 1 + static_cast<int>(rng() % 32);
    std::string result;
    result.reserve(static_cast<size_t>(length));
    for (int i = 0; i < length; ++i)
        result.push_back(static_cast<char>(33 + rng() % 94));
    return QString::fromLatin1(result.data(), static_cast<int>(result.size()));
}

QVariant makePayload(const Action &action, std::mt19937_64 &rng) {
    const QString &component = action.component;
    const QString &handler = action.handlerName;

    if ((component == QStringLiteral("Button") && handler == QStringLiteral("onClick"))
        || (component == QStringLiteral("Page") && handler == QStringLiteral("onBack"))) {
        return QVariant();
    }

    if (component == QStringLiteral("TextField")
        && (handler == QStringLiteral("onChange") || handler == QStringLiteral("onSubmit"))) {
        return QVariant(randomText(rng));
    }

    if (component == QStringLiteral("CheckBox") && handler == QStringLiteral("onToggle")) {
        switch (rng() % 3) {
        case 0:
            return QVariant(true);
        case 1:
            return QVariant(false);
        default:
            return QVariant(!action.props.value(QStringLiteral("checked")).toBool());
        }
    }

    if (component == QStringLiteral("Slider") && handler == QStringLiteral("onChange")) {
        const NumericRange range = numericRange(action.props);
        switch (rng() % 3) {
        case 0:
            return range.fromValue;
        case 1:
            return range.toValue;
        default:
            return numberVariant(randomSteppedValue(range, rng), range.step >= 1);
        }
    }

    if (component == QStringLiteral("RangeSlider") && handler == QStringLiteral("onChange")) {
        const NumericRange range = numericRange(action.props);
        double low = randomSteppedValue(range, rng);
        double high = randomSteppedValue(range, rng);
        if (low > high)
            std::swap(low, high);
        QVariantMap payload;
        payload[QStringLiteral("low")] = numberVariant(low, range.step >= 1);
        payload[QStringLiteral("high")] = numberVariant(high, range.step >= 1);
        return QVariant(payload);
    }

    return QVariant();
}

void appendTrace(quint64 step, const Action &action, const QVariant &payload) {
    TraceEntry entry{step, action.component, action.handlerName, payload, action.location};
    std::string line = traceLine(entry);
    CrashSignalBlocker blocker;
    g_trace.push_back(std::move(entry));
    g_traceLines.push_back(std::move(line));
    g_crashHeader = crashHeader(step);
}

void pumpEvents() {
    // TODO: QTimer-based TimeAfter/Time.every and storage debounce timers need
    // a virtual clock for deterministic coverage. Do not wait for wall-clock
    // timers; drain only posted non-timer event types for now.
    QCoreApplication::sendPostedEvents(nullptr, QEvent::MetaCall);
    QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
    QCoreApplication::sendPostedEvents(nullptr, QEvent::User);
}

void printSuccess(const Options &options, quint64 executed) {
    std::cout << "ok: seed=" << options.seed
              << " steps=" << executed << "/" << options.steps
              << " handlers_seen=" << g_handlersSeen.size() << "\n";
}

int runFuzz(const Options &options) {
    g_seed = options.seed;
    g_steps = options.steps;
    g_currentStep = 0;
    g_diagnostics.clear();
    g_trace.clear();
    g_traceLines.clear();
    g_handlersSeen.clear();
    setCrashHeader(0);

    AppBridge bridge;
    g_appName = QCoreApplication::applicationName();
    std::vector<Action> actions;
    if (!checkState(bridge, 0, actions))
        return 1;

    pumpEvents();
    if (!checkState(bridge, 0, actions))
        return 1;

    if (actions.empty()) {
        std::cout << "startup and view validation passed; no handlers found\n";
        printSuccess(options, 0);
        return 0;
    }

    std::mt19937_64 rng(options.seed);
    quint64 executed = 0;
    for (quint64 step = 0; step < options.steps; ++step) {
        g_currentStep = step;
        setCrashHeader(step);
        if (actions.empty())
            break;

        const Action action = actions[static_cast<size_t>(rng() % actions.size())];
        const QVariant payload = makePayload(action, rng);
        appendTrace(step, action, payload);
        bridge.dispatch(action.handlerId, payload);
        ++executed;

        // AppBridge catches transition exceptions and reports them through Qt;
        // inspect both channels rather than relying on dispatch's return value.
        if (!checkState(bridge, step, actions))
            return 1;

        pumpEvents();
        if (!checkState(bridge, step, actions))
            return 1;
    }

    g_currentStep = executed == 0 ? 0 : executed - 1;
    setCrashHeader(g_currentStep);
    pumpEvents();
    if (!checkState(bridge, g_currentStep, actions))
        return 1;

    printSuccess(options, executed);
    return 0;
}

} // namespace

int main(int argc, char *argv[]) {
    QCoreApplication application(argc, argv);
    g_previousMessageHandler = qInstallMessageHandler(messageHandler);
    installCrashHandlers();

    Options options;
    bool help = false;
    QString error;
    if (!parseOptions(QCoreApplication::arguments(), options, help, error)) {
        std::cerr << "fuzz: " << utf8(error) << "\n";
        std::cerr << "usage: undia-kirigami-fuzz [--steps N] [--seed S]\n";
        return 2;
    }
    if (help) {
        std::cout << "usage: undia-kirigami-fuzz [--steps N] [--seed S]\n";
        return 0;
    }

    try {
        return runFuzz(options);
    } catch (const std::exception &exception) {
        return fail(g_currentStep, QString::fromUtf8(exception.what()));
    } catch (...) {
        return fail(g_currentStep, QStringLiteral("unknown C++ exception"));
    }
}
