import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Commons
import qs.Widgets

Item {
  id: root
  property var currentItem: null

  implicitHeight: textItem.implicitHeight + Style.marginL * 2

  NScrollView {
    anchors.fill: parent
    anchors.margins: Style.marginM
    clip: true
    horizontalPolicy: ScrollBar.AlwaysOff

    NText {
      id: textItem
      width: parent.width
      text: root.currentItem ? (root.currentItem.preview || root.currentItem.name || "") : ""
      wrapMode: Text.Wrap
      pointSize: Style.fontSizeM
      color: Theme.mOnSurface
    }
  }
}
