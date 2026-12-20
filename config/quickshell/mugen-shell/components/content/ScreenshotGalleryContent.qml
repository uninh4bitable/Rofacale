import QtQuick
import Qt.labs.folderlistmodel
import "../../lib" as Theme
import "./gallery" as Gallery

Gallery.MediaGallery {
    id: root

    required property var screenshotManager

    modeName: "screenshot-gallery"
    title: "screenshots"
    itemNoun: "screenshots"
    model: FolderListModel {
        id: files
        readonly property url directory: root.screenshotManager.directoryReady
            ? Theme.Paths.fileUrl(root.screenshotManager.screenshotDir) : ""
        property bool resetting: false
        folder: resetting ? "" : directory
        showDirs: false
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        sortField: FolderListModel.Time
    }

    Connections {
        target: root.screenshotManager
        function onRefreshRequested() {
            files.resetting = true
            Qt.callLater(() => { files.resetting = false })
        }
    }

    onOpenRequested: (path) => {
        if (!screenshotManager) return
        screenshotManager.openScreenshot(path)
        modeManager.closeAllModes()
    }

    onDeleteRequested: (path) => {
        if (screenshotManager) screenshotManager.deleteScreenshot(path)
    }

    onCopyRequested: (path) => {
        if (screenshotManager) screenshotManager.copyScreenshot(path)
    }
}
