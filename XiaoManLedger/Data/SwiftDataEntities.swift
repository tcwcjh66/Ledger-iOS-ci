import Foundation
import SwiftData

// MARK: - SwiftData 持久化实体（仅存字段，不含业务逻辑；业务全部在 Core 的纯值类型上做）

@Model
final class SettingsEntity {
    var isSample: Bool = true
    var nickname: String = "Ledger 用户"
    var lastAccountId: String?
    var recurringSinceYM: String = ""
    var totalBudget: Double = 2000
    var createdAt: Date = Date()
    var schemaVersion: Int = 2
    var faceIDLock: Bool = false
    var reminderEnabled: Bool = false
    var reminderHour: Int = 20
    var liveActivityEnabled: Bool = false
    var lastBudgetAlertYM: String = ""

    init(_ s: LedgerSettings) {
        isSample = s.isSample
        nickname = s.nickname
        lastAccountId = s.lastAccountId
        recurringSinceYM = s.recurringSinceYM
        totalBudget = s.totalBudget
        createdAt = s.createdAt
        schemaVersion = 2
        faceIDLock = s.faceIDLock
        reminderEnabled = s.reminderEnabled
        reminderHour = s.reminderHour
        liveActivityEnabled = s.liveActivityEnabled
        lastBudgetAlertYM = s.lastBudgetAlertYM
    }

    var domain: LedgerSettings {
        LedgerSettings(nickname: nickname, isSample: isSample, lastAccountId: lastAccountId,
                       recurringSinceYM: recurringSinceYM, totalBudget: totalBudget, createdAt: createdAt,
                       faceIDLock: faceIDLock, reminderEnabled: reminderEnabled, reminderHour: reminderHour,
                       liveActivityEnabled: liveActivityEnabled, lastBudgetAlertYM: lastBudgetAlertYM)
    }
}

@Model
final class AccountEntity {
    var id: String = ""
    var name: String = ""
    var typeRaw: String = "debit"
    var icon: String = "💳"
    var colorHex: String = "#0A7CFF"
    var initial: Double = 0
    var creditLimit: Double = 0
    var sortIndex: Int = 0

    init(_ a: LedgerAccount, sortIndex: Int) {
        id = a.id; name = a.name; typeRaw = a.type.rawValue; icon = a.icon
        colorHex = a.colorHex; initial = a.initial; creditLimit = a.creditLimit; self.sortIndex = sortIndex
    }

    var domain: LedgerAccount {
        LedgerAccount(id: id, name: name, type: AccountKind(rawValue: typeRaw) ?? .debit, icon: icon,
                      colorHex: colorHex, initial: initial, creditLimit: creditLimit)
    }
}

@Model
final class CategoryEntity {
    var id: String = ""
    var name: String = ""
    var icon: String = "✨"
    var colorHex: String = "#8E8E93"
    var typeRaw: String = "expense"
    var budget: Double = 0
    var sortIndex: Int = 0

    init(_ c: LedgerCategory, sortIndex: Int) {
        id = c.id; name = c.name; icon = c.icon; colorHex = c.colorHex
        typeRaw = c.type.rawValue; budget = c.budget; self.sortIndex = sortIndex
    }

    var domain: LedgerCategory {
        LedgerCategory(id: id, name: name, icon: icon, colorHex: colorHex,
                       type: CategoryKind(rawValue: typeRaw) ?? .expense, budget: budget)
    }
}

@Model
final class TxEntity {
    var id: String = ""
    var typeRaw: String = "expense"
    var amount: Double = 0
    var categoryId: String?
    var accountId: String = ""
    var toAccountId: String?
    var date: String = ""
    var note: String = ""
    var goalId: String?
    var recurringId: String?
    var createdAt: Date = Date()
    var currency: String? = nil
    var originalAmount: Double? = nil

    init(_ t: Tx) {
        id = t.id; typeRaw = t.type.rawValue; amount = t.amount; categoryId = t.categoryId
        accountId = t.accountId; toAccountId = t.toAccountId; date = t.date; note = t.note
        goalId = t.goalId; recurringId = t.recurringId; createdAt = t.createdAt
        currency = t.currency; originalAmount = t.originalAmount
    }

    var domain: Tx {
        Tx(id: id, type: TxType(rawValue: typeRaw) ?? .expense, amount: amount, categoryId: categoryId,
           accountId: accountId, toAccountId: toAccountId, date: date, note: note, goalId: goalId,
           recurringId: recurringId, createdAt: createdAt, currency: currency, originalAmount: originalAmount)
    }
}

@Model
final class GoalEntity {
    var id: String = ""
    var name: String = ""
    var target: Double = 0
    var icon: String = "🎯"
    var colorHex: String = "#0A7CFF"
    var deadline: String?
    var createdAt: Date = Date()

    init(_ g: Goal) {
        id = g.id; name = g.name; target = g.target; icon = g.icon
        colorHex = g.colorHex; deadline = g.deadline; createdAt = g.createdAt
    }

    var domain: Goal {
        Goal(id: id, name: name, target: target, icon: icon, colorHex: colorHex, deadline: deadline, createdAt: createdAt)
    }
}

@Model
final class RecurringEntity {
    var id: String = ""
    var typeRaw: String = "expense"
    var amount: Double = 0
    var categoryId: String = ""
    var accountId: String = ""
    var day: Int = 1
    var note: String = ""
    var enabled: Bool = true
    var sinceYM: String = ""
    var createdAt: Date = Date()

    init(_ r: RecurringRule) {
        id = r.id; typeRaw = r.type.rawValue; amount = r.amount; categoryId = r.categoryId
        accountId = r.accountId; day = r.day; note = r.note; enabled = r.enabled
        sinceYM = r.sinceYM; createdAt = r.createdAt
    }

    var domain: RecurringRule {
        RecurringRule(id: id, type: TxType(rawValue: typeRaw) ?? .expense, amount: amount, categoryId: categoryId,
                      accountId: accountId, day: day, note: note, enabled: enabled, sinceYM: sinceYM, createdAt: createdAt)
    }
}