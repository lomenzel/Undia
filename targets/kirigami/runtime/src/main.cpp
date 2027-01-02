#include <QApplication>
#include <QByteArray>
#include <QColor>
#include <QDir>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QPalette>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStringList>
#include <QStyleHints>
#include <QTimer>
#include <QtGlobal>
#include <QVector>
#include <iostream>

namespace {

struct CliOptions {
    QString screenshotPath;
    QString theme;
    int width = 0;
    int height = 0;
    int waitMs = 400;
};

bool readOptionValue(const QStringList &args, int &index, const QString &name, QString &out) {
    const QString &arg = args.at(index);
    const QString prefix = name + QLatin1Char('=');
    if (arg == name) {
        if (index + 1 >= args.size()) {
            std::cerr << "undia: missing value for " << name.toStdString() << "\n";
            return false;
        }
        out = args.at(++index);
        return true;
    }
    if (arg.startsWith(prefix)) {
        out = arg.mid(prefix.size());
        return true;
    }
    return false;
}

bool parseCli(const QStringList &args, CliOptions &opts, QStringList &appArgs) {
    appArgs.clear();
    if (!args.isEmpty()) appArgs.push_back(args.first());
    for (int i = 1; i < args.size(); ++i) {
        const QString &arg = args.at(i);
        QString val;
        if (arg == QLatin1String("--screenshot") || arg.startsWith(QLatin1String("--screenshot="))) {
            if (!readOptionValue(args, i, QStringLiteral("--screenshot"), val)) return false;
            opts.screenshotPath = val;
        } else if (arg == QLatin1String("--theme") || arg.startsWith(QLatin1String("--theme="))) {
            if (!readOptionValue(args, i, QStringLiteral("--theme"), val)) return false;
            if (val != QLatin1String("light") && val != QLatin1String("dark")) {
                std::cerr << "undia: --theme must be 'light' or 'dark'\n";
                return false;
            }
            opts.theme = val;
        } else if (arg == QLatin1String("--width") || arg.startsWith(QLatin1String("--width="))) {
            if (!readOptionValue(args, i, QStringLiteral("--width"), val)) return false;
            bool ok = false;
            const int w = val.toInt(&ok);
            if (!ok || w <= 0) {
                std::cerr << "undia: invalid --width value\n";
                return false;
            }
            opts.width = w;
        } else if (arg == QLatin1String("--height") || arg.startsWith(QLatin1String("--height="))) {
            if (!readOptionValue(args, i, QStringLiteral("--height"), val)) return false;
            bool ok = false;
            const int h = val.toInt(&ok);
            if (!ok || h <= 0) {
                std::cerr << "undia: invalid --height value\n";
                return false;
            }
            opts.height = h;
        } else if (arg == QLatin1String("--wait-ms") || arg.startsWith(QLatin1String("--wait-ms="))) {
            if (!readOptionValue(args, i, QStringLiteral("--wait-ms"), val)) return false;
            bool ok = false;
            const int ms = val.toInt(&ok);
            if (!ok || ms < 0) {
                std::cerr << "undia: invalid --wait-ms value\n";
                return false;
            }
            opts.waitMs = ms;
        } else {
            appArgs.push_back(arg);
        }
    }
    return true;
}

QPalette breezeLightPalette() {
    QPalette p;
    const QColor window(QStringLiteral("#eff0f1"));
    const QColor base(QStringLiteral("#fcfcfc"));
    const QColor altBase(QStringLiteral("#eff0f1"));
    const QColor text(QStringLiteral("#232629"));
    const QColor muted(QStringLiteral("#7f8c8d"));
    const QColor button(QStringLiteral("#eff0f1"));
    const QColor highlight(QStringLiteral("#3daee9"));

    p.setColor(QPalette::Window, window);
    p.setColor(QPalette::WindowText, text);
    p.setColor(QPalette::Base, base);
    p.setColor(QPalette::AlternateBase, altBase);
    p.setColor(QPalette::ToolTipBase, QColor(QStringLiteral("#f7f7f7")));
    p.setColor(QPalette::ToolTipText, text);
    p.setColor(QPalette::Text, text);
    p.setColor(QPalette::Button, button);
    p.setColor(QPalette::ButtonText, text);
    p.setColor(QPalette::BrightText, base);
    p.setColor(QPalette::Link, QColor(QStringLiteral("#2980b9")));
    p.setColor(QPalette::Highlight, highlight);
    p.setColor(QPalette::HighlightedText, base);
    p.setColor(QPalette::PlaceholderText, muted);
    p.setColor(QPalette::Disabled, QPalette::WindowText, muted);
    p.setColor(QPalette::Disabled, QPalette::Text, muted);
    p.setColor(QPalette::Disabled, QPalette::ButtonText, muted);
    return p;
}

QPalette breezeDarkPalette() {
    QPalette p;
    const QColor window(QStringLiteral("#2a2e32"));
    const QColor base(QStringLiteral("#1b1e20"));
    const QColor altBase(QStringLiteral("#232629"));
    const QColor text(QStringLiteral("#fcfcfc"));
    const QColor muted(QStringLiteral("#a1a9b1"));
    const QColor disabled(QStringLiteral("#7f8c8d"));
    const QColor button(QStringLiteral("#31363b"));
    const QColor highlight(QStringLiteral("#3daee9"));

    p.setColor(QPalette::Window, window);
    p.setColor(QPalette::WindowText, text);
    p.setColor(QPalette::Base, base);
    p.setColor(QPalette::AlternateBase, altBase);
    p.setColor(QPalette::ToolTipBase, button);
    p.setColor(QPalette::ToolTipText, text);
    p.setColor(QPalette::Text, text);
    p.setColor(QPalette::Button, button);
    p.setColor(QPalette::ButtonText, text);
    p.setColor(QPalette::BrightText, text);
    p.setColor(QPalette::Link, QColor(QStringLiteral("#1d99f3")));
    p.setColor(QPalette::Highlight, highlight);
    p.setColor(QPalette::HighlightedText, text);
    p.setColor(QPalette::PlaceholderText, muted);
    p.setColor(QPalette::Disabled, QPalette::WindowText, disabled);
    p.setColor(QPalette::Disabled, QPalette::Text, disabled);
    p.setColor(QPalette::Disabled, QPalette::ButtonText, disabled);
    return p;
}

void applyTheme(QApplication &app, const QString &theme) {
    if (theme == QLatin1String("light")) {
        QIcon::setThemeName(QStringLiteral("breeze"));
        app.setPalette(breezeLightPalette());
#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0)
        app.styleHints()->setColorScheme(Qt::ColorScheme::Light);
#endif
    } else if (theme == QLatin1String("dark")) {
        QIcon::setThemeName(QStringLiteral("breeze-dark"));
        app.setPalette(breezeDarkPalette());
#if QT_VERSION >= QT_VERSION_CHECK(6, 8, 0)
        app.styleHints()->setColorScheme(Qt::ColorScheme::Dark);
#endif
    }
}

} // namespace

