import Foundation
import Observation
import SwiftUI

// MARK: - 趣味状态仓库：小鲸鱼养成 / 每日任务 / 成就徽章 / 彩蛋庆祝（本机 UserDefaults 持久化）

struct FunCelebration: Identifiable, Equatable {
    let id = UUID()
    var emoji: String
    var message: String
}

private struct FunPersisted: Codable {
    var mascot: MascotState = MascotState()
    var lastRecordCount: Int? = nil
    var achievedIDs: [String] = []
    var questDay: String = ""
    var claimedQuestIDs: [String] = []
    var viewedStatsDay: String = ""
}

@MainActor
@Observable
final class FunStore {
    static let shared = FunStore()
    private static let storageKey = "xm.fun.v32.state"

    var mascot: MascotState = MascotState()
    private(set) var achievedIDs: [String] = []
    private(set) var lastRecordCount: Int? = nil
    private(set) var questDay: String = ""
    private(set) var claimedQuestIDs: [String] = []
    private(set) var viewedStatsDay: String = ""
    var celebration: FunCelebration? = nil
    var lastSyncedEarned: Int = 0

    private init() {
        if let raw = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(FunPersisted.self, from: raw) {
            mascot = saved.mascot
            achievedIDs = saved.achievedIDs
            lastRecordCount = saved.lastRecordCount
            questDay = saved.questDay
            claimedQuestIDs = saved.claimedQuestIDs
            viewedStatsDay = saved.viewedStatsDay
        }
    }

    private func persist() {
        let p = FunPersisted(mascot: mascot, lastRecordCount: lastRecordCount, achievedIDs: achievedIDs,
                             questDay: questDay, claimedQuestIDs: claimedQuestIDs, viewedStatsDay: viewedStatsDay)
        if let raw = try? JSONEncoder().encode(p) { UserDefaults.standard.set(raw, forKey: Self.storageKey) }
    }

    // MARK: 派生

    var level: Int { MascotEngine.level(forTotalFish: mascot.totalFish) }
    var titleInfo: MascotTitle { MascotEngine.title(forLevel: level) }
    var levelProgress: (level: Int, current: Int, needed: Int, fraction: Double) { MascotEngine.levelProgress(totalFish: mascot.totalFish) }
    var currentAccessory: MascotAccessory? { WhaleShopEngine.accessory(mascot.accessoryId) }
    var unlockedAccessories: [MascotAccessory] { WhaleShopEngine.allAccessories().filter { isUnlocked($0) } }
    func isUnlocked(_ accessory: MascotAccessory) -> Bool {
        level >= accessory.requiredLevel || mascot.ownedAccessoryIds.contains(accessory.id)
    }
    var today: String { DateKey.todayKey() }
    var canFeedToday: Bool { MascotEngine.canFeed(state: mascot, today: today) }
    var fedToday: Bool { mascot.lastFedDay == today }

    // MARK: 同步（记账数据 → 小鱼干 / 连续打卡 / 徽章）

    @discardableResult
    func sync(store: LedgerStore, now: Date = Date(), silent: Bool = false) -> [Badge] {
        let today = DateKey.key(from: now)
        let yesterday = DateKey.key(from: DateKey.addDays(-1, to: now))
        var m = mascot
        var earned = 0
        let count = store.data.transactions.count
        if let prev = lastRecordCount {
            let r = MascotEngine.awardForRecords(m, previousCount: prev, currentCount: count, seeded: true)
            m = r.state; earned += r.earned
        }
        lastRecordCount = count
        if store.data.transactions.contains(where: { $0.date == today && $0.type != .transfer }) {
            m = MascotEngine.checkIn(m, today: today, yesterday: yesterday)
        }
        if questDay != today { questDay = today; claimedQuestIDs = [] }
        mascot = m
        lastSyncedEarned = earned

        let input = makeInput(store: store, now: now)
        let unlocked = AchievementEngine.unlockedIDs(input: input)
        let newly = unlocked.filter { !achievedIDs.contains($0) }
        if !newly.isEmpty {
            var added = 0
            for id in newly {
                achievedIDs.append(id)
                added += AchievementEngine.catalog.first { $0.id == id }?.rewardFish ?? 5
            }
            mascot.fish += added
            mascot.totalFish += added
            persist()
            let names = AchievementEngine.catalog.filter { newly.contains($0.id) }.prefix(2).map { "\($0.emoji)\($0.title)" }.joined(separator: "、")
            if !silent {
                celebrate(message: "解锁新成就：\(names)（+\(added) 小鱼干）", emoji: "🏅", haptic: false)
            }
        } else {
            persist()
        }
        return AchievementEngine.catalog.filter { newly.contains($0.id) }
    }

