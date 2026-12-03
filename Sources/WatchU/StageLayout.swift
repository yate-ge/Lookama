import AppKit

enum CompanionWindowLayout {
    static let defaultSize = NSSize(width: 1040, height: 700)
    static let minimumSize = NSSize(width: 820, height: 560)

    static let topBar: CGFloat = 72
    static let topRowCenter: CGFloat = 30
    static let displayLabelCenter: CGFloat = 56
    static let bottomBar: CGFloat = 116
    static let sideInset: CGFloat = 24
    static let controlInset: CGFloat = 20
    static let trafficLightsReserve: CGFloat = 96
    static let titleGap: CGFloat = 12
    static let adjustGap: CGFloat = 12
    static let frameButtonInset: CGFloat = 12
    static let frameControlHeight: CGFloat = 30
    static let stripFadeWidth: CGFloat = 36
    static let noticeSideInset: CGFloat = 140

    static let editorWidth: CGFloat = 344
    static let editorMargin: CGFloat = 12
    static let editorReserve: CGFloat = 368
    static let editingBottomBar: CGFloat = 60

    static let settingsSize = NSSize(width: 740, height: 440)
    static let libraryMaximumWidth: CGFloat = 880
    static let newSchemeWidth: CGFloat = 560

    static func stageArea(in size: CGSize, editing: Bool) -> CGRect {
        let right = editing ? editorReserve : sideInset
        let bottom = editing ? editingBottomBar : bottomBar
        return CGRect(x: sideInset, y: topBar,
                      width: max(0, size.width - sideInset - right),
                      height: max(0, size.height - topBar - bottom))
    }

    static func frameRect(in size: CGSize, aspectRatio: CGFloat, editing: Bool) -> CGRect {
        let area = stageArea(in: size, editing: editing)
        guard aspectRatio.isFinite, aspectRatio > 0, area.width > 0, area.height > 0 else { return area }
        let width = min(area.width, area.height * aspectRatio)
        let fitted = CGSize(width: width.rounded(), height: (width / aspectRatio).rounded(.toNearestOrEven))
        return CGRect(x: (area.midX - fitted.width / 2).rounded(), y: (area.midY - fitted.height / 2).rounded(),
                      width: fitted.width, height: fitted.height)
    }

    static func switcherCapacity(forWidth width: CGFloat) -> Int {
        if width >= 1040 { return 5 }
        if width >= 900 { return 4 }
        return 3
    }

    static func titleMaxWidth(center: CGFloat, statusMinX: CGFloat, editing: Bool) -> CGFloat {
        let limit: CGFloat = editing ? 160 : 240
        let right = 2 * (statusMinX - titleGap - center)
        let left = editing ? limit : 2 * (center - trafficLightsReserve)
        return max(80, min(limit, right, left))
    }

    static func thumbnailSize(aspectRatio: CGFloat) -> CGSize {
        guard aspectRatio.isFinite, aspectRatio > 0 else { return CGSize(width: 71, height: 40) }
        let width = 40 * aspectRatio
        if width <= 96 { return CGSize(width: max(16, width.rounded()), height: 40) }
        return CGSize(width: 96, height: max(16, (96 / aspectRatio).rounded()))
    }

    static func libraryColumns(forWidth width: CGFloat) -> Int { width < 960 ? 3 : 4 }
}
