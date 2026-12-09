import QtQuick
import org.kde.kirigami as Kirigami
import Undia.Runtime

Kirigami.ApplicationWindow {
    id: window
    width: 720
    height: 520
    title: bridge.title

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    AppBridge { id: bridge }

    // A Page carries its own padding; a bare root view does not, so give it
    // sensible window margins unless the app fills the whole window (Page).
    readonly property bool rootIsPage: (bridge.tree["component"] || "") === "Page"
    readonly property real rootInset: rootIsPage ? 0 : Kirigami.Units.largeSpacing

    pageStack.initialPage: Kirigami.Page {
        titleDelegate: null
        padding: window.rootInset

        UndiaNode {
            anchors.fill: parent
            node: bridge.tree
            app: bridge
        }
    }
}