int main(int argc, char *argv[]) {
    QStringList args;
    args.reserve(argc);
    for (int i = 0; i < argc; ++i)
        args.push_back(QString::fromLocal8Bit(argv[i]));

    CliOptions opts;
    QStringList appArgs;
    if (!parseCli(args, opts, appArgs))
        return 2;
    if ((opts.width > 0) != (opts.height > 0)) {
        std::cerr << "undia: --width and --height must be provided together\n";
        return 2;
    }

    // Keep runtime-only options out of QCoreApplication::arguments(), which
    // AppBridge exposes to the app as flags.args.
    QVector<QByteArray> argStorage;
    argStorage.reserve(appArgs.size());
    for (const QString &arg : appArgs)
        argStorage.push_back(arg.toLocal8Bit());

    QVector<char *> argPointers;
    argPointers.reserve(argStorage.size() + 1);
    for (QByteArray &arg : argStorage)
        argPointers.push_back(arg.data());
    argPointers.push_back(nullptr);

    int appArgc = static_cast<int>(appArgs.size());
    // QApplication (from QtWidgets) integrates with system QStyle and desktop palettes
    QApplication app(appArgc, argPointers.data());

    // If no QQC2 style was explicitly forced in environment, prefer desktop style (e.g. org.kde.desktop / Breeze)
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    if (!opts.theme.isEmpty()) {
        applyTheme(app, opts.theme);
    }

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     []() { QCoreApplication::exit(-1); }, Qt::QueuedConnection);
    engine.loadFromModule("Undia.Runtime", "Main");

    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    if (auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst())) {
        if (opts.width > 0 && opts.height > 0) {
            window->resize(opts.width, opts.height);
        }

        if (!opts.screenshotPath.isEmpty()) {
            window->show();
            QTimer::singleShot(opts.waitMs, window, [window, path = opts.screenshotPath]() {
                window->update();
                const QImage image = window->grabWindow();
                if (image.isNull()) {
                    std::cerr << "undia: grabWindow() returned a null image\n";
                    QCoreApplication::exit(1);
                    return;
                }
                const QDir parentDir = QFileInfo(path).dir();
                if (!parentDir.exists() && !parentDir.mkpath(QStringLiteral("."))) {
                    std::cerr << "undia: failed to create output directory for "
                              << path.toStdString() << "\n";
                    QCoreApplication::exit(1);
                    return;
                }
                if (!image.save(path, "PNG")) {
                    std::cerr << "undia: failed to save screenshot to "
                              << path.toStdString() << "\n";
                    QCoreApplication::exit(1);
                    return;
                }
                QCoreApplication::exit(0);
            });
        }
    } else if (!opts.screenshotPath.isEmpty()) {
        std::cerr << "undia: root QML object is not a QQuickWindow\n";
        return 1;
    }

    return app.exec();
}