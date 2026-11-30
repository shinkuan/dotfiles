import QtQuick
import "../../config"
import "../../services"
import "../../ui"

// One grid cell: a card the size of the monitor in miniature. Click to go there; while a
// window is dragged it is a drop target. The pointer never moves the selection —
// that is the keyboard's job. The windows themselves are drawn over the whole
// grid by the overview.
Rectangle {
    id: root

    required property int cx
    required property int cy
    required property var overview   // OverviewBody
    readonly property bool current: overview.currentCell && overview.currentCell.activity === Overview.activity && overview.currentCell.x === cx && overview.currentCell.y === cy
    readonly property bool dropTarget: overview.dropCell ? (overview.dropCell.x === cx && overview.dropCell.y === cy) : false

    width: overview.cellW
    height: overview.cellH
    color: dropTarget ? Tokens.alpha(Tokens.accent, 0.3) : Tokens.surface
    border.width: 1
    border.color: dropTarget ? Tokens.accent : current ? Tokens.line3 : Tokens.line2

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (root.overview.dragWin)
                return;
            Overview.selX = root.cx;
            Overview.selY = root.cy;
            root.overview.keep();
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: root.overview.dropCell = { x: root.cx, y: root.cy }
        onExited: {
            if (root.dropTarget)
                root.overview.dropCell = null;
        }
    }

    Lbl {
        x: 8
        y: 6
        text: `X-${String(root.cx).padStart(2, "0")} Y-${String(root.cy).padStart(2, "0")}`
        color: root.current ? Tokens.fg : Tokens.mute
        size: 9
    }
}
