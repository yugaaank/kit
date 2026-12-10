import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The frozen config picture, cut to cover its box: only the invisible sampler for
 * widget frost remains of the old wallpaper display (skwd-wall draws the wallpaper
 * itself now, on its own surface). Set `target`; `view` is the device-pixel size
 * to decode at, so a high-megapixel picture never decodes at native size.
 */
StyledImage {
    id: root
    property string target: ""
    // device pixels the picture has to cover
    property size view: Qt.size(width, height)

    fillMode: Image.PreserveAspectCrop
    source: target === "" ? "" : FileUtils.fileUrl(target)
    sourceSize: Qt.size(Math.max(0, view.width), Math.max(0, view.height))
    asynchronous: true
    cache: true
}
