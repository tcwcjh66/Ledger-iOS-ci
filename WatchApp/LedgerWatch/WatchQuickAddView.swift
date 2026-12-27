import SwiftUI

// Ledger · Watch 快速记账：金额数字键盘 + 常用分类（餐饮 / 交通 / 购物 / 日用 / 娱乐 / 其他）

struct WatchQuickAddView: View {
    @EnvironmentObject private var model: WatchModel
    @Environment(\.dismiss) private var dismiss

    @State private var amountText = ""
    @State private var categoryId = "food"
    @State private var note = ""

    private let cats: [(String, String, String)] = [
        ("food", "🍜", "餐饮"), ("transport", "🚌", "交通"), ("shopping", "🛍️", "购物"),
        ("daily", "🧴", "日用"), ("fun", "🎮", "娱乐"), ("other", "✨", "其他")
    ]
    private var amount: Double { Double(amountText) ?? 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(amountText.isEmpty ? "¥ 0" : "¥ \(amountText)")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(amount > 0 ? .primary : .secondary)
                    .minimumScaleFactor(0.6).lineLimit(1)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                    ForEach(0..<cats.count, id: \.self) { i in
                        let c = cats[i]
                        Button {
                            categoryId = c.0
                        } label: {
                            VStack(spacing: 2) {
                                Text(c.1).font(.system(size: 18))
                                Text(c.2).font(.system(size: 10, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(categoryId == c.0 ? Color(red: 0.24, green: 0.65, blue: 1.0).opacity(0.55) : Color.white.opacity(0.10),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 3), spacing: 5) {
                    ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"], id: \.self) { k in
                        Button {
                            press(k)
                        } label: {
                            Text(k).font(.system(size: 20, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button {
                    model.quickAdd(amount: amount, categoryId: categoryId, note: note)
                    dismiss()
                } label: {
                    Label("记好了", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.24, green: 0.65, blue: 1.0))
                .disabled(amount <= 0)
            }
        }
        .navigationTitle("记一笔")
    }

    private func press(_ key: String) {
        switch key {
        case "⌫":
            if !amountText.isEmpty { amountText.removeLast() }
        case ".":
            if amountText.isEmpty { amountText = "0." }
            else if !amountText.contains(".") { amountText += "." }
        default:
            if let dot = amountText.firstIndex(of: "."),
               amountText.distance(from: amountText.index(after: dot), to: amountText.endIndex) >= 2 { return }
            if amountText == "0" { amountText = key } else if amountText.count < 8 { amountText += key }
        }
    }
}
