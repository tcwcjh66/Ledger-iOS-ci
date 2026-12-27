import SwiftUI

// Ledger · Watch 快速记账 2.0：支出 / 收入切换 + 金额键盘 + 分类 + 备注 + 快捷标签

struct WatchQuickAddView: View {
    @EnvironmentObject private var model: WatchModel
    @Environment(\.dismiss) private var dismiss

    @State private var amountText = ""
    @State private var categoryId = "food"
    @State private var note = ""
    @State private var isIncome = false

    private let expenseCats: [(String, String, String)] = [
        ("food", "🍜", "餐饮"), ("transport", "🚌", "交通"), ("shopping", "🛍️", "购物"),
        ("daily", "🧴", "日用"), ("fun", "🎮", "娱乐"), ("other", "✨", "其他")
    ]
    private let incomeCats: [(String, String, String)] = [
        ("salary", "💼", "工资"), ("bonus", "🎁", "奖金"), ("other", "✨", "其他")
    ]
    private var cats: [(String, String, String)] { isIncome ? incomeCats : expenseCats }
    private var amount: Double { Double(amountText) ?? 0 }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    typeButton(title: "支出", selected: !isIncome, tint: Color(red: 0.24, green: 0.65, blue: 1.0)) { isIncome = false }
                    typeButton(title: "收入", selected: isIncome, tint: Color.green) { isIncome = true }
                }
                .onChange(of: isIncome) { _, _ in
                    categoryId = isIncome ? "salary" : "food"
                }

                Text("\(isIncome ? "+" : "-") ¥ \(amountText.isEmpty ? "0" : amountText)")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(amount > 0 ? (isIncome ? Color.green : Color.white) : Color.white.opacity(0.5))
                    .minimumScaleFactor(0.6).lineLimit(1)

                TextField("备注（可选）", text: $note)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)

                HStack(spacing: 4) {
                    ForEach(isIncome ? ["工资", "红包", "兼职"] : ["午饭", "奶茶", "打车"], id: \.self) { tag in
                        Button(tag) { note = tag }
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                }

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
                    model.quickAdd(amount: amount, categoryId: categoryId, note: note, kind: isIncome ? "income" : "expense")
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

    private func typeButton(title: String, selected: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(selected ? tint.opacity(0.75) : Color.white.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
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