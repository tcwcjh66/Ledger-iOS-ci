import AppIntents
import SwiftUI
import WidgetKit

// MARK: - v8.0 系统融合 3.0：控制中心直达 v8 工程中心与 AI 财务总监

struct OpenV8StudioControlIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Ledger v8 工程中心"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://v8")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

struct OpenV8DirectorControlIntent: AppIntent {
    static var title: LocalizedStringResource = "问 Ledger 财务总监"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://v8?focus=director")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerV8StudioControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.v8studio") {
            ControlWidgetButton(action: OpenV8StudioControlIntent()) {
                Label("v8 工程中心", systemImage: "square.grid.2x2.fill")
            }
        }
        .displayName("Ledger v8 工程中心")
        .description("从控制中心直达复式内核、全渠道流水线、同步 4.0 与长期规划")
    }
}

@available(iOS 18.0, *)
struct LedgerV8DirectorControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.v8director") {
            ControlWidgetButton(action: OpenV8DirectorControlIntent()) {
                Label("AI 财务总监", systemImage: "sparkles")
            }
        }
        .displayName("Ledger AI 财务总监")
        .description("从控制中心直接打开端侧 AI 财务总监，查看本月支出与预算建议")
    }
}