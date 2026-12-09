#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQuickStyle>

int main(int argc, char *argv[]) {
    // QApplication (from QtWidgets) integrates with system QStyle and desktop palettes
    QApplication app(argc, argv);

    // If no QQC2 style was explicitly forced in environment, prefer desktop style (e.g. org.kde.desktop / Breeze)
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     []() { QCoreApplication::exit(-1); }, Qt::QueuedConnection);
    engine.loadFromModule("Undia.Runtime", "Main");
    return app.exec();
}