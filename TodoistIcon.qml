import QtQuick
import QtQuick.Effects

Item {
  id: root

  property color color: "white"

  Image {
    id: sourceImage
    anchors.fill: parent
    source: Qt.resolvedUrl("assets/todoist-symbolic.png")
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    visible: false
    layer.enabled: true
  }

  MultiEffect {
    anchors.fill: sourceImage
    source: sourceImage
    colorization: 1.0
    colorizationColor: root.color
  }
}