    func makeInput(store: LedgerStore, now: Date = Date()) -> AchievementInput {
        let data = store.data
        let ym = DateKey.currentYM(now: now)
        let st = LedgerMath.monthStats(ym, txs: data.transactions)
        let today = DateKey.key(from: now)
        var input = AchievementInput()
        input.totalCount = data.transactions.count
        input.expenseCount = data.transactions.filter { $0.type == .expense }.count
        input.incomeCount = data.transactions.filter { $0.type == .income }.count
        input.todayCount = data.transactions.filter { $0.date == today && $0.type != .transfer }.count
        input.streakDays = mascot.streakDays
        input.bestStreak = mascot.bestStreak
        input.monthExpense = st.expense
        input.monthIncome = st.income
        input.totalBudget = data.settings.totalBudget
        input.budgetKept = data.settings.totalBudget > 0 && st.count > 0 && st.expense <= data.settings.totalBudget
        input.booksCount = store.liveBooks.count
        input.debtsCount = store.debts.count
        input.aaDebtsCount = store.debts.filter { $0.counterparty.hasPrefix("AA 分账") }.count
        input.installmentsCount = store.installments.count
        input.foreignCount = data.transactions.filter { $0.isForeignCurrency }.count
        input.tagsCount = TagEngine.allTags(in: data.transactions).count
        input.goalsDone = data.goals.filter { $0.target > 0 && store.goalSaved($0.id) >= $0.target }.count
        input.decoratedCount = store.decorations.values.filter { !$0.isEmpty }.count
        input.monthsTracked = Set(data.transactions.map { String($0.date.prefix(7)) }).count
        input.hasTinyAmount = data.transactions.contains { $0.type == .expense && abs($0.amount - 0.01) < 0.005 }
        input.hasFortuneNote = data.transactions.contains { $0.note.contains("暴富") }
        input.fedCount = mascot.fedCount
        input.themesUsed = ThemeManager.usedThemesCount
        return input
    }

    func isAchieved(_ id: String) -> Bool { achievedIDs.contains(id) }

    // MARK: 小鲸鱼互动

    func feed() {
        let r = MascotEngine.feed(mascot, today: today)
        guard r.ok else {
            celebrate(message: fedToday ? "今天已经喂过啦，明天再来～" : "小鱼干不够啦，去记一笔攒鱼干吧！", emoji: "🐟", haptic: true)
            return
        }
        mascot = r.state
        persist()
        if r.leveledUp {
            let t = titleInfo
            celebrate(message: "升级啦！现在是 Lv.\(level)「\(t.title)」", emoji: "🎉", haptic: true)
        } else {
            celebrate(message: "小鲸鱼吃得好开心 🐟 经验 +2", emoji: "🐳", haptic: true)
        }
    }

    func poke() -> String {
        mascot.pokeCount += 1
        let line = MascotEngine.pokeLine(mascot)
        persist()
        Haptics.soft()
        return line
    }

    func selectAccessory(_ id: String) {
        if id.isEmpty { mascot.accessoryId = ""; persist(); Haptics.tap(); return }
        guard let acc = WhaleShopEngine.accessory(id), isUnlocked(acc) else { return }
        mascot.accessoryId = id
        persist()
        Haptics.coin()
    }

    /// v3.6 鱼干商店：花小鱼干买限定配饰；买完自动戴上
    @discardableResult
    func buyAccessory(_ id: String) -> Bool {
        let result = WhaleShopEngine.buy(state: mascot, itemId: id)
        guard result.ok else {
            celebrate(message: result.message, emoji: "🐟", haptic: true)
            return false
        }
        mascot = result.state
        mascot.accessoryId = id
        persist()
        celebrate(message: result.message, emoji: "🛍️", haptic: true)
        return true
    }

    func award(fish: Int) {
        mascot.fish += fish
        mascot.totalFish += fish
        persist()
    }

    // MARK: 每日任务

    func questProgress(_ quest: DailyQuest, store: LedgerStore) -> Int {
        let todayKey = today
        let todayTxs = store.data.transactions.filter { $0.date == todayKey }
        let decoratedToday = todayTxs.filter { tx in
            guard let d = store.decoration(tx.id) else { return false }
            return !d.isEmpty && DateKey.key(from: d.updatedAt) == todayKey
        }.count
        return DailyQuestEngine.progress(questId: quest.id, todayTxs: todayTxs, decoratedToday: decoratedToday, viewedStatsToday: viewedStatsDay == todayKey)
    }

    func isQuestClaimed(_ quest: DailyQuest) -> Bool { claimedQuestIDs.contains(quest.id) }

    func isQuestDone(_ quest: DailyQuest, store: LedgerStore) -> Bool {
        questProgress(quest, store: store) >= quest.target
    }

    func claimQuest(_ quest: DailyQuest, store: LedgerStore) {
        guard !isQuestClaimed(quest), isQuestDone(quest, store: store) else { return }
        claimedQuestIDs.append(quest.id)
        award(fish: quest.rewardFish)
        celebrate(message: "任务完成：\(quest.title)（+\(quest.rewardFish) 小鱼干）", emoji: quest.emoji, haptic: true)
    }

    func markViewedStats() {
        let t = today
        guard viewedStatsDay != t else { return }
        viewedStatsDay = t
        persist()
    }

    // MARK: 庆祝

    func celebrate(message: String, emoji: String, haptic: Bool = true) {
        if haptic { Haptics.success() }
        celebration = FunCelebration(emoji: emoji, message: message)
    }

    func clearCelebration(_ id: UUID) {
        if celebration?.id == id { celebration = nil }
    }
}
