// SPDX-License-Identifier: MIT
// Copyright (c) 2026 MTL
import QtQuick 2.15

FunctionKey {
    id: root

    contentItem: Item {
        Image {
            anchors.centerIn: parent
            width: Math.min(32, root.width - 14)
            height: width * 72 / 83
            source: Qt.resolvedUrl("../icons/backspace.png")
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
    }
}
