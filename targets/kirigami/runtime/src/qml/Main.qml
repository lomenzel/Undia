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

    // Pages and page stacks fill the window; a bare root view needs margins.
    readonly property bool rootIsPage: {
        const c = bridge.tree["component"] || ""
        return c === "Page" || c === "PageStack"
    }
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