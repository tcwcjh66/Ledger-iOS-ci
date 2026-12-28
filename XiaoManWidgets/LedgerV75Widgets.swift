import AppIntents
import SwiftUI
import WidgetKit

// MARK: - v7.5 系统生态 2.0：控制中心直达本地 AI 周报与工程中心

struct OpenV75CoachControlIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Ledger 本地 AI 周报"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://v75?focus=coach")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerV75CoachControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.v75coach") {
            ControlWidgetButton(action: OpenV75CoachControlIntent()) {
                Label("本地 AI 周报", systemImage: "brain.head.profile")
            }
        }
        .displayName("Ledger 本地 AI 周报 2.0")
        .description("从控制中心直达本周消费周报、异常提醒与下一步建议")
    }
}