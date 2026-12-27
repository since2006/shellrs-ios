import SwiftUI

// Written by shell-rs's design/mobile/generate.py from its tokens.json: change that, not this.

/// The colours, each following the appearance around it.
enum Palette {
    static let bg = adaptive(light: 0xFFFFFFFF, dark: 0xFF1E1E1F)
    static let chrome = adaptive(light: 0xFFF6F6F7, dark: 0xFF262628)
    static let surface = adaptive(light: 0xFFF1F1F3, dark: 0xFF2C2C2F)
    static let selected = adaptive(light: 0xFFEBEBEE, dark: 0xFF3A3A3E)
    static let line = adaptive(light: 0xFFE2E2E5, dark: 0xFF38383B)
    static let control = adaptive(light: 0xFF85858C, dark: 0xFF8C8C93)
    static let track = adaptive(light: 0xFFDCDCE0, dark: 0xFF4A4A4F)
    static let scrim = adaptive(light: 0x52000000, dark: 0x80000000)
    static let text = adaptive(light: 0xFF1C1C1E, dark: 0xFFF2F2F4)
    static let textSoft = adaptive(light: 0xFF4C4C52, dark: 0xFFBCBCC2)
    static let textMuted = adaptive(light: 0xFF606067, dark: 0xFFA8A8AF)
    static let accent = adaptive(light: 0xFF00756B, dark: 0xFF00D9C5)
    static let onAccent = adaptive(light: 0xFFFFFFFF, dark: 0xFF04201F)
    static let ok = adaptive(light: 0xFF19702F, dark: 0xFF4ADE80)
    static let warn = adaptive(light: 0xFF9A4A00, dark: 0xFFFFB74D)
    static let danger = adaptive(light: 0xFFC62828, dark: 0xFFFF8A80)
    static let dangerFill = fixed(0xFFC62828)
    static let onDanger = fixed(0xFFFFFFFF)
    static let okMark = adaptive(light: 0xFF22964A, dark: 0xFF4ADE80)
    static let warnMark = adaptive(light: 0xFFD26900, dark: 0xFFFFB74D)
    static let dangerMark = adaptive(light: 0xFFDC3A32, dark: 0xFFFF8A80)
    static let folder = fixed(0xFFFFCA28)
    static let folderLine = adaptive(light: 0xFFA87900, dark: 0xFFFFCA28)
    static let chartIn = adaptive(light: 0xFF2A78D6, dark: 0xFF5B9EF0)
    static let chartOut = adaptive(light: 0xFFD95926, dark: 0xFFEB6834)
    static let brandNavy = fixed(0xFF082F63)
    static let brandCream = fixed(0xFFFFF9EB)
    static let brandCyan = fixed(0xFF00D9C5)
    static let termBg = fixed(0xFF1E1E1F)
    static let termText = fixed(0xFFE0E0E4)
    static let ansi0 = fixed(0xFF3B3B3D)
    static let ansi1 = fixed(0xFFF87171)
    static let ansi2 = fixed(0xFF4ADE80)
    static let ansi3 = fixed(0xFFFACC15)
    static let ansi4 = fixed(0xFF60A5FA)
    static let ansi5 = fixed(0xFFE879F9)
    static let ansi6 = fixed(0xFF22D3EE)
    static let ansi7 = fixed(0xFFD4D4D4)
    static let ansi8 = fixed(0xFF737373)
    static let ansi9 = fixed(0xFFFCA5A5)
    static let ansi10 = fixed(0xFF86EFAC)
    static let ansi11 = fixed(0xFFFDE047)
    static let ansi12 = fixed(0xFF93C5FD)
    static let ansi13 = fixed(0xFFF0ABFC)
    static let ansi14 = fixed(0xFF67E8F9)
    static let ansi15 = fixed(0xFFFAFAFA)
}

/// The gaps between things.
enum Space {
    static let x2: CGFloat = 2
    static let x4: CGFloat = 4
    static let x6: CGFloat = 6
    static let x8: CGFloat = 8
    static let x12: CGFloat = 12
    static let x16: CGFloat = 16
    static let x20: CGFloat = 20
    static let x24: CGFloat = 24
    static let x32: CGFloat = 32
}

/// The corners: the larger the thing, the larger.
enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
}

/// The sizes of controls, rows and panes.
enum Dimens {
    static let touch: CGFloat = 44
    static let row: CGFloat = 56
    static let rowCompact: CGFloat = 44
    static let rowSetting: CGFloat = 48
    static let header: CGFloat = 56
    static let tabBar: CGFloat = 56
    static let keyBar: CGFloat = 52
    static let key: CGFloat = 40
    static let toolStrip: CGFloat = 44
    static let sidebar: CGFloat = 220
    static let rail: CGFloat = 64
    static let listPane: CGFloat = 380
    static let toolPane: CGFloat = 320
    static let assistantPane: CGFloat = 360
    static let terminalMin: CGFloat = 400
    static let cursor: CGFloat = 3
    static let icon: CGFloat = 20
    static let iconLg: CGFloat = 22
    static let iconSm: CGFloat = 16
}

enum Opacity {
    static let disabled = 0.4
    static let stale = 0.6
}

/// The text styles: the system's font for people's words, JetBrains Mono for
/// machines'.
extension TypeStyle {
    static let pageTitle = TypeStyle(
        size: 28, line: 36, weight: .bold)
    static let paneTitle = TypeStyle(
        size: 24, line: 32, weight: .bold)
    static let panelTitle = TypeStyle(
        size: 17, line: 24, weight: .semibold)
    static let item = TypeStyle(
        size: 16, line: 21, weight: .regular)
    static let itemStrong = TypeStyle(
        size: 16, line: 21, weight: .semibold)
    static let body = TypeStyle(
        size: 15, line: 22, weight: .regular)
    static let prose = TypeStyle(
        size: 15, line: 24, weight: .regular)
    static let button = TypeStyle(
        size: 15, line: 20, weight: .semibold)
    static let section = TypeStyle(
        size: 13, line: 18, weight: .semibold)
    static let note = TypeStyle(
        size: 13, line: 18, weight: .regular)
    static let tab = TypeStyle(
        size: 11, line: 16, weight: .medium)
    static let dataLg = TypeStyle(
        size: 14, line: 20, weight: .regular, mono: true)
    static let code = TypeStyle(
        size: 13, line: 20, weight: .regular, mono: true)
    static let key = TypeStyle(
        size: 13, line: 20, weight: .medium, mono: true)
    static let data = TypeStyle(
        size: 12, line: 16, weight: .regular, mono: true)
    static let dataSm = TypeStyle(
        size: 11, line: 14, weight: .regular, mono: true)
    static let badge = TypeStyle(
        size: 11, line: 18, weight: .bold, mono: true)
    static let termPhone = TypeStyle(
        size: 12, line: 17, weight: .regular, mono: true)
    static let termTablet = TypeStyle(
        size: 14, line: 21, weight: .regular, mono: true)
}
