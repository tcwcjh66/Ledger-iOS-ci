import SwiftUI
import UIKit
import Observation

// MARK: - 设计令牌（iOS 26 Liquid Glass · 8 套主题皮肤 · 白→亮色渐变底板）

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    init(xmHex: String) {
        let cleaned = xmHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt32(cleaned, radix: 16) ?? 0x8E8E93
        self.init(hex: v)
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { trait in
            let v = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255,
                           green: CGFloat((v >> 8) & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

// MARK: - 主题皮肤（纯数据，XMColor 动态读取当前皮肤）

struct ThemePalette: Hashable, Codable, Sendable {
    var blue: UInt32
    var sky: UInt32
    var mint: UInt32
    var peach: UInt32
    var lemon: UInt32
    var lilac: UInt32
    var indigo: UInt32
    var purple: UInt32
    var pink: UInt32
    var red: UInt32
    var orange: UInt32
    var teal: UInt32
    var brown: UInt32
    var gray: UInt32
    var green: UInt32
    var textPrimary: UInt32
    var textSecondary: UInt32
    var textTertiary: UInt32
    var pageLight: [UInt32]
    var pageDark: [UInt32]
    var heroHexes: [UInt32]
    var assetHexes: [UInt32]
}

struct ThemePack: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var emoji: String
    var subtitle: String
    var palette: ThemePalette

    var previewColors: [Color] {
        [Color(hex: palette.heroHexes[0]), Color(hex: palette.heroHexes[1]), Color(hex: palette.heroHexes[2])]
    }
}

enum ThemeCatalog {
    static let packs: [ThemePack] = [
        ThemePack(id: "candy", name: "糖果蓝", emoji: "🐳", subtitle: "小鲸鱼的快乐老家", palette: ThemePalette(
            blue: 0x3EA5FF, sky: 0x7AD7FF, mint: 0x5FE0C4, peach: 0xFFB07C, lemon: 0xFFD45E, lilac: 0xB69CFF,
            indigo: 0x7B8CFF, purple: 0xC77DFF, pink: 0xFF7EB6, red: 0xFF6B7A, orange: 0xFFB347, teal: 0x4FD6D0,
            brown: 0xC9A27D, gray: 0xA3B0C4, green: 0x4CD97B, textPrimary: 0x17335E, textSecondary: 0x5F7699, textTertiary: 0x94A8C6,
            pageLight: [0xFFFFFF, 0xF0FAFF, 0xE2F5FF, 0xEEE9FF], pageDark: [0x0B1526, 0x112440, 0x17325C],
            heroHexes: [0x6FD3FF, 0x45AEFF, 0x8E9BFF], assetHexes: [0x8AD8FF, 0x63B4FF, 0x9BA0FF])),
        ThemePack(id: "matcha", name: "抹茶奶绿", emoji: "🍵", subtitle: "清新治愈的下午茶", palette: ThemePalette(
            blue: 0x35B58F, sky: 0x8FE3D0, mint: 0x6FE0B5, peach: 0xFFC49B, lemon: 0xFFE28A, lilac: 0xA8D8B0,
            indigo: 0x6FC7A8, purple: 0x9FD6A0, pink: 0xFFAFC4, red: 0xFF7D7D, orange: 0xFFB86B, teal: 0x4FD0B0,
            brown: 0xC4A46B, gray: 0x9FB5AC, green: 0x4CD980, textPrimary: 0x1E4A3D, textSecondary: 0x54796C, textTertiary: 0x8FAEA2,
            pageLight: [0xFFFFFF, 0xF2FBF6, 0xE6F8EF, 0xEEF9E4], pageDark: [0x0A1A16, 0x102A22, 0x173A30],
            heroHexes: [0x9CF2D6, 0x45CFAA, 0x86D9C0], assetHexes: [0xA9F0D8, 0x5ED4B5, 0x9ADFC0])),
        ThemePack(id: "peach", name: "蜜桃汽水", emoji: "🍑", subtitle: "冒粉红泡泡的夏天", palette: ThemePalette(
            blue: 0xFF8A72, sky: 0xFFB7A8, mint: 0xFFD3B8, peach: 0xFFB38F, lemon: 0xFFE0A3, lilac: 0xFFB8D0,
            indigo: 0xFF9A8C, purple: 0xFF9FC2, pink: 0xFF8FB0, red: 0xFF6B7A, orange: 0xFFB06B, teal: 0xFFC7A8,
            brown: 0xD9A98D, gray: 0xC4A8A8, green: 0x7FD9A0, textPrimary: 0x4A2A2A, textSecondary: 0x8A6460, textTertiary: 0xBC9C97,
            pageLight: [0xFFFFFF, 0xFFF7F3, 0xFFEDE6, 0xFFF2E8], pageDark: [0x1D1014, 0x2E1A20, 0x40242C],
            heroHexes: [0xFFC6B0, 0xFF8E7A, 0xFFB199], assetHexes: [0xFFD2BF, 0xFF9E8A, 0xFFC2A6])),
        ThemePack(id: "lemon", name: "柠檬苏打", emoji: "🍋", subtitle: "酸酸甜甜有元气", palette: ThemePalette(
            blue: 0xE8A900, sky: 0xFFE07A, mint: 0xBDE88A, peach: 0xFFC27A, lemon: 0xFFD84D, lilac: 0xF2D58A,
            indigo: 0xE8B84D, purple: 0xF0C86B, pink: 0xFFB38A, red: 0xFF7A6B, orange: 0xFFA63D, teal: 0x7FD9B0,
            brown: 0xC7A56B, gray: 0xBDB59F, green: 0x8FD980, textPrimary: 0x4A3B12, textSecondary: 0x857548, textTertiary: 0xC7B685,
            pageLight: [0xFFFFFF, 0xFFFDF0, 0xFFF8DC, 0xFFF5E6], pageDark: [0x1A160A, 0x2A2410, 0x3A3218],
            heroHexes: [0xFFF0A8, 0xFFD24D, 0xFFB347], assetHexes: [0xFFF2B8, 0xFFD866, 0xFFC078])),
        ThemePack(id: "lilac", name: "丁香梦境", emoji: "🔮", subtitle: "软乎乎的薰衣草田", palette: ThemePalette(
            blue: 0x8E7CFF, sky: 0xB7A8FF, mint: 0xA9D8F0, peach: 0xFFC2D8, lemon: 0xFFE6A8, lilac: 0xC9B4FF,
            indigo: 0x9C8CFF, purple: 0xC77DFF, pink: 0xFF9CC8, red: 0xFF7A8A, orange: 0xFFB88A, teal: 0x8FD8E0,
            brown: 0xBCA8C8, gray: 0xABA8C4, green: 0x8FD9B0, textPrimary: 0x2E265A, textSecondary: 0x6A608F, textTertiary: 0xA79EC7,
            pageLight: [0xFFFFFF, 0xF6F3FF, 0xEBE4FF, 0xF3ECFF], pageDark: [0x110E26, 0x1D1840, 0x2A245A],
            heroHexes: [0xC9B8FF, 0x927FFF, 0xC4A6FF], assetHexes: [0xD6C8FF, 0xA694FF, 0xCDB4FF])),
        ThemePack(id: "strawberry", name: "草莓牛奶", emoji: "🍓", subtitle: "甜度超标的少女心", palette: ThemePalette(
            blue: 0xFF6FA5, sky: 0xFFB0D0, mint: 0xFFD0DC, peach: 0xFFC2B0, lemon: 0xFFE8B8, lilac: 0xFFC4E8,
            indigo: 0xFF8FB8, purple: 0xD98CFF, pink: 0xFF7EB6, red: 0xFF5C7A, orange: 0xFFB38A, teal: 0x9FD8D8,
            brown: 0xD8A8B0, gray: 0xC9A8B8, green: 0x8FDCA8, textPrimary: 0x4C1F35, textSecondary: 0x8C5B73, textTertiary: 0xCFA3B6,
            pageLight: [0xFFFFFF, 0xFFF4F9, 0xFFE9F3, 0xFFF0F6], pageDark: [0x1E0E18, 0x321A28, 0x462438],
            heroHexes: [0xFFC2DC, 0xFF7FB0, 0xFFA8C8], assetHexes: [0xFFD0E2, 0xFF93BC, 0xFFB6D0])),
        ThemePack(id: "soda", name: "海盐苏打", emoji: "🌊", subtitle: "海风咸咸的清凉感", palette: ThemePalette(
            blue: 0x2DA8C9, sky: 0x7AD7E8, mint: 0x5FE0C4, peach: 0xFFC49B, lemon: 0xFFE28A, lilac: 0x9FC8F0,
            indigo: 0x5FA8E8, purple: 0x7FA8F0, pink: 0xFFA8C8, red: 0xFF7A8A, orange: 0xFFB86B, teal: 0x3FD0D0,
            brown: 0xB8A890, gray: 0x9FB4C0, green: 0x5FD9A0, textPrimary: 0x123C4A, textSecondary: 0x547A85, textTertiary: 0x94B3BA,
            pageLight: [0xFFFFFF, 0xEEFBFE, 0xDDF7FD, 0xE4F3FF], pageDark: [0x081A22, 0x0E2A36, 0x153C4C],
            heroHexes: [0xA9EFFF, 0x3FBADF, 0x7CA8FF], assetHexes: [0xBCF3FF, 0x56C6E4, 0x8AB4FF])),
        ThemePack(id: "vapor", name: "蒸汽波", emoji: "🌴", subtitle: "霓虹粉紫的复古梦", palette: ThemePalette(
            blue: 0xF25FA0, sky: 0x6FE3FF, mint: 0x7FF0D8, peach: 0xFFC49B, lemon: 0xFFE97A, lilac: 0xD9A8FF,
            indigo: 0x8E8CFF, purple: 0xC77DFF, pink: 0xFF6FB8, red: 0xFF5C8A, orange: 0xFF9F6B, teal: 0x4FD8E8,
            brown: 0xB89CC8, gray: 0xA8A0C8, green: 0x6FE0B0, textPrimary: 0x3A1B55, textSecondary: 0x7B5A96, textTertiary: 0xC0A4D6,
            pageLight: [0xFFFFFF, 0xFFF0FA, 0xE8F6FF, 0xF3E8FF], pageDark: [0x190A26, 0x2A1440, 0x3C1E5A],
            heroHexes: [0xFF9CCB, 0x9C8CFF, 0x6FE3FF], assetHexes: [0xFFB0D6, 0xA89CFF, 0x8AE8FF])),
        ThemePack(id: "glacier", name: "冰川透蓝", emoji: "🧊", subtitle: "白到冰蓝的液态玻璃，清透不冷", palette: ThemePalette(
            blue: 0x4FB8FF, sky: 0x8FD9FF, mint: 0x7FE3D0, peach: 0xFFC2A6, lemon: 0xFFE48A, lilac: 0xBFCBFF,
            indigo: 0x7EA8FF, purple: 0xB7B2FF, pink: 0xFFA8CB, red: 0xFF7C8C, orange: 0xFFB877, teal: 0x63D7E0,
            brown: 0xC9B09A, gray: 0xA6B8CC, green: 0x66DDA0, textPrimary: 0x14365D, textSecondary: 0x5B7898, textTertiary: 0x91A9C2,
            pageLight: [0xFFFFFF, 0xF2FAFF, 0xE4F5FF, 0xEDF2FF], pageDark: [0x081626, 0x0E2842, 0x14395E],
            heroHexes: [0x9FE2FF, 0x55BBFF, 0x8CA8FF], assetHexes: [0xB0E9FF, 0x6FC7FF, 0x9FB7FF])),
        ThemePack(id: "cream", name: "奶油海盐", emoji: "🫧", subtitle: "奶油白搭配浅海盐蓝，软乎乎清爽", palette: ThemePalette(
            blue: 0x62B8FF, sky: 0xA9DEFF, mint: 0x8FE6D2, peach: 0xFFD0B8, lemon: 0xFFE8A8, lilac: 0xD6CCFF,
            indigo: 0x8DB6FF, purple: 0xC8B8FF, pink: 0xFFB8CF, red: 0xFF8A96, orange: 0xFFC28C, teal: 0x7EDCE0,
            brown: 0xD6B79F, gray: 0xB6C4D4, green: 0x84E0B0, textPrimary: 0x1B3A58, textSecondary: 0x647E96, textTertiary: 0x9EB1C4,
            pageLight: [0xFFFFFF, 0xFBFDFF, 0xF0F8FF, 0xFFF8F2], pageDark: [0x0C1824, 0x14283A, 0x1B3A50],
            heroHexes: [0xBDE8FF, 0x78C6FF, 0xFFD3B8], assetHexes: [0xC8EEFF, 0x8CD0FF, 0xFFDCC6])),
        ThemePack(id: "sodaPop", name: "落日汽水", emoji: "🌇", subtitle: "蜜桃橘到奶油紫的晚霞渐变", palette: ThemePalette(
            blue: 0xFF9B7E, sky: 0xFFC4A8, mint: 0xFFE0B0, peach: 0xFFB89A, lemon: 0xFFE88F, lilac: 0xFFC0DC,
            indigo: 0xFF9E94, purple: 0xD7A8FF, pink: 0xFF8FB8, red: 0xFF7386, orange: 0xFFB36B, teal: 0xFFD0B8,
            brown: 0xD4A88F, gray: 0xC8AEB0, green: 0x96DEAA, textPrimary: 0x4A2B30, textSecondary: 0x8C6570, textTertiary: 0xC3A2AD,
            pageLight: [0xFFFFFF, 0xFFF7F2, 0xFFEBE0, 0xF6ECFF], pageDark: [0x1D1017, 0x301925, 0x442236],
            heroHexes: [0xFFD1B8, 0xFF9A80, 0xC9A6FF], assetHexes: [0xFFDCC8, 0xFFAE96, 0xD8BCFF])),
        ThemePack(id: "aurora", name: "极光薄荷", emoji: "🌌", subtitle: "薄荷青与极光蓝交叠的梦幻感", palette: ThemePalette(
            blue: 0x3FC9C2, sky: 0x88E8E0, mint: 0x7FEFD0, peach: 0xFFC6A8, lemon: 0xFFE596, lilac: 0xB6C8FF,
            indigo: 0x5F9FFF, purple: 0xA9A0FF, pink: 0xFFA6CC, red: 0xFF7E94, orange: 0xFFB880, teal: 0x48D8D8,
            brown: 0xBDB0A0, gray: 0xA2BEC6, green: 0x62E0A8, textPrimary: 0x123D4E, textSecondary: 0x527888, textTertiary: 0x8EAFBA,
            pageLight: [0xFFFFFF, 0xF1FCFB, 0xE4F8FF, 0xEEF2FF], pageDark: [0x081A22, 0x0E2E3A, 0x173E55],
            heroHexes: [0x9CF3E4, 0x43C9C8, 0x6FA8FF], assetHexes: [0xB0F5EA, 0x5AD5D5, 0x88B8FF]))
    ]

    static func pack(_ id: String) -> ThemePack { packs.first { $0.id == id } ?? packs[0] }
}

@Observable
final class ThemeManager {
    static let shared = ThemeManager()
    static let storageKey = "xm.theme"
    static let usedKey = "xm.theme.used"
    static let customKey = "xm.theme.custom"
    var customPalette: ThemePalette?

    var currentID: String {
        didSet {
            UserDefaults.standard.set(currentID, forKey: Self.storageKey)
            var used = UserDefaults.standard.stringArray(forKey: Self.usedKey) ?? ["candy"]
            if !used.contains(currentID) { used.append(currentID); UserDefaults.standard.set(used, forKey: Self.usedKey) }
        }
    }

    var pack: ThemePack {
        if currentID == "custom", let p = customPalette {
            return ThemePack(id: "custom", name: "我的主题", emoji: "🎨", subtitle: "自己调出来的专属配色", palette: p)
        }
        return ThemeCatalog.pack(currentID)
    }
    static var usedThemesCount: Int { max(1, (UserDefaults.standard.stringArray(forKey: usedKey) ?? ["candy"]).count) }

    private init() {
        var loadedCustom: ThemePalette?
        if let raw = UserDefaults.standard.data(forKey: Self.customKey),
           let p = try? JSONDecoder().decode(ThemePalette.self, from: raw) {
            loadedCustom = p
        }
        customPalette = loadedCustom
        let saved = UserDefaults.standard.string(forKey: Self.storageKey) ?? "candy"
        if ThemeCatalog.packs.contains(where: { $0.id == saved }) {
            currentID = saved
        } else if saved == "custom", loadedCustom != nil {
            currentID = "custom"
        } else {
            currentID = "candy"
        }
    }

    func select(_ id: String) {
        let valid = ThemeCatalog.packs.contains(where: { $0.id == id }) || (id == "custom" && customPalette != nil)
        guard valid, id != currentID else { return }
        currentID = id
    }

    /// 保存用户自定义的白蓝底板 / 主色 / 糖果色并立即启用
    func saveCustom(_ palette: ThemePalette) {
        customPalette = palette
        if let raw = try? JSONEncoder().encode(palette) {
            UserDefaults.standard.set(raw, forKey: Self.customKey)
        }
        currentID = "custom"
    }

    func clearCustom() {
        customPalette = nil
        UserDefaults.standard.removeObject(forKey: Self.customKey)
        if currentID == "custom" { currentID = "candy" }
    }
}

enum XMColor {
    private static var p: ThemePalette { ThemeManager.shared.pack.palette }

    // 品牌主色 & 糖果色（随主题皮肤动态变化）
    static var blue: Color { Color(hex: p.blue) }
    static var sky: Color { Color(hex: p.sky) }
    static var mint: Color { Color(hex: p.mint) }
    static var peach: Color { Color(hex: p.peach) }
    static var lemon: Color { Color(hex: p.lemon) }
    static var lilac: Color { Color(hex: p.lilac) }
    static var indigo: Color { Color(hex: p.indigo) }
    static var purple: Color { Color(hex: p.purple) }
    static var pink: Color { Color(hex: p.pink) }
    static var red: Color { Color(hex: p.red) }
    static var orange: Color { Color(hex: p.orange) }
    static var teal: Color { Color(hex: p.teal) }
    static var brown: Color { Color(hex: p.brown) }
    static var gray: Color { Color(hex: p.gray) }
    static var green: Color { Color(hex: p.green) }

    static var textPrimary: Color { Color(light: p.textPrimary, dark: 0xF4F8FF) }
    static var textSecondary: Color { Color(light: p.textSecondary, dark: 0xB0C2DE) }
    static var textTertiary: Color { Color(light: p.textTertiary, dark: 0x7F93B3) }

    static var cardStroke: Color { Color.white.opacity(0.62) }
    static var separator: Color { Color(light: p.blue, dark: 0xFFFFFF).opacity(0.10) }
    static var track: Color { Color(light: p.blue, dark: 0xFFFFFF).opacity(0.12) }
    static var selectorFill: Color { Color(light: 0xFFFFFF, dark: 0x2E4668) }
    static var iconPlate: Color { Color(light: 0xFFFFFF, dark: 0x1E3354).opacity(0.76) }

    static var pageLight: [Color] { p.pageLight.map { Color(hex: $0) } }
    static var pageDark: [Color] { p.pageDark.map { Color(hex: $0) } }

    static var heroGradient: LinearGradient {
        LinearGradient(colors: p.heroHexes.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var assetGradient: LinearGradient {
        LinearGradient(colors: p.assetHexes.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var mintGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: p.mint).opacity(0.55), Color(hex: p.teal)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var peachGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: p.peach).opacity(0.55), Color(hex: p.orange)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var lemonGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: p.lemon).opacity(0.5), Color(hex: p.orange)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var lilacGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: p.lilac).opacity(0.55), Color(hex: p.purple)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var funColors: [Color] {
        [sky, mint, peach, lemon, lilac, pink]
    }
    static var funGradients: [LinearGradient] {
        [
            LinearGradient(colors: [Color(hex: p.sky), Color(hex: p.blue)], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [Color(hex: p.mint).opacity(0.7), Color(hex: p.teal)], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [Color(hex: p.peach).opacity(0.7), Color(hex: p.orange)], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [Color(hex: p.lemon).opacity(0.75), Color(hex: 0xFFD45E)], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [Color(hex: p.lilac).opacity(0.75), Color(hex: p.purple)], startPoint: .topLeading, endPoint: .bottomTrailing),
            LinearGradient(colors: [Color(hex: p.pink).opacity(0.65), Color(hex: p.pink)], startPoint: .topLeading, endPoint: .bottomTrailing)
        ]
    }

    static func hex(_ string: String) -> Color { Color(xmHex: string) }
}

enum XMFont {
    /// 跟随系统动态字体（最大放大 1.28 倍，避免大字号撑坏卡片布局）
    static func scaled(_ size: CGFloat) -> CGFloat {
        let v = UIFontMetrics.default.scaledValue(for: size)
        return min(max(size, v), size * 1.28)
    }
    static func amount(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: scaled(size), weight: weight, design: .rounded).monospacedDigit()
    }
    static func rounded(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: scaled(size), weight: weight, design: .rounded)
    }
}

enum XMAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
