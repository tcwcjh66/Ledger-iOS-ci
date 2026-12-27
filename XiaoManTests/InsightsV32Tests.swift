import XCTest
@testable import XiaoManLedger

// MARK: - v3.2 趣味生态单测：小鲸鱼养成 / 成就徽章 / 每日任务 / 冷知识与节日 / 消费人格 / 贴纸心情 / 主题皮肤

@MainActor
final class InsightsV32Tests: XCTestCase {

    private func fixedNow(_ y: Int = 2026, _ m: Int = 12, _ d: Int = 27) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 10; comps.minute = 30
        return DateKey.calendar.date(from: comps) ?? Date()
    }

    // MARK: 小鲸鱼

    func testMascotLevelsAndFeeding() {
        XCTAssertEqual(MascotEngine.totalFishForLevel(1), 0)
        XCTAssertEqual(MascotEngine.totalFishForLevel(2), 12)
        XCTAssertEqual(MascotEngine.totalFishForLevel(3), 36)
        XCTAssertEqual(MascotEngine.level(forTotalFish: 0), 1)
        XCTAssertEqual(MascotEngine.level(forTotalFish: 12), 2)
        XCTAssertEqual(MascotEngine.level(forTotalFish: 36), 3)
        XCTAssertEqual(MascotEngine.titles.count, 7)
        XCTAssertEqual(MascotEngine.accessories.count, 6)
        XCTAssertEqual(MascotEngine.unlockedAccessories(level: 1).count, 0)
        XCTAssertEqual(MascotEngine.unlockedAccessories(level: 3).count, 2)

        var st = MascotState()
        st.fish = 12; st.totalFish = 12; st.lastFedDay = ""
        XCTAssertTrue(MascotEngine.canFeed(state: st, today: "2026-12-27"))
        let fed = MascotEngine.feed(st, today: "2026-12-27")
        XCTAssertTrue(fed.ok)
        XCTAssertEqual(fed.state.fish, 9)
        XCTAssertEqual(fed.state.fedCount, 1)
        XCTAssertEqual(fed.state.totalFish, 14)
        XCTAssertFalse(fed.leveledUp)
        // 同一天不能重复喂
        let again = MascotEngine.feed(fed.state, today: "2026-12-27")
        XCTAssertFalse(again.ok)
        XCTAssertEqual(again.state.fish, 9)
        // 连续投喂到升级
        var s = fed.state
        s.lastFedDay = "2026-12-26"
        _ = MascotEngine.feed(s, today: "2026-12-27")
        var up = MascotState(); up.fish = 30; up.totalFish = 35; up.lastFedDay = "2026-12-26"
        let leveled = MascotEngine.feed(up, today: "2026-12-27")
        XCTAssertTrue(leveled.ok && leveled.leveledUp)
        XCTAssertEqual(MascotEngine.level(forTotalFish: leveled.state.totalFish), 3)
    }

    func testMascotStreakAndAward() {
        var st = MascotState()
        st = MascotEngine.checkIn(st, today: "2026-12-25", yesterday: "2026-12-24")
        XCTAssertEqual(st.streakDays, 1)
        let same = MascotEngine.checkIn(st, today: "2026-12-25", yesterday: "2026-12-24")
        XCTAssertEqual(same.streakDays, 1)
        st = MascotEngine.checkIn(st, today: "2026-12-26", yesterday: "2026-12-25")
        XCTAssertEqual(st.streakDays, 2)
        st = MascotEngine.checkIn(st, today: "2026-12-27", yesterday: "2026-12-26")
        XCTAssertEqual(st.streakDays, 3)
        XCTAssertEqual(st.bestStreak, 3)
        // 断签后重置
        st = MascotEngine.checkIn(st, today: "2026-12-30", yesterday: "2026-12-29")
        XCTAssertEqual(st.streakDays, 1)
        XCTAssertEqual(st.bestStreak, 3)

        var m = MascotState()
        let seeded = MascotEngine.awardForRecords(m, previousCount: 10, currentCount: 13, seeded: false)
        XCTAssertEqual(seeded.earned, 0)
        m = MascotState()
        let earned = MascotEngine.awardForRecords(m, previousCount: 10, currentCount: 13, seeded: true)
        XCTAssertEqual(earned.earned, 3)
        XCTAssertEqual(earned.state.fish, m.fish + 3)
        XCTAssertEqual(earned.state.totalFish, m.totalFish + 3)
        let capped = MascotEngine.awardForRecords(m, previousCount: 0, currentCount: 80, seeded: true)
        XCTAssertEqual(capped.earned, 50)
        XCTAssertFalse(MascotEngine.pokeLine(m).isEmpty)
    }

    // MARK: 成就与每日任务

    func testAchievementsCatalogAndUnlock() {
        XCTAssertEqual(AchievementEngine.catalog.count, 22)
        XCTAssertEqual(AchievementEngine.catalog.filter { $0.hidden }.count, 3)
        XCTAssertEqual(Set(AchievementEngine.catalog.map { $0.id }).count, 22)
        XCTAssertTrue(AchievementEngine.catalog.allSatisfy { $0.rewardFish > 0 && !$0.title.isEmpty && !$0.hint.isEmpty })

        var input = AchievementInput()
        XCTAssertTrue(AchievementEngine.unlockedIDs(input: input).isEmpty)
        XCTAssertEqual(AchievementEngine.progress(id: "first_tx", input: input).target, 1)
        input.totalCount = 1
        XCTAssertTrue(AchievementEngine.isUnlocked("first_tx", input: input))
        input.totalCount = 10
        XCTAssertTrue(AchievementEngine.isUnlocked("tx_10", input: input))
        XCTAssertFalse(AchievementEngine.isUnlocked("tx_100", input: input))
        input.hasTinyAmount = true
        XCTAssertTrue(AchievementEngine.isUnlocked("tiny", input: input))
        input.hasFortuneNote = true
        XCTAssertTrue(AchievementEngine.isUnlocked("fortune", input: input))
        input.streakDays = 30
        XCTAssertTrue(AchievementEngine.isUnlocked("streak_30", input: input))
        XCTAssertFalse(AchievementEngine.isUnlocked("streak_100", input: input))
        XCTAssertEqual(AchievementEngine.progress(id: "tx_100", input: input).current, 10)
        XCTAssertEqual(AchievementEngine.unlockedIDs(input: input).count, Set(AchievementEngine.unlockedIDs(input: input)).count)
    }

    func testDailyQuests() {
        XCTAssertEqual(DailyQuestEngine.daily.count, 3)
        XCTAssertEqual(Set(DailyQuestEngine.daily.map { $0.id }).count, 3)
        let now = fixedNow()
        let tx = Tx(id: "q1", type: .expense, amount: 12, categoryId: "food", accountId: "wx", toAccountId: nil, date: DateKey.key(from: now), note: "", goalId: nil, recurringId: nil, createdAt: now)
        XCTAssertEqual(DailyQuestEngine.progress(questId: "record", todayTxs: [], decoratedToday: 0, viewedStatsToday: false), 0)
        XCTAssertEqual(DailyQuestEngine.progress(questId: "record", todayTxs: [tx], decoratedToday: 0, viewedStatsToday: false), 1)
        XCTAssertEqual(DailyQuestEngine.progress(questId: "tag", todayTxs: [tx], decoratedToday: 1, viewedStatsToday: false), 1)
        XCTAssertEqual(DailyQuestEngine.progress(questId: "stats", todayTxs: [tx], decoratedToday: 1, viewedStatsToday: true), 1)
    }

    // MARK: 冷知识 / 节日 / 人格

    func testDailyFactsAndSeasonalEvents() {
        XCTAssertEqual(FunContent.facts.count, 20)
        let a = FunContent.dailyFact(dayKey: "2026-12-27")
        let b = FunContent.dailyFact(dayKey: "2026-12-27")
        XCTAssertEqual(a, b)
        XCTAssertFalse(a.text.isEmpty)
        let days = Set((1...40).map { FunContent.dailyFact(dayKey: String(format: "2026-12-%02d", min(31, $0))) })
        XCTAssertGreaterThan(days.count, 5)

        XCTAssertEqual(FunContent.seasonalEvent(now: fixedNow(2026, 1, 1))?.id, "newyear")
        XCTAssertEqual(FunContent.seasonalEvent(now: fixedNow(2026, 12, 25))?.id, "christmas")
        XCTAssertEqual(FunContent.seasonalEvent(now: fixedNow(2026, 11, 11))?.id, "double11")
        XCTAssertNil(FunContent.seasonalEvent(now: fixedNow(2026, 3, 15)))
        XCTAssertEqual(FunContent.monthlySurprise(ym: "2026-12"), FunContent.monthlySurprise(ym: "2026-12"))
        XCTAssertFalse(FunContent.monthlySurprise(ym: "2026-12").isEmpty)
    }

    func testSpendingPersona() {
        let now = fixedNow()
        let empty = PersonalityEngine.analyze(txs: [], categories: [], now: now)
        XCTAssertEqual(empty.code, "mystery")
        XCTAssertTrue(empty.traits.count >= 2)
        XCTAssertFalse(empty.advice.isEmpty)

        let data = Defaults.sampleState(now: now)
        let p = PersonalityEngine.analyze(txs: data.transactions, categories: data.categories, now: now)
        XCTAssertFalse(p.title.isEmpty)
        XCTAssertGreaterThan(p.sampleCount, 0)
        XCTAssertTrue((0...100).contains(p.topCategoryPercent))
        XCTAssertTrue((0...100).contains(p.smallAmountPercent))
        XCTAssertTrue((0..<6).contains(p.gradientIndex))
        XCTAssertFalse(p.subtitle.isEmpty)
    }

    // MARK: 贴纸心情

    func testDecorationsCatalogAndCodec() throws {
        XCTAssertEqual(DecorationCatalog.stickers.count, 12)
        XCTAssertEqual(DecorationCatalog.moods.count, 8)
        XCTAssertEqual(Set(DecorationCatalog.stickers).count, 12)
        XCTAssertEqual(DecorationCatalog.moodName("😋"), "满足")
        let empty = TxDecoration(sticker: "", mood: "", updatedAt: Date())
        XCTAssertTrue(empty.isEmpty)
        let deco = TxDecoration(sticker: "🍜", mood: "😋", updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertFalse(deco.isEmpty)
        let map = ["tx-1": deco, "tx-2": TxDecoration(sticker: "🐳", mood: "🥳", updatedAt: Date(timeIntervalSince1970: 1_800_000_100))]
        let back = DecorationFile.decode(DecorationFile.encode(map))
        XCTAssertEqual(back.count, 2)
        XCTAssertEqual(back["tx-1"]?.sticker, "🍜")
        XCTAssertEqual(back["tx-1"]?.mood, "😋")
        XCTAssertEqual(back["tx-2"]?.sticker, "🐳")
        XCTAssertTrue(DecorationFile.decode(Data("not json".utf8)).isEmpty)
    }

    // MARK: 主题皮肤

    func testThemeCatalog() {
        // v4+ 扩展到 12 套主题（含 v6 冰川透蓝 / 奶油海盐 / 落日汽水 / 极光薄荷）
        XCTAssertEqual(ThemeCatalog.packs.count, 12)
        XCTAssertEqual(Set(ThemeCatalog.packs.map { $0.id }).count, 12)
        XCTAssertEqual(ThemeCatalog.pack("candy").id, "candy")
        XCTAssertNotEqual(ThemeCatalog.pack("not-exist").id, "not-exist")
        XCTAssertNotEqual(ThemeCatalog.pack("candy").palette.blue, ThemeCatalog.pack("matcha").palette.blue)
        XCTAssertNotEqual(ThemeCatalog.pack("peach").palette.pageLight, ThemeCatalog.pack("vapor").palette.pageLight)
        XCTAssertTrue(ThemeCatalog.packs.allSatisfy { !$0.name.isEmpty && $0.previewColors.count >= 2 })
    }
}
