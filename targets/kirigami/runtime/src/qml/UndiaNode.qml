import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// Renders one node { component, props, handlers, children } and, recursively, its children.
// The app only says what something *means* (variant, kind, spacing step); everything
// visual is decided here, from the Kirigami theme.
Loader {
    id: root

    property var node: ({})
    property var app: null

    readonly property string componentName: node && node.component ? node.component : ""

    // Layout intent per component. Reading attached properties ACROSS a Loader
    // boundary (item.Layout.fillWidth/...) is unreliable inside layouts: the
    // read can resolve against the wrong layout context and yield stale or
    // foreign values (observed: a plain row reporting fillHeight=true), which
    // makes the layout hand all spare vertical space to one child and scatter
    // the UI. Declaring the intent here is explicit and immune to that.
    readonly property var fillWidthComponents: [
        "Text", "RowLayout", "ColumnLayout", "Card", "Section", "Form",
        "Separator", "Message", "ProgressBar", "TextField", "Slider",
        "RangeSlider", "Page", "PageStack"
    ]
    readonly property bool fillsWidth: fillWidthComponents.indexOf(componentName) >= 0
    readonly property bool fillsHeight: componentName === "Page" || componentName === "PageStack"
    Layout.fillWidth: fillsWidth
    Layout.fillHeight: fillsHeight

    readonly property var props: node && node.props ? node.props : ({})
    readonly property var handlers: node && node.handlers ? node.handlers : ({})
    readonly property var kids: node && node.children ? node.children : []

    // semantic spacing step -> theme units
    function spacingFor(step) {
        switch (step) {
        case "none":   return 0
        case "medium": return Kirigami.Units.mediumSpacing
        case "large":  return Kirigami.Units.largeSpacing
        default:       return Kirigami.Units.smallSpacing
        }
    }

    function hasFillWidthChild() {
        for (const kid of root.kids) {
            if (kid && fillWidthComponents.indexOf(kid.component) >= 0)
                return true
        }
        return false
    }

    function componentFor(name, wrap) {
        if (!name) return null
        switch (name) {
        case "Text":         return textComponent
        case "Button":       return buttonComponent
        case "RowLayout":    return wrap ? flowComponent : rowComponent
        case "ColumnLayout": return columnComponent
        case "Card":         return cardComponent
        case "Section":      return sectionComponent
        case "Form":         return formComponent
        case "Separator":    return separatorComponent
        case "Message":      return messageComponent
        case "ProgressBar":  return progressComponent
        case "TextField":    return textFieldComponent
        case "CheckBox":     return checkBoxComponent
        case "Slider":       return sliderComponent
        case "RangeSlider":  return rangeSliderComponent
        case "Page":         return pageComponent
        case "PageStack":    return pageStackComponent
        default:             return unsupportedComponent
        }
    }

    sourceComponent: componentFor(componentName, Boolean(props.wrap))

    // ---------------------------------------------------------------- text

    Component {
        id: textComponent
        QQC2.Label {
            readonly property string variant: root.props.variant || "body"
            readonly property real basePt: Kirigami.Theme.defaultFont.pointSize

            Layout.fillWidth: true
            text: root.props.text || ""
            wrapMode: Text.WordWrap
            font.pointSize: variant === "title" ? basePt * 1.6
                          : variant === "subtitle" ? basePt * 1.2
                          : variant === "caption" ? basePt * 0.9
                          : basePt
            font.weight: (variant === "title" || variant === "subtitle") ? Font.DemiBold : Font.Normal
            color: variant === "error" ? Kirigami.Theme.negativeTextColor
                 : variant === "success" ? Kirigami.Theme.positiveTextColor
                 : variant === "caption" ? Kirigami.Theme.disabledTextColor
                 : Kirigami.Theme.textColor
        }
    }

    Component {
        id: messageComponent
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            text: root.props.text || ""
            visible: text !== ""
            showCloseButton: false
            type: {
                switch (root.props.kind) {
                case "success": return Kirigami.MessageType.Positive
                case "warning": return Kirigami.MessageType.Warning
                case "error":   return Kirigami.MessageType.Error
                default:        return Kirigami.MessageType.Information
                }
            }
        }
    }

    Component {
        id: progressComponent
        QQC2.ProgressBar {
            Layout.fillWidth: true
            from: 0
            to: 1
            value: root.props.value !== undefined ? root.props.value : 0
        }
    }

    Component {
        id: separatorComponent
        Kirigami.Separator {
            Layout.fillWidth: true
        }
    }

    // ------------------------------------------------------------- controls

    Component {
        id: buttonComponent
        QQC2.Button {
            id: btn
            readonly property string kind: root.props.kind || "default"

            enabled: root.props.enabled !== false
            text: root.props.label || ""
            icon.name: root.props.icon || ""
            flat: kind === "flat"
            highlighted: kind === "primary"

            // destructive: only the text color changes, the button shape stays native
            Binding {
                target: btn.palette
                property: "buttonText"
                value: Kirigami.Theme.negativeTextColor
                when: btn.kind === "destructive"
            }

            // handler ids are ints and 0 is valid: compare with undefined, never test truthiness
            onClicked: {
                if (root.handlers.onClick !== undefined && root.app)
                    root.app.dispatch(root.handlers.onClick)
            }
        }
    }

    Component {
        id: checkBoxComponent
        QQC2.CheckBox {
            enabled: root.props.enabled !== false
            text: root.props.label || ""
            checked: Boolean(root.props.checked)
            onToggled: {
                if (root.handlers.onToggle !== undefined && root.app)
                    root.app.dispatch(root.handlers.onToggle, checked)
            }
        }
    }

    Component {
        id: textFieldComponent
        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                visible: text !== ""
                text: root.props.label || ""
                font.weight: Font.DemiBold
            }

            QQC2.TextField {
                id: field
                Layout.fillWidth: true
                enabled: root.props.enabled !== false
                implicitWidth: Kirigami.Units.gridUnit * 14
                readonly property string modelText: root.props.value || ""
                text: modelText
                placeholderText: root.props.placeholder || ""

                function syncFromModel() {
                    if (field.text !== field.modelText) {
                        const oldLen = field.text.length
                        const oldPos = field.cursorPosition
                        field.text = field.modelText
                        const diff = Math.max(0, oldLen - field.text.length)
                        field.cursorPosition = Math.max(0, Math.min(field.text.length, oldPos - diff))
                    }
                }

                Connections {
                    target: root.app
                    function onTreeChanged() {
                        Qt.callLater(field.syncFromModel)
                    }
                }

                onModelTextChanged: syncFromModel()

                onTextEdited: {
                    if (root.handlers.onChange !== undefined && root.app)
                        root.app.dispatch(root.handlers.onChange, text)
                }

                onAccepted: {
                    if (root.handlers.onSubmit !== undefined && root.app)
                        root.app.dispatch(root.handlers.onSubmit, text)
                }
            }
        }
    }

    Component {
        id: sliderComponent
        ColumnLayout {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 40
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                visible: Boolean(root.props.label) || Boolean(root.props.valueLabel)
                QQC2.Label {
                    text: root.props.label || ""
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                    text: root.props.valueLabel || ""
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            QQC2.Slider {
                id: slider
                Layout.fillWidth: true
                enabled: root.props.enabled !== false
                from: root.props.from !== undefined ? root.props.from : 0
                to: root.props.to !== undefined ? root.props.to : 100
                stepSize: root.props.stepSize !== undefined ? root.props.stepSize : 1

                Binding {
                    target: slider
                    property: "value"
                    value: root.props.value !== undefined ? root.props.value : 0
                    when: !slider.pressed
                }

                onMoved: {
                    if (root.handlers.onChange !== undefined && root.app) {
                        const v = slider.stepSize >= 1 ? Math.round(slider.value) : slider.value
                        root.app.dispatch(root.handlers.onChange, v)
                    }
                }
            }
        }
    }

    Component {
        id: rangeSliderComponent
        ColumnLayout {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 40
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                visible: Boolean(root.props.label) || Boolean(root.props.valueLabel)
                QQC2.Label {
                    text: root.props.label || ""
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                    text: root.props.valueLabel || ""
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            QQC2.RangeSlider {
                id: rslider
                Layout.fillWidth: true
                enabled: root.props.enabled !== false
                from: root.props.from !== undefined ? root.props.from : 0
                to: root.props.to !== undefined ? root.props.to : 100
                stepSize: root.props.stepSize !== undefined ? root.props.stepSize : 1

                function normVal(v) {
                    return rslider.stepSize >= 1 ? Math.round(v) : v
                }

                Binding {
                    target: rslider.first
                    property: "value"
                    value: root.props.low !== undefined ? root.props.low : 0
                    when: !rslider.first.pressed
                }
                Binding {
                    target: rslider.second
                    property: "value"
                    value: root.props.high !== undefined ? root.props.high : 100
                    when: !rslider.second.pressed
                }

                first.onMoved: {
                    if (root.handlers.onChange !== undefined && root.app)
                        root.app.dispatch(root.handlers.onChange, {
                            low: normVal(rslider.first.value),
                            high: normVal(rslider.second.value)
                        })
                }
                second.onMoved: {
                    if (root.handlers.onChange !== undefined && root.app)
                        root.app.dispatch(root.handlers.onChange, {
                            low: normVal(rslider.first.value),
                            high: normVal(rslider.second.value)
                        })
                }
            }
        }
    }

    // -------------------------------------------------------------- layouts

    Component {
        id: columnComponent
        ColumnLayout {
            Layout.fillWidth: true
            spacing: root.spacingFor(root.props.spacing || "medium")
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
        }
    }

    Component {
        id: rowComponent
        RowLayout {
            id: row
            Layout.fillWidth: true
            spacing: root.spacingFor(root.props.spacing || "small")

            // alignment inside the row: fill spacers before and/or after the children
            Item {
                Layout.fillWidth: true
                visible: root.props.align === "center" || root.props.align === "end"
            }
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
            Item {
                Layout.fillWidth: true
                visible: (root.props.align || "start") !== "end" && !root.hasFillWidthChild()
            }
        }
    }

    Component {
        id: flowComponent
        Flow {
            Layout.fillWidth: true
            spacing: root.spacingFor(root.props.spacing || "small")
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
        }
    }

    Component {
        id: cardComponent
        Kirigami.AbstractCard {
            Layout.fillWidth: true
            contentItem: ColumnLayout {
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Heading {
                    Layout.fillWidth: true
                    visible: text !== ""
                    level: 3
                    text: root.props.title || ""
                    elide: Text.ElideRight
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.props.subtitle || ""
                    color: Kirigami.Theme.disabledTextColor
                    wrapMode: Text.WordWrap
                }
                Repeater {
                    model: root.kids.length
                    delegate: childDelegate
                }
            }
        }
    }

    Component {
        id: sectionComponent
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.mediumSpacing

            Kirigami.Heading {
                Layout.fillWidth: true
                visible: text !== ""
                level: 2
                text: root.props.title || ""
                elide: Text.ElideRight
            }
            Kirigami.Separator {
                Layout.fillWidth: true
                visible: Boolean(root.props.title)
            }
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
        }
    }

    // Fields are arranged as a labeled column; a target with a two-column form
    // layout can change this without any change to apps.
    Component {
        id: formComponent
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
        }
    }

    // ---------------------------------------------------------------- pages

    Component {
        id: pageComponent
        QQC2.Page {
            Layout.fillWidth: true
            Layout.fillHeight: true
            padding: 0
            // the page always gets its size from the stack: cutting the implicit
            // size bindings removes the implicitWidth/implicitHeight binding loop
            implicitWidth: 0
            implicitHeight: 0

            header: QQC2.ToolBar {
                visible: Boolean(root.props.title) || root.handlers.onBack !== undefined
                height: visible ? implicitHeight : 0
                leftPadding: Kirigami.Units.smallSpacing
                rightPadding: Kirigami.Units.smallSpacing
                topPadding: Kirigami.Units.smallSpacing
                bottomPadding: Kirigami.Units.smallSpacing

                Kirigami.Theme.colorSet: Kirigami.Theme.Header
                Kirigami.Theme.inherit: false

                background: Rectangle {
                    color: Kirigami.Theme.backgroundColor
                    Kirigami.Separator {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                        }
                    }
                }

                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.ToolButton {
                        visible: root.handlers.onBack !== undefined
                        icon.name: "go-previous"
                        display: QQC2.AbstractButton.IconOnly
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.text: qsTr("Back")
                        onClicked: {
                            if (root.handlers.onBack !== undefined && root.app)
                                root.app.dispatch(root.handlers.onBack)
                        }
                    }
                    Kirigami.Heading {
                        Layout.fillWidth: true
                        Layout.leftMargin: root.handlers.onBack !== undefined ? 0 : Kirigami.Units.smallSpacing
                        level: 1
                        type: Kirigami.Heading.Type.Primary
                        text: root.props.title || ""
                        elide: Text.ElideRight
                    }
                }
            }

            contentItem: QQC2.ScrollView {
                id: pageScroll
                clip: true
                contentWidth: availableWidth

                Item {
                    width: pageScroll.availableWidth
                    implicitHeight: Boolean(pageContentLoader.item && pageContentLoader.item.fillsHeight)
                                    ? pageScroll.availableHeight
                                    : (pageContentLoader.implicitHeight + Kirigami.Units.largeSpacing * 2)

                    Loader {
                        id: pageContentLoader
                        // content is capped and centered instead of stretching over wide windows
                        width: Math.min(parent.width - Kirigami.Units.largeSpacing * 2,
                                        Kirigami.Units.gridUnit * 40)
                        x: Math.max(Kirigami.Units.largeSpacing, (parent.width - width) / 2)
                        y: Kirigami.Units.largeSpacing
                        height: Boolean(item && item.fillsHeight)
                                ? (parent.height - Kirigami.Units.largeSpacing * 2)
                                : implicitHeight
                        source: root.kids.length > 0 ? "UndiaNode.qml" : ""

                        Binding {
                            target: pageContentLoader.item
                            property: "node"
                            value: root.kids.length > 0 ? root.kids[0] : ({})
                            when: pageContentLoader.status === Loader.Ready
                        }
                        Binding {
                            target: pageContentLoader.item
                            property: "app"
                            value: root.app
                            when: pageContentLoader.status === Loader.Ready
                        }
                    }
                }
            }
        }
    }

    Component {
        id: pageStackComponent
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: {
                const targetId = root.props.activePage || ""
                for (let i = 0; i < root.kids.length; i++) {
                    const k = root.kids[i]
                    if (k && k.props && k.props.id === targetId)
                        return i
                }
                return root.kids.length > 0 ? 0 : -1
            }
            Repeater {
                model: root.kids.length
                delegate: childDelegate
            }
        }
    }

    // Dynamic delegate to break compile-time self-instantiation.
    // Delegates are keyed by POSITION (index into kids), never by the model array itself, so a
    // tree update rebinds `node` on the existing item instead of replacing the Repeater model.
    // Feeding the fresh JS array from each frame as `model` resets the Repeater (and every nested
    // Loader) on every dispatch, which destroys/recreates all Buttons - that instance churn is
    // what makes KDE's per-control mnemonic pool hand out a different underlined char each time.
    Component {
        id: childDelegate
        Loader {
            id: childLoader
            readonly property int kidIndex: index
            source: "UndiaNode.qml"

            // Same explicit layout intent as the UndiaNode root; do NOT read
            // attached properties from `item` across this Loader boundary.
            Layout.fillWidth: Boolean(item && item.fillsWidth)
            Layout.fillHeight: Boolean(item && item.fillsHeight)

            Binding {
                target: childLoader.item
                property: "node"
                value: root.kids[childLoader.kidIndex]
                when: childLoader.status === Loader.Ready
            }
            Binding {
                target: childLoader.item
                property: "app"
                value: root.app
                when: childLoader.status === Loader.Ready
            }
        }
    }

    Component {
        id: unsupportedComponent
        QQC2.Label {
            text: "Unsupported component: " + root.componentName
            color: Kirigami.Theme.negativeTextColor
        }
    }
}
