import Foundation

// Ledger Core 冒烟测试：不依赖 XCTest / Xcode，Linux 或 macOS 上直接用 swiftc 编译运行
// 运行：bash Scripts/core_smoke.sh

func check(_ cond: Bool, _ msg: String, line: Int = #line) {
    if !cond { print("FAIL line \(line): \(msg)"); exit(1) }
}

let json = JSONDecoder()
json.dateDecodingStrategy = .iso8601
var comps = DateComponents(); comps.year = 2026; comps.month = 12; comps.day = 27; comps.hour = 10
let now = DateKey.calendar.date(from: comps)!
let data = Defaults.sampleState(now: now)

// 基础统计
let dec = LedgerMath.monthStats("2026-12", txs: data.transactions)
check(dec.expense > 0 && dec.count > 0, "2026-12 stats")

// 微信 / 支付宝账单
let wechat = """
微信支付账单明细
交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注
2026-12-01 08:12:33,商户消费,瑞幸咖啡,生椰拿铁,支出,¥9.90,零钱,支付成功,420001,1001,/
2026-12-02 12:30:00,商户消费,美团平台商户,午饭,支出,25.00,零钱通,支付成功,420002,1002,/
2026-12-03 09:00:00,微信红包,张三,/,收入,¥50.00,零钱,已存入零钱,420003,1003,/
2026-12-04 10:00:00,零钱提现,零钱,/,/,¥100.00,零钱,提现已到账,420004,1004,/
2026-12-05 11:00:00,商户消费,某商城,运动鞋,支出,¥199.00,招商银行信用卡,已全额退款,420005,1005,/
2026-12-06 18:20:00,商户消费,滴滴出行,打车,支出,¥18.50,零钱,支付成功,420006,1006,/
"""
let w = try StatementParser.parse(wechat)
check(w.source == .wechat && w.records.count == 4, "wechat parse")
check(w.records[0].amount == 9.90 && w.records[2].type == .income && w.records[3].amount == 18.50, "wechat fields")
check(w.records[2].note == "微信红包", "wechat trade type fallback")
let drafts = StatementImporter.drafts(for: w.records, data: data)
check(drafts.count == 4 && drafts[0].categoryId == "food" && drafts[0].accountId == "wx", "draft mapping")
check(drafts[2].categoryId == "redpacket", "redpacket mapping")

let alipay = """
支付宝交易记录明细查询
交易号\t商家订单号\t交易创建时间\t付款时间\t最近修改时间\t交易来源地\t类型\t交易对方\t商品名称\t金额（元）\t收/支\t交易状态\t服务费（元）\t成功退款（元）\t备注\t资金状态
20261201001\tM001\t2026-12-01 07:45:10\t\t\t支付宝网站\t即时到账付款\t学校食堂\t早餐\t6.00\t支出\t交易成功\t0.00\t0.00\t/\t已支出
20261202002\tM002\t2026-12-02 20:00:00\t\t\t支付宝网站\t即时到账付款\t淘宝某店\t衣服\t128.00\t支出\t交易关闭\t0.00\t0.00\t/\t等待付款
20261203003\tM003\t2026-12-03 10:10:10\t\t\t支付宝网站\t即时到账收款\t李四\t生活费\t1500.00\t收入\t交易成功\t0.00\t0.00\t/\t已收入
"""
let a = try StatementParser.parse(alipay)
check(a.source == .alipay && a.records.count == 2 && a.records[1].amount == 1500, "alipay parse")

// OCR 文本
let ocr = ReceiptTextParser.parse(lines: ["瑞幸咖啡（体育西路店）", "生椰拿铁 x1  ¥9.90", "合计 ¥9.90", "实付金额：¥9.90"], dateKey: "2026-12-27")
check(ocr.count == 1 && ocr[0].amount == 9.9 && ocr[0].counterparty.contains("瑞幸"), "receipt parser")

// 预测 / 年度
let f = LedgerMath.forecast(ym: "2026-12", txs: data.transactions, now: now)
check(f.isProjected && f.elapsedDays == 27 && f.totalDays == 31, "forecast meta")
check(abs(f.projectedExpense - Money.round2(dec.expense / 27.0 * 31.0)) < 0.05, "forecast value")
let past = LedgerMath.forecast(ym: "2026-11", txs: data.transactions, now: now)
check(!past.isProjected && past.projectedExpense == LedgerMath.monthStats("2026-11", txs: data.transactions).expense, "past forecast")
let ys = LedgerMath.yearStats(year: 2026, data: data)
check(ys.monthly.count == 12 && ys.count > 500 && ys.topCategory != nil && ys.maxSingle != nil, "year stats")

// 旧设置兼容
let legacy = "{\"nickname\":\"老用户\",\"isSample\":false,\"lastAccountId\":\"bank\",\"recurringSinceYM\":\"2026-12\",\"totalBudget\":1800,\"createdAt\":\"2026-12-01T00:00:00Z\"}"
let st = try json.decode(LedgerSettings.self, from: Data(legacy.utf8))
check(st.nickname == "老用户" && !st.faceIDLock && st.reminderHour == 20 && !st.liveActivityEnabled, "legacy settings decode")
var st2 = st; st2.faceIDLock = true; st2.reminderEnabled = true; st2.reminderHour = 8; st2.liveActivityEnabled = true
let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
let back = try json.decode(LedgerSettings.self, from: try enc.encode(st2))
check(back == st2, "settings roundtrip")

#if canImport(CryptoKit)
let sealed = try BackupCrypto.encrypt(Data("ledger".utf8), password: "123456")
check(BackupCrypto.isEncrypted(sealed) && (try BackupCrypto.decrypt(sealed, password: "123456")) == Data("ledger".utf8), "crypto roundtrip")
do { _ = try BackupCrypto.decrypt(sealed, password: "bad"); check(false, "wrong password should fail") } catch {}
#endif

// ===== v3.1 新能力 =====

// 1) 多账本编码 + 新建空白账本
let book = LedgerBook(id: "book-travel", name: "旅行账本", icon: "✈️", colorHex: "#5FE0C4", createdAt: now)
var shelf = BookShelfFile(books: [BookFactory.defaultBook, book], activeId: "default", payloads: ["default": data], debts: [], installments: [], fxOverrides: [:])
let shelfRaw = try BookShelfCodec.encode(shelf)
let shelfBack = try BookShelfCodec.decode(shelfRaw)
check(shelfBack.books.count == 2 && shelfBack.activeId == "default" && shelfBack.payloads["default"]?.transactions.count == data.transactions.count, "shelf codec")
// 旧版账本架（缺 debts/installments/fxOverrides）也能解码
let legacyShelf = "{\"schemaVersion\":1,\"books\":[],\"activeId\":\"default\",\"payloads\":{}}"
let ls = try BookShelfCodec.decode(Data(legacyShelf.utf8))
check(ls.debts.isEmpty && ls.installments.isEmpty && ls.fxOverrides.isEmpty, "legacy shelf decode")
let fresh = BookFactory.freshData(from: data, name: "旅行账本", now: now)
check(fresh.transactions.isEmpty && fresh.goals.isEmpty && fresh.accounts.count == 5 && fresh.categories.allSatisfy { $0.budget == 0 } && !fresh.settings.isSample, "fresh book")

// 2) 多币种
check(abs(CurrencyBook.toCNY(100, code: "USD") - 712.0) < 0.001, "USD to CNY")
check(abs(CurrencyBook.toCNY(100, code: "USD", overrides: ["USD": 7.5]) - 750.0) < 0.001, "override rate")
check(abs(CurrencyBook.fromCNY(712.0, code: "USD") - 100.0) < 0.001, "CNY to USD")
check(CurrencyBook.parseOverrides("USD=7.2, jpy=0.05, BAD=1, CNY=2") == ["USD": 7.2, "JPY": 0.05], "parse overrides")
check(CurrencyBook.parseOverrides("USD=-1") == [:], "reject negative rate")
check(CurrencyBook.format(1200, code: "JPY") == "¥1,200", "JPY format")
var fxTx = Tx(id: "fx1", type: .expense, amount: 71.2, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "[USD] coffee", goalId: nil, recurringId: nil, createdAt: now, currency: "USD", originalAmount: 10)
check(fxTx.isForeignCurrency && fxTx.displayAmount == "$10.00" && fxTx.convertedNote == "$10.00 ≈ ¥71.20", "foreign tx display")
fxTx.currency = nil
check(!fxTx.isForeignCurrency && fxTx.displayAmount == "¥71.20", "cny tx display")

// 3) 借还款 / AA
var d = Debt(id: "d1", counterparty: "小明", direction: .lend, amount: 100, paid: 0, dateKey: "2026-12-27", note: "", createdAt: now)
d = DebtEngine.repay(d, amount: 40)
check(d.remaining == 60 && !d.settled && abs(d.progress - 0.4) < 0.001, "debt repay")
d = DebtEngine.repay(d, amount: 999)
check(d.settled && d.remaining == 0, "debt settle clamp")
let borrow = Debt(id: "d2", counterparty: "小红", direction: .borrow, amount: 30, paid: 0, dateKey: "2026-12-27", note: "", createdAt: now)
check(DebtEngine.netReceivable([d, borrow]) == -30 && DebtEngine.total([d, borrow], direction: .lend) == 0, "debt totals")
let aa = AACalculator.split(total: 200, people: 4, tipRate: 0.1, iPaid: true)
check(aa.perPerson == 55 && aa.othersOweMe == 165 && aa.grandTotal == 220, "AA split")
check(AACalculator.makeDebt(total: 200, people: 1, tipRate: 0, iPaid: true, note: "", now: now) == nil, "AA single person no debt")
let aaDebt = AACalculator.makeDebt(total: 200, people: 4, tipRate: 0.1, iPaid: true, note: "火锅", now: now)
check(aaDebt?.amount == 165 && aaDebt?.direction == .lend, "AA debt")

// 4) 分期与订阅
var plan = InstallmentPlan(id: "i1", name: "手机分期", total: 3000, months: 12, paidMonths: 0, startYM: "2026-12", accountId: "credit", categoryId: "shopping", icon: "📱", createdAt: now)
check(plan.monthly == 250 && plan.remainingAmount == 3000 && plan.remainingMonths == 12 && plan.endYM == "2027-11", "installment math")
plan.paidMonths = 12
check(plan.isFinished && plan.remainingAmount == 0, "installment finished")
let subs = SubscriptionEngine.subscriptions(from: data.recurring, categories: data.categories, accounts: data.accounts)
check(!subs.isEmpty && subs.allSatisfy { $0.amount > 0 }, "subscriptions from recurring")
let fixed = SubscriptionEngine.fixedMonthlyTotal(subscriptions: subs, plans: [plan])
check(fixed == SubscriptionEngine.subscriptionMonthlyTotal(subs), "fixed total")
let days = SubscriptionEngine.daysUntilCharge(day: 1, now: now)
check(days >= 1 && days <= 31, "days until charge")

// 5) 标签与搜索
check(TagEngine.tags(in: "和同学 #聚餐 #AA 火锅#夜宵，开心") == ["聚餐", "AA", "夜宵"], "tag extract")
check(TagEngine.tags(in: "话题#重复#重复") == ["重复"], "tag dedupe")
check(TagEngine.strippingTags("和同学 #聚餐 火锅") == "和同学  火锅", "strip tags")
check(TagEngine.allTags(in: [Tx(id: "t1", type: .expense, amount: 10, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "#聚餐 午饭", goalId: nil, recurringId: nil, createdAt: now), Tx(id: "t2", type: .expense, amount: 20, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "#聚餐 晚饭", goalId: nil, recurringId: nil, createdAt: now)]).first?.count == 2, "all tags count")
let searchData = data
let resTag = LedgerSearch.filter(data.transactions + [Tx(id: "tagged", type: .expense, amount: 88, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-20", note: "生日 #聚会", goalId: nil, recurringId: nil, createdAt: now)], filter: SearchFilter(tag: "聚会"), data: searchData)
check(resTag.count == 1 && resTag[0].id == "tagged", "search by tag")
let resAmt = LedgerSearch.filter(data.transactions, filter: SearchFilter(type: .expense, minAmount: 500), data: data)
check(resAmt.allSatisfy { $0.amount >= 500 && $0.type == .expense }, "search amount+type")
let resQ = LedgerSearch.filter(data.transactions, filter: SearchFilter(query: "面馆", from: "2026-12-01", to: "2026-12-31"), data: data)
check(!resQ.isEmpty && resQ.allSatisfy { $0.note.contains("面馆") && $0.date.hasPrefix("2026-12") }, "search query")

// 6) CSV 导入
let csvText = "日期,类型,分类,账户,金额,备注\n2026-12-01,支出,餐饮,微信钱包,25.00,#午饭 面馆\n2026-12-02,收入,兼职,支付宝,300.00,#家教\n2026-12-03,支出,,支付宝,-18.50,地铁\n2026-12-04,转账,转账,银行卡,100,忽略"
let csvDrafts = try CSVImport.parse(csvText, data: data)
check(csvDrafts.count == 3, "csv count")
check(csvDrafts[0].type == .expense && csvDrafts[0].amount == 25 && csvDrafts[0].categoryId == "food" && csvDrafts[0].accountId == "wx", "csv row1")
check(csvDrafts[1].type == .income && csvDrafts[1].categoryId == "parttime" && csvDrafts[1].accountId == "alipay", "csv row2")
check(csvDrafts[2].amount == 18.5 && csvDrafts[2].type == .expense && csvDrafts[2].categoryId != "", "csv row3 guessing")
check(try CSVImport.parse(BackupCodec.encodeCSV(data), data: data).count == data.transactions.filter { $0.type != .transfer }.count, "csv roundtrip export→import")
do { _ = try CSVImport.parse("not a csv", data: data); check(false, "bad csv should throw") } catch {}

// 7) 周报 / 环比 / 异常 / 预算建议
let wk = DigestEngine.weekStats(now: now, txs: data.transactions)
check(wk.startKey == "2026-12-21" && wk.endKey == "2026-12-27" && wk.dailyExpense.count == 7 && wk.expense > 0, "week stats")
let cmp = DigestEngine.monthCompare(ym: "2026-12", txs: data.transactions)
check(cmp.prevYM == "2026-11" && cmp.expense == LedgerMath.monthStats("2026-12", txs: data.transactions).expense, "month compare")
let sug = DigestEngine.budgetSuggestions(data: data, now: now)
check(!sug.isEmpty && sug.allSatisfy { $0.suggested >= $0.average && $0.suggested.truncatingRemainder(dividingBy: 10) == 0 }, "budget suggestions")
let anoms = DigestEngine.anomalies(ym: "2026-12", data: data, now: now)
check(anoms.count <= 2, "anomalies")
check(DigestEngine.weekInsight(now: now, txs: data.transactions).text.contains("本周"), "week insight")

// 8) 自动备份滚动清理
let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-smoke-" + UUID().uuidString)
for i in 0..<10 {
    let day = DateKey.addDays(-i, to: now)
    check(AutoBackup.write(data, to: tmpDir, now: day) != nil, "auto backup write")
}
let backups = AutoBackup.list(in: tmpDir)
check(backups.count == 7 && backups.first?.lastPathComponent.hasSuffix("2026-12-27.json") == true, "auto backup keep 7")
if let raw = try? Data(contentsOf: backups[0]) { check(try BackupCodec.decodeJSON(raw).transactions.count == data.transactions.count, "auto backup decode") }
try? FileManager.default.removeItem(at: tmpDir)

// 9) 双语表
check(L10n.t("首页", "en") == "Home" && L10n.t("首页", "zh") == "首页" && L10n.t("不存在的文案", "en") == "不存在的文案", "l10n")

// ===== v3.2 新能力：主题 / 小鲸鱼养成 / 成就 / 彩蛋 / 人格 / 贴纸 =====
var mState = MascotState()
check(MascotEngine.level(forTotalFish: 0) == 1 && MascotEngine.level(forTotalFish: 12) == 2 && MascotEngine.level(forTotalFish: 252) == 7 && MascotEngine.level(forTotalFish: 36) == 3, "mascot levels")
check(MascotEngine.title(forLevel: 3).title == "预算守护员", "mascot title")
var fed = MascotEngine.feed(mState, today: "2026-12-27")
check(fed.ok && fed.state.fedCount == 1 && fed.state.fish == 9 && fed.state.totalFish == 14, "mascot feed")
check(!MascotEngine.feed(fed.state, today: "2026-12-27").ok, "once per day")
check(MascotEngine.unlockedAccessories(level: 2).count == 1 && MascotEngine.unlockedAccessories(level: 7).count == 6, "accessories")
mState = MascotEngine.checkIn(mState, today: "2026-12-26", yesterday: "2026-12-25")
check(mState.streakDays == 1 && mState.lastActiveDay == "2026-12-26", "checkin start")
mState = MascotEngine.checkIn(mState, today: "2026-12-27", yesterday: "2026-12-26")
check(mState.streakDays == 2 && mState.bestStreak == 2, "checkin continue")
check(MascotEngine.checkIn(mState, today: "2026-12-27", yesterday: "2026-12-26").streakDays == 2, "checkin idempotent")
let award = MascotEngine.awardForRecords(mState, previousCount: 10, currentCount: 13, seeded: true)
check(award.earned == 3 && award.state.fish == MascotEngine.awardForRecords(mState, previousCount: 10, currentCount: 13, seeded: true).state.fish, "record fish")
let notAward = MascotEngine.awardForRecords(mState, previousCount: 0, currentCount: 606, seeded: false)
check(notAward.earned == 0, "seed no award")
check(!MascotEngine.pokeLine(mState).isEmpty && MascotEngine.pokeLines.count == 10, "poke lines")

var ai = AchievementInput()
check(AchievementEngine.unlockedIDs(input: ai).isEmpty, "empty achievements")
ai.totalCount = 120; ai.streakDays = 7; ai.budgetKept = true; ai.booksCount = 2; ai.tagsCount = 5; ai.hasTinyAmount = true; ai.hasFortuneNote = true; ai.fedCount = 5; ai.monthIncome = 2000; ai.monthExpense = 800
let unlocked = AchievementEngine.unlockedIDs(input: ai)
check(unlocked.contains("first_tx") && unlocked.contains("tx_100") && unlocked.contains("streak_7") && unlocked.contains("budget_guard") && unlocked.contains("books_2") && unlocked.contains("tag_5") && unlocked.contains("tiny") && unlocked.contains("fortune") && unlocked.contains("fed_5") && unlocked.contains("saver"), "achievement unlock set")
check(!unlocked.contains("tx_500") && !unlocked.contains("streak_30") && !unlocked.contains("books_5"), "achievement locked set")
check(AchievementEngine.catalog.count == 22 && AchievementEngine.catalog.filter { $0.hidden }.count == 3, "badge catalog")
check(AchievementEngine.progress(id: "tx_100", input: ai) == (100, 100) && AchievementEngine.progress(id: "tx_500", input: ai) == (120, 500), "badge progress")
let todayTx = [Tx(id: "today1", type: .expense, amount: 12, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "奶茶 #快乐水", goalId: nil, recurringId: nil, createdAt: now)]
let txsToday = todayTx
check(DailyQuestEngine.progress(questId: "record", todayTxs: txsToday, decoratedToday: 0, viewedStatsToday: false) == 1, "quest record")
check(DailyQuestEngine.progress(questId: "tag", todayTxs: [Tx(id: "plain", type: .expense, amount: 5, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "午饭", goalId: nil, recurringId: nil, createdAt: now)], decoratedToday: 1, viewedStatsToday: false) == 1, "quest tag via deco")
check(DailyQuestEngine.progress(questId: "stats", todayTxs: [], decoratedToday: 0, viewedStatsToday: true) == 1 && DailyQuestEngine.daily.count == 3, "quest stats")

check(FunContent.dailyFact(dayKey: "2026-12-27") == FunContent.dailyFact(dayKey: "2026-12-27"), "daily fact stable")
check(FunContent.seasonalEvent(now: DateKey.date(from: "2026-12-25"))?.id == "christmas", "christmas event")
check(FunContent.seasonalEvent(now: DateKey.date(from: "2026-12-25"))?.name == "圣诞节" && FunContent.seasonalEvent(now: DateKey.date(from: "2026-12-27")) == nil, "season empty day")

let emptyPersona = PersonalityEngine.analyze(txs: [], categories: data.categories, now: now)
check(emptyPersona.code == "mystery" && emptyPersona.sampleCount == 0, "empty persona")
let persona = PersonalityEngine.analyze(txs: data.transactions, categories: data.categories, now: now)
check(!persona.title.isEmpty && !persona.emoji.isEmpty && persona.traits.count == 3 && persona.sampleCount > 0 && persona.topCategoryPercent >= 0, "persona analyze")
let teaTx = [Tx(id: "tea", type: .expense, amount: 18, categoryId: "drink", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "奶茶", goalId: nil, recurringId: nil, createdAt: now)]
let teaCat = [LedgerCategory(id: "drink", name: "饮品", icon: "🧋", colorHex: "#FF8FBF", type: .expense, budget: 0)]
check(PersonalityEngine.analyze(txs: teaTx, categories: teaCat, now: now).code == "milktea", "persona milktea")

let deco = TxDecoration(sticker: "🍜", mood: "😋", updatedAt: now)
check(deco.display == "🍜 😋" && !deco.isEmpty && DecorationCatalog.moodName("😋") == "满足" && DecorationCatalog.stickers.count == 12 && DecorationCatalog.moods.count == 8, "decoration catalog")
check(DecorationFile.decode(DecorationFile.encode(["t1": deco]))["t1"] == deco, "decoration codec")
check(DecorationCatalog.stickers.contains("🐳") && DecorationCatalog.stickers.contains("✨"), "decoration stickers")

// MARK: - v3.3 新增：存钱挑战 / 真实利率 IRR / 汇率目标 / 隐私脱敏 / 报销状态

var chState = SavingsChallengeState()
check(SavingsChallengeEngine.dayOfYear(for: "2026-01-01") == 1 && SavingsChallengeEngine.weekNumber(for: "2026-01-01") >= 1, "challenge day/week")
check((1...365).contains(Int(SavingsChallengeEngine.suggestedAmount(kind: .daily365, dayKey: "2026-03-08"))), "365 suggested range")
check(SavingsChallengeEngine.suggestedAmount(kind: .weekly52, dayKey: "2026-03-08") == Double(SavingsChallengeEngine.weekNumber(for: "2026-03-08")) * 10, "52-week suggested")
let blindA = SavingsChallengeEngine.blindBoxAmount(seed: "2026-12-27")
check(blindA >= 5 && blindA <= 88 && blindA == SavingsChallengeEngine.blindBoxAmount(seed: "2026-12-27"), "blind box deterministic")
check(SavingsChallengeEngine.addStamp(&chState, kind: .daily365, dayKey: "2026-12-27", amount: 66, note: "奶茶钱"), "stamp add")
check(!SavingsChallengeEngine.addStamp(&chState, kind: .daily365, dayKey: "2026-12-27", amount: 66), "stamp duplicate blocked")
check(SavingsChallengeEngine.stamps(chState, kind: .daily365).count == 1 && SavingsChallengeEngine.totalSaved(chState) == 66, "stamp totals")
check(SavingsChallengeEngine.currentStreak(chState, today: "2026-12-27") == 1, "stamp streak")
let wish = SavingsChallengeEngine.addWish(&chState, name: "AirPods", emoji: "🎧", target: 1000)
check(wish != nil && SavingsChallengeEngine.saveToWish(&chState, id: wish!.id, amount: 300), "wish save")
check(chState.wishes.first?.saved == 300 && abs((chState.wishes.first?.progress ?? 0) - 0.3) < 0.0001 && SavingsChallengeEngine.totalSaved(chState) == 66, "wish progress + stamp total separate")
let chRound = SavingsChallengeEngine.decode(SavingsChallengeEngine.encode(chState))
check(chRound.stamps.count == chState.stamps.count && chRound.stamps.first?.amount == 66 && chRound.wishes.first?.name == "AirPods" && chRound.wishes.first?.saved == 300, "challenge codec roundtrip")

let irr = FinanceTools.irr(cashflows: [-1000, 500, 500, 500])
check(irr != nil && abs(irr! - 0.2337) < 0.002, "irr basic ~23.37%")
let cost = FinanceTools.installmentCost(principal: 5000, monthlyPayment: 450, months: 12)
check(cost != nil && cost!.totalRepay == 5400 && cost!.totalFee == 400, "installment cost totals")
check(cost != nil && cost!.monthlyIRR > 0 && cost!.effectiveAPR > cost!.nominalAPR && cost!.effectiveAPR > 10.0, "installment APR exceeds nominal")
check(cost!.isHighCost == false && FinanceTools.installmentCost(principal: 0, monthlyPayment: 10, months: 3) == nil, "installment guards")
let feePlan = FinanceTools.installmentCostFromFee(principal: 6000, totalFee: 360, months: 12)
check(feePlan != nil && abs(feePlan!.monthlyPayment - 530) < 0.01, "fee-based monthly payment")
check(FinanceTools.planFromMonthlyRate(principal: 5000, monthlyRatePercent: 0.5, months: 12) != nil, "plan from monthly rate")
check(FinanceTools.installmentCostFromFee(principal: 1000, totalFee: 300, months: 12)!.isHighCost, "high cost flag")
check(FinanceTools.formatPercent(12.344).contains("12.34%"), "percent format")

let hitFx = FxTargetEngine.status(code: "USD", target: 7.30, overrides: ["USD": 7.10])
check(hitFx != nil && hitFx!.hit && hitFx!.gapPercent < 0, "fx target hit")
let missFx = FxTargetEngine.status(code: "USD", target: 6.90, overrides: ["USD": 7.10])
check(missFx != nil && !missFx!.hit && missFx!.gapPercent > 0, "fx target miss")
check(FxTargetEngine.status(code: "CNY", target: 1, overrides: [:]) == nil && FxTargetEngine.allStatuses(targets: ["USD": 7.3, "JPY": 0.05], overrides: ["USD": 7.1, "JPY": 0.048]).count == 2, "fx target all statuses")

check(PrivacyTools.maskedSymbol(123.45) == "¥••••" && PrivacyTools.maskedSymbol(-12) == "−¥••••", "masked symbol")
let redacted = PrivacyTools.redactedSummary(data: data, now: now)
check(redacted.contains("脱敏月报") && redacted.contains("••••") && !redacted.contains("¥606") && !redacted.contains("¥123.45"), "redacted summary hides amounts")

var rMap: [String: String] = ["t1": ReimburseStatus.pending.rawValue, "t2": ReimburseStatus.refunding.rawValue]
let rDecoded = ReimburseFile.decode(ReimburseFile.encode(rMap))
check(rDecoded["t1"] == "pending" && ReimburseEngine.parse("refunding") == .refunding && ReimburseEngine.parse("bogus") == nil, "reimburse file codec")
check(ReimburseEngine.count(["t1": .pending, "t2": .refunding], status: .pending) == 1 && ReimburseStatus.allCases.count == 4 && ReimburseStatus.pending.isSettled == false && ReimburseStatus.refunded.isSettled == true, "reimburse engine")

// MARK: - v3.4 新增：现金流 / 订阅体检 / 信封预算 / 账本合并 / 商户规则 / 小票与银行账单

let cfNow = DateKey.date(from: "2026-12-01")
let recRule = RecurringRule(id: "rent", type: .expense, amount: 800, categoryId: "home", accountId: "bank", day: 5, note: "房租", enabled: true, sinceYM: "2026-12", createdAt: cfNow)
let instPlan = InstallmentPlan(id: "ip1", name: "平板分期", total: 1200, months: 12, paidMonths: 0, startYM: "2026-12", accountId: "card", categoryId: "digital", icon: "💳", createdAt: cfNow)
let cfEvents = CashflowEngine.events(recurring: [recRule], installments: [instPlan], now: cfNow, days: 30)
check(cfEvents.count == 2 && cfEvents.first?.date == "2026-12-05" && cfEvents.last?.date == "2026-12-10", "cashflow events dates")
check(CashflowEngine.upcomingTotal(cfEvents, ym: "2026-12") == 900 && CashflowEngine.groupedByDate(cfEvents).count == 2, "cashflow totals")
check(CashflowEngine.occurrences(day: 31, from: DateKey.date(from: "2026-01-15"), days: 46).contains("2026-01-31") && CashflowEngine.occurrences(day: 31, from: DateKey.date(from: "2026-01-15"), days: 46).contains("2026-02-28"), "cashflow month-end clamp")
let safe = CashflowEngine.safeToSpend(budget: 2000, spent: 500, upcoming: 350, now: cfNow)
check(safe.available == 1150 && safe.daysLeft == 31 && safe.perDay == 37.1 && !safe.isOver, "safe to spend")
let safeOver = CashflowEngine.safeToSpend(budget: 500, spent: 600, upcoming: 0, now: cfNow)
check(safeOver.isOver && safeOver.perDay == 0 && safeOver.available == -100, "safe to spend over")

let subTxs = ["2026-10-15", "2026-11-15", "2026-12-15"].map { d in
    Tx(id: "sub-\(d)", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: d, note: "爱奇艺会员", goalId: nil, recurringId: nil, createdAt: DateKey.date(from: d))
}
let subCats = [LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#FF7EB6", type: .expense, budget: 200)]
let detected = SubscriptionDetector.detect(txs: subTxs, categories: subCats, existing: [], now: DateKey.date(from: "2026-12-27"))
check(detected.count == 1 && detected.first?.occurrences == 3 && detected.first?.day == 15 && detected.first?.amount == 25 && detected.first?.alreadyTracked == false, "subscription detect")
let existingRule = RecurringRule(id: "r1", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", day: 15, note: "爱奇艺会员", enabled: true, sinceYM: "2026-10", createdAt: cfNow)
check(SubscriptionDetector.detect(txs: subTxs, categories: subCats, existing: [existingRule], now: cfNow).first?.alreadyTracked == true, "subscription tracked")
check(SubscriptionDetector.normalize("爱奇艺 会员！VIP-25") == "爱奇艺会员vip" && SubscriptionDetector.healthScore(items: [], monthlyIncome: 3000) == 96, "subscription normalize/score")

let alloc = EnvelopeBudgetEngine.allocate(income: 5000)
check(alloc.needs == 2500 && alloc.wants == 1500 && alloc.savings == 1000 && EnvelopeBudgetEngine.allocate(income: 0).savings == 0, "budget 50-30-20")
let envCats = [LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 1000),
               LedgerCategory(id: "play", name: "娱乐", icon: "🎮", colorHex: "#FF7EB6", type: .expense, budget: 300),
               LedgerCategory(id: "big", name: "大额", icon: "💎", colorHex: "#B69CFF", type: .expense, budget: 500)]
let envTxs = [Tx(id: "e1", type: .expense, amount: 300, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-10", note: "饭", goalId: nil, recurringId: nil, createdAt: cfNow),
              Tx(id: "e2", type: .expense, amount: 500, categoryId: "play", accountId: "wx", toAccountId: nil, date: "2026-12-11", note: "游戏", goalId: nil, recurringId: nil, createdAt: cfNow),
              Tx(id: "e3", type: .expense, amount: 600, categoryId: "big", accountId: "wx", toAccountId: nil, date: "2026-12-12", note: "大件", goalId: nil, recurringId: nil, createdAt: cfNow)]
let envs = EnvelopeBudgetEngine.envelopes(categories: envCats, carry: ["food": 100], txs: envTxs, ym: "2026-12")
check(envs.count == 3 && envs[0].available == 800 && envs[1].isOver && envs[1].overspend == 200, "envelopes available/over")
check(EnvelopeBudgetEngine.totalBudget(envelopes: envs) == 1800 && EnvelopeBudgetEngine.totalAvailable(envelopes: envs) == 500, "envelopes totals")
let hints = EnvelopeBudgetEngine.rebalanceHints(envelopes: envs)
check(!hints.isEmpty && hints[0].contains("娱乐") && hints[0].contains("餐饮"), "rebalance hints")
check(EnvelopeBudgetEngine.rolloverCarry(categories: envCats, previousCarry: [:], txs: envTxs, prevYM: "2026-12")["food"] == 700, "rollover carry")
check(EnvelopeBudgetEngine.bucket(for: "房租") == "need" && EnvelopeBudgetEngine.bucket(for: "奶茶") == "want", "budget bucket")

let localData = LedgerData(transactions: [Tx(id: "a", type: .expense, amount: 10, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "local", goalId: nil, recurringId: nil, createdAt: cfNow)],
                           accounts: data.accounts, categories: data.categories)
let incomingData = LedgerData(transactions: [
    Tx(id: "a", type: .expense, amount: 10, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "local", goalId: nil, recurringId: nil, createdAt: cfNow),
    Tx(id: "b", type: .expense, amount: 20, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-02", note: "remote", goalId: nil, recurringId: nil, createdAt: cfNow)
], accounts: [], categories: [])
let merged = LedgerMergeEngine.merge(local: localData, incoming: incomingData)
check(merged.report.added == 1 && merged.report.unchanged == 1 && merged.data.transactions.count == 2, "merge add/unchanged")
let newer = Tx(id: "a", type: .expense, amount: 12, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "updated", goalId: nil, recurringId: nil, createdAt: DateKey.addDays(1, to: cfNow))
let conflict = LedgerMergeEngine.merge(local: localData, incoming: LedgerData(transactions: [newer], accounts: [], categories: []))
check(conflict.report.updated == 1 && conflict.report.conflicts == 1 && conflict.data.transactions.first?.amount == 12, "merge conflict newer wins")

let learned = MerchantRuleBook.learn([], note: "瑞幸咖啡 2026-12-27", categoryId: "drink")
check(learned.first?.keyword == "瑞幸咖啡" && MerchantRuleBook.match(learned, note: "瑞幸咖啡 订单") == "drink" && MerchantRuleBook.match(learned, note: "星巴克") == nil, "merchant rules learn/match")
let details = ReceiptDetailsParser.parse(lines: ["星巴克咖啡", "2026-12-20 14:32", "美式 28.00", "实付 ¥28.00", "税额 ¥1.60"], fallbackDate: "2026-12-27")
check(details.merchant == "星巴克咖啡" && details.dateKey == "2026-12-20" && details.time == "14:32" && details.tax == 1.6 && details.total == 28, "receipt details")
let bank = BankStatementParser.parse(text: "交易日期 摘要 金额\n2026-12-05 超市消费 -123.45\n2026-12-08 工资收入 +3,000.00\n合计 2876.55")
check(bank.count == 2 && bank[0].amount == 123.45 && bank[0].type == .expense && bank[1].amount == 3000 && bank[1].type == .income, "bank statement parse")

// MARK: - v3.5 新增：投资资产 / 同步信封 / 家庭共享码 / 家庭加密

check(DateKey.isValidKey("2026-02-28") && !DateKey.isValidKey("2026-02-30") && !DateKey.isValidKey("2026-13-01") && !DateKey.isValidKey("2026-1-1"), "date key validation")

let invNow = DateKey.date(from: "2026-12-27")
let fund = InvestmentHolding(id: "inv-fund", name: "沪深300指数基金", code: "510300", kind: .fund, shares: 1000, costPrice: 1.0, currentPrice: 1.25, updatedAt: invNow)
let stock = InvestmentHolding(id: "inv-stock", name: "某股票", code: "aapl", kind: .stock, shares: 20, costPrice: 50, currentPrice: 45, updatedAt: invNow)
let deposit = InvestmentHolding(id: "inv-dep", name: "一年定期", kind: .deposit, shares: 10000, costPrice: 1, currentPrice: 1, annualRate: 3.65, startDate: "2026-01-01", termMonths: 12, updatedAt: invNow)
check(InvestmentEngine.cost(fund) == 1000 && InvestmentEngine.marketValue(fund, now: invNow) == 1250 && InvestmentEngine.profit(fund, now: invNow) == 250, "fund valuation")
check(InvestmentEngine.cost(stock) == 1000 && InvestmentEngine.marketValue(stock, now: invNow) == 900 && InvestmentEngine.profit(stock, now: invNow) == -100 && abs(InvestmentEngine.profitRate(stock, now: invNow) + 0.1) < 0.0001, "stock valuation")
check(InvestmentEngine.cost(deposit) == 10000 && abs(InvestmentEngine.marketValue(deposit, now: invNow) - 10360) < 0.02, "deposit simple interest 360 days")
check(InvestmentEngine.isMatured(deposit, now: invNow) == false && InvestmentEngine.isMatured(deposit, now: DateKey.date(from: "2027-01-02")) == true, "deposit maturity")
let depProg = InvestmentEngine.depositProgress(deposit, now: invNow)
check(depProg.elapsed == 360 && depProg.total == 365 && depProg.ratio > 0.98, "deposit progress")
let invSummary = InvestmentEngine.summary([fund, stock, deposit], now: invNow)
check(invSummary.count == 3 && invSummary.cost == 12000 && invSummary.marketValue == 12510 && invSummary.profit == 510 && abs(invSummary.profitRate - 0.0425) < 0.0001, "investment summary")
let invAlloc = InvestmentEngine.allocation([fund, stock, deposit], now: invNow)
check(invAlloc.count == 3 && invAlloc[0].kind == .deposit && abs(invAlloc[0].ratio - 10360.0 / 12510.0) < 0.001, "investment allocation")
check(InvestmentEngine.validate(InvestmentHolding(name: "", kind: .fund, shares: 1, costPrice: 1)) != nil, "validate name")
check(InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .fund, shares: 0, costPrice: 1)) != nil && InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .deposit, shares: 100, annualRate: 2, startDate: "2026-01-01", termMonths: 0)) != nil, "validate numbers")
check(InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .fund, shares: 10, costPrice: 0, currentPrice: 0)) != nil && InvestmentEngine.validate(deposit) == nil, "validate price/deposit")
let invNorm = InvestmentEngine.normalized(InvestmentHolding(id: "x", name: "  基金  ", code: " abc ", kind: .fund, shares: 1, costPrice: 2, currentPrice: 3))
check(invNorm.name == "基金" && invNorm.code == "ABC", "investment normalized")
let invRound = InvestmentFileCodec.decode(InvestmentFileCodec.encode([fund, stock, deposit]))
check(invRound.count == 3 && invRound[0].name == "沪深300指数基金" && invRound[2].termMonths == 12, "investment file codec")
let newerFund = InvestmentHolding(id: "inv-fund", name: "沪深300ETF", code: "510300", kind: .fund, shares: 1000, costPrice: 1.0, currentPrice: 1.30, updatedAt: DateKey.addDays(1, to: invNow))
let invMerged = InvestmentEngine.merge(local: [fund], incoming: [newerFund, stock])
check(invMerged.count == 2 && invMerged[0].name == "沪深300ETF" && invMerged[1].id == "inv-stock", "investment merge newer wins")

let invBundle = SyncBundle(exportedAt: invNow, deviceName: "iPhone-A", ledger: localData, investments: [fund])
let invBundleRound = try SyncBundleCodec.decode(try SyncBundleCodec.encode(invBundle))
check(invBundleRound.deviceName == "iPhone-A" && invBundleRound.ledger.transactions.count == 1 && invBundleRound.investments.count == 1, "sync bundle roundtrip")
let legacyBundle = try SyncBundleCodec.decode(try BackupCodec.encodeJSON(localData))
check(legacyBundle.ledger.transactions.count == 1 && legacyBundle.investments.isEmpty && legacyBundle.deviceName == "旧版备份", "sync bundle legacy fallback")
let remoteBundle = SyncBundle(exportedAt: DateKey.addDays(1, to: invNow), deviceName: "iPhone-B", ledger: incomingData, investments: [newerFund, stock])
let syncMerged = SyncEngine.merge(localLedger: localData, localInvestments: [fund], remote: remoteBundle)
check(syncMerged.ledger.transactions.count == 2 && syncMerged.investments.count == 2 && syncMerged.report.added == 1 && syncMerged.report.investmentAdded == 1 && syncMerged.report.investmentUpdated == 1, "sync engine merge ledger+investments")
check(syncMerged.report.summary.contains("投资 新增 1 / 更新 1"), "merge report investment suffix")

let famA = FamilyLedgerCode.generate()
let famB = FamilyLedgerCode.generate()
check(famA.count == 6 && famB.count == 6 && famA.allSatisfy { FamilyLedgerCode.alphabet.contains($0) }, "family code format")
check(FamilyLedgerCode.normalize("ab-cd ef") == "ABCDEF" && FamilyLedgerCode.normalize("abcdef") == "ABCDEF", "family code normalize")
check(FamilyLedgerCode.normalize("ABCDE0") == nil && FamilyLedgerCode.normalize("ABCDE") == nil && FamilyLedgerCode.normalize("abcd!@#") == nil, "family code invalid")
let famRec = FamilyLedgerCode.recordName(for: "ab-cd ef")
check(famRec == FamilyLedgerCode.recordName(for: "ABCDEF") && famRec.hasPrefix("family-") && famRec.count == 23 && !famRec.contains("ABCDEF") && FamilyLedgerCode.password(for: "abcdef").hasPrefix("ledger-family-v1-"), "family code record hash/password")

#if canImport(CryptoKit)
let familySealed = try FamilyLedgerCodec.encrypt(remoteBundle, code: "abcdef")
check(BackupCrypto.isEncrypted(familySealed), "family payload encrypted")
let familyBack = try FamilyLedgerCodec.decrypt(familySealed, code: "ABCDEF")
check(familyBack.ledger.transactions.count == 2 && familyBack.investments.count == 2, "family codec roundtrip")
do { _ = try FamilyLedgerCodec.decrypt(familySealed, code: "GHJKLM"); check(false, "family wrong code should fail") } catch {}
do { _ = try FamilyLedgerCodec.encrypt(remoteBundle, code: "BAD"); check(false, "family invalid code should fail") } catch {}
#endif

let depositAtMaturity = InvestmentEngine.marketValue(deposit, now: DateKey.date(from: "2027-06-01"))
check(depositAtMaturity == 10365, "deposit stops accruing after maturity")


// MARK: - v3.6 新增：投资交易 / 信用卡 / 净资产 / 自动规则 / 退款 / 涨价 / 家庭 2.0 / CSV 搬家 / 预算 3.0 / 鱼干商店

let tradeBuy = InvestmentTrade(id: "trd-1", holdingId: "inv-fund", kind: .buy, shares: 1000, price: 1.0, fee: 1, date: "2026-11-01", createdAt: invNow)
let tradeSell = InvestmentTrade(id: "trd-2", holdingId: "inv-fund", kind: .sell, shares: 500, price: 1.3, fee: 2, date: "2026-12-01", createdAt: invNow)
let tradeDiv = InvestmentTrade(id: "trd-3", holdingId: "inv-fund", kind: .dividend, amount: 20, date: "2026-12-10", createdAt: invNow)
check(PortfolioEngine.validate(tradeBuy) == nil && PortfolioEngine.validate(InvestmentTrade(holdingId: "x", kind: .sell, shares: 0, price: 1, date: "2026-12-01")) != nil, "trade validate")
check(tradeSell.grossAmount == 650 && PortfolioEngine.validate(InvestmentTrade(holdingId: "x", kind: .fee, amount: 3, date: "2026-12-01")) == nil, "trade gross/validate fee")
let port = PortfolioEngine.summary(trades: [tradeBuy, tradeSell, tradeDiv], holdings: [fund], now: invNow)
check(port.tradeCount == 3 && port.realizedGross == 150 && port.dividends == 20 && port.fees == 3 && port.realizedNet == 167, "portfolio realized")
check(port.unrealized == 250 && port.totalProfit == 417 && abs(port.totalReturnRate - 0.417) < 0.0001, "portfolio total return")
let portMerged = PortfolioEngine.merge(local: [tradeBuy, tradeSell], incoming: [tradeSell, tradeDiv])
check(portMerged.count == 3, "portfolio merge dedupe")
let tradeRound = PortfolioFileCodec.decode(PortfolioFileCodec.encode([tradeBuy, tradeSell, tradeDiv]))
check(tradeRound.count == 3 && tradeRound.first(where: { $0.id == "trd-3" })?.amount == 20, "portfolio codec")

let creditAcc = LedgerAccount(id: "cc-1", name: "测试信用卡", type: .credit, icon: "💳", colorHex: "#5AB8FF", initial: 0, creditLimit: 10000)
let creditTx = Tx(id: "cc-tx", type: .expense, amount: 800, categoryId: "food", accountId: "cc-1", toAccountId: nil, date: "2026-12-20", note: "刷卡", goalId: nil, recurringId: nil, createdAt: invNow)
let ccStatus = CreditCardEngine.status(account: creditAcc, txs: [creditTx], now: invNow)
check(ccStatus.balance == 800 && ccStatus.utilization == 0.08 && ccStatus.minimumPayment == 80 && ccStatus.dueDateKey == "2027-01-10" && ccStatus.healthIndex == 0, "credit card status")
check(CreditCardEngine.minimumPayment(balance: 50) == 10 && CreditCardEngine.minimumPayment(balance: 5) == 5 && CreditCardEngine.minimumPayment(balance: 0) == 0, "credit min payment floor")
check(CreditCardEngine.payoffPlan(balance: 1000, aprPercent: 0, monthlyPayment: 100)?.months == 10, "payoff zero apr")
let payoff = CreditCardEngine.payoffPlan(balance: 1000, aprPercent: 18, monthlyPayment: 100)
check(payoff != nil && (payoff?.months ?? 0) > 10 && (payoff?.totalInterest ?? 0) > 0 && CreditCardEngine.payoffPlan(balance: 1000, aprPercent: 18, monthlyPayment: 10) == nil, "payoff with interest/min payment")

let nwData = LedgerData(transactions: data.transactions, accounts: data.accounts + [creditAcc], categories: data.categories)
let nwBreak = NetWorthEngine.breakdown(data: nwData, investments: [fund, stock, deposit], debts: [], now: invNow)
check(nwBreak.investments == 12510 && nwBreak.net == Money.round2(nwBreak.assets - nwBreak.liabilities), "net worth breakdown")
let nwTrend = NetWorthEngine.trend(data: nwData, investments: [fund], debts: [], months: 6, now: invNow)
check(nwTrend.count == 6 && nwTrend.last?.ym == "2026-12" && nwTrend.last?.investmentValue == 1250, "net worth trend")

let autoRule = AutomationRule(id: "rule-1", name: "瑞幸自动归类", field: .merchant, keyword: "瑞幸", maxAmount: 50, actionCategoryId: "drink", actionTag: "咖啡")
check(AutomationRuleEngine.validate(autoRule) == nil && AutomationRuleEngine.validate(AutomationRule(name: "", keyword: "x", actionTag: "a")) != nil, "automation rule validate")
let ruleApplied = AutomationRuleEngine.apply(rules: [autoRule], type: .expense, amount: 9.9, note: "瑞幸咖啡 生椰拿铁", categoryId: "food", accountId: "wx")
check(ruleApplied.applied && ruleApplied.categoryId == "drink" && ruleApplied.note.contains("#咖啡") && ruleApplied.ruleIDs == ["rule-1"], "automation rule apply")
check(!AutomationRuleEngine.apply(rules: [autoRule], type: .expense, amount: 99, note: "瑞幸咖啡", categoryId: "food", accountId: "wx").applied, "automation rule amount guard")
check(!AutomationRuleEngine.apply(rules: [autoRule], type: .income, amount: 9.9, note: "瑞幸咖啡", categoryId: "food", accountId: "wx").applied, "automation rule expense only")
let ruleRound = AutomationRuleFileCodec.decode(AutomationRuleFileCodec.encode([autoRule]))
check(ruleRound.count == 1 && ruleRound[0].actionTag == "咖啡", "automation rule codec")

let refundExp = Tx(id: "rf-e", type: .expense, amount: 25, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-10", note: "美团外卖 午饭", goalId: nil, recurringId: nil, createdAt: invNow)
let refundInc = Tx(id: "rf-i", type: .income, amount: 25, categoryId: "refund", accountId: "wx", toAccountId: nil, date: "2026-12-12", note: "美团外卖 退款", goalId: nil, recurringId: nil, createdAt: invNow)
let refundOther = Tx(id: "rf-x", type: .income, amount: 30, categoryId: "refund", accountId: "wx", toAccountId: nil, date: "2026-12-12", note: "别的退款", goalId: nil, recurringId: nil, createdAt: invNow)
let refundMatches = RefundMatcher.find(txs: [refundExp, refundInc, refundOther])
check(refundMatches.count == 1 && refundMatches[0].expense.id == "rf-e" && refundMatches[0].daysApart == 2 && refundMatches[0].confidence > 0.9, "refund matcher")
check(RefundMatcher.find(txs: [refundExp, Tx(id: "rf-late", type: .income, amount: 25, categoryId: "refund", accountId: "wx", toAccountId: nil, date: "2027-02-10", note: "美团退款", goalId: nil, recurringId: nil, createdAt: invNow)]).isEmpty, "refund window")

let sub1 = Tx(id: "sub-1", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-11-01", note: "视频会员", goalId: nil, recurringId: nil, createdAt: invNow)
let sub2 = Tx(id: "sub-2", type: .expense, amount: 28, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "视频会员", goalId: nil, recurringId: nil, createdAt: invNow)
let priceAlerts = SubscriptionPriceWatch.alerts(txs: [sub1, sub2])
check(priceAlerts.count == 1 && priceAlerts[0].previous == 25 && priceAlerts[0].latest == 28 && priceAlerts[0].deltaPercent > 11.9, "price watch alert")
check(SubscriptionPriceWatch.alerts(txs: [sub1, Tx(id: "sub-3", type: .expense, amount: 25.5, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "视频会员", goalId: nil, recurringId: nil, createdAt: invNow)]).isEmpty, "price watch threshold")

var famState = FamilyLedgerState()
let addMom = FamilyEngine.addMember(famState, name: "妈妈", role: .adult, emoji: "👩", colorHex: "#FFB27D", now: invNow)
famState = addMom.state
check(famState.members.count == 2 && addMom.member?.name == "妈妈" && FamilyEngine.addMember(famState, name: "妈妈", now: invNow).error != nil, "family add member")
check(FamilyEngine.addMember(famState, name: "第二管理员", role: .owner, now: invNow).error != nil, "family one owner")
let famOwner = famState.members.first(where: { $0.role == .owner })!
let famMom = addMom.member!
let sRes = FamilyEngine.addSettlement(famState, from: famOwner.id, to: famMom.id, amount: 120, note: "火锅", dateKey: "2026-12-27", now: invNow)
famState = sRes.state
check(sRes.error == nil && famState.settlements.count == 1 && FamilyEngine.addSettlement(famState, from: famOwner.id, to: famOwner.id, amount: 10, dateKey: "2026-12-27").error != nil, "family settlement validate")
let famBal = FamilyEngine.balances(famState)
check(famBal.first(where: { $0.memberId == famOwner.id })?.balance == -120 && famBal.first(where: { $0.memberId == famMom.id })?.balance == 120, "family balances")
let famSug = FamilyEngine.suggestedTransfers(famState)
check(famSug.count == 1 && famSug[0].fromMemberId == famOwner.id && famSug[0].toMemberId == famMom.id && famSug[0].amount == 120, "family suggested transfer")
let settledState = FamilyEngine.markSettled(famState, settlementId: famState.settlements[0].id, now: invNow)
check(FamilyEngine.balances(settledState).allSatisfy { abs($0.balance) < 0.01 }, "family settle")
check(FamilyEngine.setSharedGoal(famState, name: "全家旅行", target: 10000, now: invNow).sharedGoalTarget == 10000, "family shared goal")
let famMerge = FamilyEngine.merge(local: famState, incoming: settledState)
check(famMerge.settlements.count == 1 && famMerge.settlements[0].settled, "family merge settled wins")
check(FamilyEngine.removeMember(famState, id: famOwner.id).error != nil, "family cannot remove owner")
let famRound = FamilyFileCodec.decode(FamilyFileCodec.encode(famState))
check(famRound.members.count == 2 && famRound.settlements.count == 1, "family codec")

let migCSV = "交易时间,分类,金额,备注,收支,账户\n2026-12-01 12:30,餐饮,25.00,\"午饭,牛肉面\",支出,微信钱包\n2026-12-02 09:00,工资,3000.00,兼职工资,收入,银行卡\nbad,餐饮,10,坏日期,支出,微信钱包"
let migRows = MigrationEngine.parseCSV(migCSV)
check(migRows.count == 4 && migRows[1][3] == "午饭,牛肉面" && migRows[2][0] == "2026-12-02 09:00", "csv parser quoted")
check(MigrationEngine.parseDate("2026/12/1") == "2026-12-01" && MigrationEngine.parseDate("2026年12月1日") == "2026-12-01" && MigrationEngine.parseDate("12/1/2026") == "2026-12-01" && MigrationEngine.parseDate("20261201") == "2026-12-01" && MigrationEngine.parseDate("2026-02-30") == nil, "migration date parser")
check(MigrationEngine.parseAmount("¥1,234.50") == 1234.5 && MigrationEngine.parseAmount("-25.00") == -25 && MigrationEngine.parseAmount("") == nil && MigrationEngine.parseAmount("abc") == nil, "migration amount parser")
let migPreview = MigrationEngine.buildPreview(text: migCSV, source: .qianji, defaultAccountId: "wx", defaultExpenseCategoryId: "food", defaultIncomeCategoryId: "salary", categories: data.categories, accounts: data.accounts, now: invNow)
check(migPreview.totalRows == 3 && migPreview.drafts.count == 2 && migPreview.skippedRows == 1 && migPreview.errors.count == 1, "migration preview")
check(migPreview.drafts[0].amount == 25 && migPreview.drafts[0].type == .expense && migPreview.drafts[0].note == "午饭,牛肉面" && migPreview.drafts[1].type == .income && migPreview.drafts[1].amount == 3000, "migration draft fields")
check(MigrationEngine.filterDuplicates(migPreview.drafts, existing: []).count == 2, "migration dedupe no existing")
let migExisting = migPreview.drafts.map { Tx(id: "m-\(UUID().uuidString.prefix(4))", type: $0.type, amount: $0.amount, categoryId: $0.categoryId, accountId: $0.accountId, toAccountId: nil, date: DateKey.key(from: $0.date), note: $0.note, goalId: nil, recurringId: nil, createdAt: invNow) }
check(MigrationEngine.filterDuplicates(migPreview.drafts, existing: migExisting).isEmpty, "migration dedupe existing")
check(MigrationEngine.detectSource(csv: "钱迹导出") == .qianji && MigrationEngine.detectSource(csv: "date,amount") == .generic, "migration detect source")

let plan36 = BudgetPlan(year: 2026, annualTotal: 24000, quarterly: ["2026-Q4": 6000], categoryAnnual: ["food": 3000], commonMonthly: 1500)
let planYear = BudgetPlanEngine.yearProgress(plan: plan36, data: data, now: now)
let planQuarter = BudgetPlanEngine.quarterProgress(plan: plan36, data: data, now: now)
let planMonth = BudgetPlanEngine.monthProgress(plan: plan36, data: data, now: now)
check(BudgetPlanEngine.quarterKey(ym: "2026-12") == "2026-Q4" && BudgetPlanEngine.quarterMonths("2026-Q4") == ["2026-10", "2026-11", "2026-12"], "budget quarter key")
check(planYear.budget == 24000 && planQuarter.budget == 6000 && planMonth.budget == 1500 && planMonth.title.contains("家庭"), "budget progress budgets")
check(planMonth.spent > 0 && planYear.isOver == (planYear.spent > planYear.budget), "budget progress spent")
check(BudgetPlanEngine.suggestedAnnual(data: data, now: now) > 0, "budget suggested annual")
let planCat = BudgetPlanEngine.categoryProgress(plan: plan36, data: data, now: now)
check(planCat.contains(where: { $0.categoryId == "food" && $0.budget == 3000 }), "budget category progress")
let planRound = BudgetPlanFileCodec.decode(BudgetPlanFileCodec.encode(plan36))
check(planRound?.annualTotal == 24000 && planRound?.quarterly["2026-Q4"] == 6000, "budget codec")

var whaleState = MascotState()
whaleState.fish = 30
whaleState.totalFish = 30
let whaleBuy = WhaleShopEngine.buy(state: whaleState, itemId: "wizard")
check(whaleBuy.ok && whaleBuy.state.fish == 12 && whaleBuy.state.ownedAccessoryIds.contains("wizard") && whaleBuy.state.totalFish == 30, "whale shop buy")
check(!WhaleShopEngine.buy(state: whaleBuy.state, itemId: "wizard").ok && !WhaleShopEngine.buy(state: whaleBuy.state, itemId: "diamond").ok, "whale shop duplicate/insufficient")
check(WhaleShopEngine.allAccessories().count == MascotEngine.accessories.count + 6, "whale shop catalog")

let bundle36 = SyncBundle(exportedAt: invNow, deviceName: "iPhone-36", ledger: localData, investments: [fund], investmentTrades: [tradeBuy, tradeSell, tradeDiv], family: famState)
let bundle36Round = try SyncBundleCodec.decode(try SyncBundleCodec.encode(bundle36))
check(bundle36Round.schemaVersion == SyncBundle.currentSchemaVersion && bundle36Round.investmentTrades.count == 3 && bundle36Round.family.members.count == 2, "sync bundle v3.6 roundtrip")
var raw36 = try JSONSerialization.jsonObject(with: SyncBundleCodec.encode(bundle36)) as! [String: Any]
raw36.removeValue(forKey: "investmentTrades"); raw36.removeValue(forKey: "family")
let raw35Data = try JSONSerialization.data(withJSONObject: raw36)
let legacy35 = try SyncBundleCodec.decode(raw35Data)
check(legacy35.investmentTrades.isEmpty && legacy35.family.members.isEmpty && legacy35.investments.count == 1, "sync bundle v3.5 compat")
let remoteBundle36 = SyncBundle(exportedAt: DateKey.addDays(1, to: invNow), deviceName: "iPhone-B", ledger: localData, investments: [fund],
                                 investmentTrades: [tradeDiv, InvestmentTrade(id: "trd-new", holdingId: "inv-fund", kind: .buy, shares: 100, price: 1.2, date: "2026-12-20", createdAt: DateKey.addDays(1, to: invNow))],
                                 family: settledState)
let sync36 = SyncEngine.merge(localLedger: localData, localInvestments: [fund], localTrades: [tradeBuy, tradeSell, tradeDiv], localFamily: famState, remote: remoteBundle36)
check(sync36.investmentTrades.count == 4 && sync36.family.settlements.first?.settled == true && sync36.report.tradeAdded == 1 && sync36.report.tradeUpdated == 0, "sync engine v3.6 trades/family")
check(sync36.report.summary.contains("交易 新增 1"), "merge report trade suffix")

// MARK: v3.7 Core 断言
let subHist = SubscriptionIntelligence.histories(txs: [sub1, sub2], now: invNow)
check(subHist.count == 1 && subHist[0].latestAmount == 28 && subHist[0].isPriceUp && subHist[0].changeAmount == 3, "subscription history price rise")
let subItem = SubscriptionItem(id: "r-1", name: "视频会员", amount: 28, day: 1, icon: "🎬", categoryName: "娱乐", accountName: "微信钱包")
let subBill = SubscriptionIntelligence.annualBill(year: 2026, subscriptions: [subItem], txs: [sub1, sub2], now: invNow)
let subBillNext = SubscriptionIntelligence.annualBill(year: 2027, subscriptions: [subItem], txs: [sub1, sub2], now: invNow)
check(subBill.paidTotal == 53 && subBill.projectedTotal == 0 && subBillNext.projectedTotal == 12 * 28, "subscription annual bill")
check(SubscriptionIntelligence.nextChargeDate(day: 1, now: invNow) == "2027-01-01" && SubscriptionIntelligence.nextChargeDate(day: 28, now: invNow) == "2026-12-28", "subscription next charge")
check(SubscriptionIntelligence.nextChargeDate(day: 31, now: invNow) == "2026-12-31" && SubscriptionIntelligence.nextChargeDate(day: 31, now: DateKey.addDays(5, to: invNow)) == "2027-01-31", "subscription next charge clamp")
check(SubscriptionIntelligence.split(subItem, people: 3).perPerson == 9.33 && SubscriptionIntelligence.split(subItem, people: 0).perPerson == 28, "subscription split")

let debtsPlan = [
    DebtPlanInput(id: "a", name: "信用卡", balance: 1000, aprPercent: 0, minimumPayment: 100),
    DebtPlanInput(id: "b", name: "朋友", balance: 500, aprPercent: 0, minimumPayment: 50)
]
let snow = DebtPlanner.plan(debts: debtsPlan, monthlyBudget: 200, strategy: .snowball)
check(snow.feasible && snow.months == 8 && snow.totalInterest == 0 && snow.order.first?.id == "b" && snow.order.first?.payoffMonth == 5, "debt snowball plan")
let avalanche = DebtPlanner.plan(debts: [
    DebtPlanInput(id: "a", name: "低息", balance: 1000, aprPercent: 6, minimumPayment: 100),
    DebtPlanInput(id: "b", name: "高息", balance: 1000, aprPercent: 24, minimumPayment: 100)
], monthlyBudget: 300, strategy: .avalanche)
check(avalanche.feasible && avalanche.order.first?.id == "b" && avalanche.totalInterest > 0 && avalanche.order.first!.payoffMonth < avalanche.order.last!.payoffMonth && avalanche.order.last!.interestPaid > 0, "debt avalanche plan")
check(!DebtPlanner.plan(debts: debtsPlan, monthlyBudget: 100, strategy: .snowball).feasible, "debt budget below minimum infeasible")
let dueDebt = Debt(id: "due-1", counterparty: "小王", direction: .borrow, amount: 200, paid: 0, dateKey: "2026-12-01", note: "", createdAt: invNow, dueDateKey: "2026-12-30")
check(DebtEngine.daysUntilDue(dueDebt, now: invNow) == 3 && DebtEngine.dueSoon([dueDebt], within: 7, now: invNow).count == 1 && !DebtEngine.isOverdue(dueDebt, now: invNow), "debt due soon")
let overdueDebt = Debt(id: "due-2", counterparty: "小李", direction: .borrow, amount: 200, paid: 0, dateKey: "2026-12-01", note: "", createdAt: invNow, dueDateKey: "2026-12-20")
check(DebtEngine.isOverdue(overdueDebt, now: invNow) && DebtEngine.dueSoon([dueDebt, overdueDebt], within: 7, now: invNow).count == 2, "debt overdue")

let famBoard = FamilyEngine.leaderboard(famState)
check(famBoard.count == 2 && famBoard[0].memberId == famMom.id && famBoard[0].paidTotal == 120 && famBoard[0].rank == 1, "family leaderboard")
check(famBoard.first(where: { $0.memberId == famOwner.id })?.shareTotal == 120, "family leaderboard share")
let famReport = FamilyEngine.monthlyReport(famState, ym: "2026-12")
check(famReport.totalAmount == 120 && famReport.settlementCount == 1 && famReport.perPerson == 60 && famReport.summary.contains("妈妈"), "family monthly report")

let qParse = NaturalQueryEngine.parse("上个月餐饮花了多少", categories: data.categories, now: invNow)
check(qParse.scope == .lastMonth && qParse.kind == .categoryTotal(type: .expense, categoryId: "food", categoryName: "餐饮"), "natural query parse scope/category")
let qMonth = NaturalQueryEngine.answer("本月支出多少", data: data, now: now)
check(qMonth.amount == dec.expense && qMonth.matchedCount > 0, "natural query month spend")
let qTop = NaturalQueryEngine.answer("本月花得最多的分类", data: data, now: now)
check(qTop.amount != nil && qTop.matchedCount > 0, "natural query top category")
let qBudget = NaturalQueryEngine.answer("这个月预算还剩多少", data: data, now: now)
check(qBudget.amount == Money.round2(data.settings.totalBudget - dec.expense), "natural query budget left")
let qSearch = NaturalQueryEngine.answer("搜索 瑞幸", data: data, now: invNow)
check(qSearch.scopeTitle == "本月" && qSearch.text.contains("瑞幸"), "natural query keyword")
let qNet = NaturalQueryEngine.answer("我的净资产是多少", data: data, now: now)
check(qNet.amount != nil && qNet.text.contains("净资产"), "natural query net worth")
check(NaturalQueryEngine.answer("", data: data, now: now).suggestions.count == NaturalQueryEngine.sampleQueries.count, "natural query help")

let quoteHold = InvestmentHolding(id: "q-1", name: "测试基金", code: "000001", kind: .fund, shares: 10, costPrice: 1, currentPrice: 1, note: "", updatedAt: invNow)
let quoteRes = QuoteCenterEngine.apply("000001=1.23\nBAD=9", to: [quoteHold], now: invNow)
check(quoteRes.updatedCount == 1 && quoteRes.holdings[0].currentPrice == 1.23 && quoteRes.skipped == ["BAD"], "quote import apply")
check(QuoteCenterEngine.parse("aapl=189.5; 000001，1.2345").count == 2, "quote parse separators")
let usdHold = InvestmentHolding(id: "usd-1", name: "美股", code: "AAPL", kind: .stock, shares: 10, costPrice: 4, currentPrice: 5, note: "", updatedAt: invNow, currency: "USD")
let usdMV = InvestmentEngine.marketValue(usdHold, now: invNow)
let usdCost = InvestmentEngine.cost(usdHold)
check(abs(usdMV - 356) < 0.001 && abs(usdCost - 284.8) < 0.001 && InvestmentEngine.profit(usdHold, now: invNow) == 71.2, "multi currency valuation")
let usdRound = InvestmentFileCodec.decode(InvestmentFileCodec.encode([usdHold]))
check(usdRound.count == 1 && usdRound[0].currencyCode == "USD", "multi currency codec")

var fxSnaps: [FXRateSnapshot] = []
fxSnaps = FXHistoryEngine.record(code: "USD", rate: 7.2, dateKey: "2026-12-01", into: fxSnaps)
fxSnaps = FXHistoryEngine.record(code: "USD", rate: 7.1, dateKey: "2026-12-02", into: fxSnaps)
fxSnaps = FXHistoryEngine.record(code: "USD", rate: 7.0, dateKey: "2026-12-02", into: fxSnaps)
check(FXHistoryEngine.series(code: "USD", in: fxSnaps).count == 2 && fxSnaps.last?.rate == 7.0, "fx history record/dedupe")
check(abs((FXHistoryEngine.change(code: "USD", in: fxSnaps, current: 7.0)?.delta ?? 0) + 0.2) < 0.0001, "fx history change")

// MARK: v3.8 Core 断言

// 1. 同步 Schema 3.0
let localDebt = Debt(id: "sync-d1", counterparty: "A", direction: .borrow, amount: 300, paid: 0, dateKey: "2026-12-01", note: "local", createdAt: invNow)
let remoteDebt = Debt(id: "sync-d1", counterparty: "A", direction: .borrow, amount: 300, paid: 120, dateKey: "2026-12-01", note: "local", createdAt: invNow, dueDateKey: "2026-12-31")
let incomingDebt = Debt(id: "sync-d2", counterparty: "B", direction: .lend, amount: 80, paid: 0, dateKey: "2026-12-02", note: "", createdAt: DateKey.addDays(1, to: invNow))
let localInst = InstallmentPlan(id: "sync-i1", name: "手机", total: 3000, months: 12, paidMonths: 2, startYM: "2026-10", accountId: "wx", categoryId: "shopping", icon: "📱", createdAt: invNow)
var remoteInst = localInst; remoteInst.paidMonths = 4
let localMeta = ["sync-d1": DebtMeta(aprPercent: 12, minimumPayment: 50)]
let remoteMeta = ["sync-d1": DebtMeta(aprPercent: 18, minimumPayment: nil), "sync-d2": DebtMeta(aprPercent: 0, minimumPayment: nil)]
let sync3Remote = SyncBundle(exportedAt: DateKey.addDays(1, to: invNow), deviceName: "iPhone-38", ledger: localData,
                             investments: [fund], investmentTrades: [tradeBuy], family: famState,
                             debts: [remoteDebt, incomingDebt], installments: [remoteInst], fxOverrides: ["USD": 7.12],
                             fxHistory: [FXRateSnapshot(code: "USD", rate: 7.12, dateKey: "2026-12-27")], debtMeta: remoteMeta)
let sync3 = SyncEngine.merge(localLedger: localData, localInvestments: [fund], localTrades: [tradeBuy], localFamily: famState,
                             localDebts: [localDebt], localInstallments: [localInst], localFXOverrides: ["USD": 7.2],
                             localFXHistory: [FXRateSnapshot(code: "USD", rate: 7.2, dateKey: "2026-12-26")], localDebtMeta: localMeta,
                             remote: sync3Remote)
check(sync3.debts.count == 2 && sync3.debts.first(where: { $0.id == "sync-d1" })?.paid == 120 && sync3.debts.first(where: { $0.id == "sync-d1" })?.dueDateKey == "2026-12-31" && sync3.report.debtAdded == 1, "sync v3 debt merge")
check(sync3.installments.first?.paidMonths == 4 && sync3.report.installmentAdded == 0, "sync v3 installment merge")
check(sync3.fxOverrides["USD"] == 7.12 && sync3.fxHistory.count == 2 && sync3.debtMeta["sync-d1"]?.aprPercent == 18 && sync3.debtMeta["sync-d1"]?.minimumPayment == 50, "sync v3 fx/debtMeta merge")
let sync3Encoded = try SyncBundleCodec.encode(sync3Remote)
let sync3Round = try SyncBundleCodec.decode(sync3Encoded)
check(sync3Round.schemaVersion == 3 && sync3Round.debts.count == 2 && sync3Round.installments.count == 1 && sync3Round.fxHistory.count == 1, "sync v3 roundtrip")
var rawSchema2 = try JSONSerialization.jsonObject(with: sync3Encoded) as! [String: Any]
rawSchema2["schemaVersion"] = 2
for k in ["debts", "installments", "fxOverrides", "fxHistory", "debtMeta"] { rawSchema2.removeValue(forKey: k) }
let legacySchema2 = try SyncBundleCodec.decode(try JSONSerialization.data(withJSONObject: rawSchema2))
check(legacySchema2.schemaVersion == 2 && legacySchema2.debts.isEmpty && SyncV3Engine.upgraded(legacySchema2).schemaVersion == 3, "sync v3 legacy schema 2 compat")

// 2/4/11. 备份归档 + 校验和 + 体检 + 迁移演练
let archiveRaw = try BackupArchiveCodec.encode(sync3Remote, deviceName: "iPhone-38", appVersion: "3.8.0", now: invNow)
let archiveDecoded = try BackupArchiveCodec.decodeAdaptive(archiveRaw)
check(archiveDecoded.bundle.schemaVersion == 3 && archiveDecoded.bundle.debts.count == 2 && archiveDecoded.bundle.fxHistory.count == 1, "backup archive roundtrip full bundle")
let archiveInfo = BackupInspector.inspect(archiveRaw)
check(archiveInfo.kind == .archive && archiveInfo.checksumOK == true && archiveInfo.transactionCount == localData.transactions.count && archiveInfo.debtCount == 2 && archiveInfo.issueCount == 0, "backup inspector archive")
var tampered = try JSONSerialization.jsonObject(with: archiveRaw) as! [String: Any]
tampered["checksum"] = "0000000000000000"
let tamperedRaw = try JSONSerialization.data(withJSONObject: tampered)
var checksumFailed = false
do { _ = try BackupArchiveCodec.decodeArchive(tamperedRaw) } catch let e as BackupV3Error { checksumFailed = (e == .checksumMismatch) } catch {}
check(checksumFailed, "backup checksum rejects tampered archive")
let tamperedInfo = BackupInspector.inspect(tamperedRaw)
check(tamperedInfo.checksumOK == false && tamperedInfo.issueCount == 1, "backup inspector reports checksum mismatch")
let legacyInfo = BackupInspector.inspect(try BackupCodec.encodeJSON(data))
check(legacyInfo.kind == .legacyLedger && legacyInfo.transactionCount == data.transactions.count && legacyInfo.issueCount == 0, "backup inspector legacy ledger")
let bundleOnlyInfo = BackupInspector.inspect(sync3Encoded)
check(bundleOnlyInfo.kind == .syncBundle && bundleOnlyInfo.schemaVersion == 3, "backup inspector sync bundle")
let legacyBundleRaw = DataMigrationV3.legacyBundleJSON(ledger: data)
let legacyDecoded = try SyncBundleCodec.decode(legacyBundleRaw)
check(legacyDecoded.schemaVersion == 1 && SyncV3Engine.upgraded(legacyDecoded).schemaVersion == 3, "migration legacy v1 -> v3")
let healthyAudit = DataMigrationV3.audit(data, debts: [dueDebt], installments: [localInst], fxHistory: fxSnaps)
check(healthyAudit.isHealthy && healthyAudit.score == 100, "data audit healthy")
let brokenTx = Tx(id: "dup", type: .expense, amount: -5, categoryId: "ghost", accountId: "ghost", toAccountId: nil, date: "2026-13-40", note: "", goalId: nil, recurringId: nil, createdAt: invNow)
let brokenTx2 = Tx(id: "dup", type: .expense, amount: 20, categoryId: "ghost", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "", goalId: nil, recurringId: nil, createdAt: invNow)
var brokenData = data; brokenData.transactions.append(contentsOf: [brokenTx, brokenTx2])
let brokenAudit = DataMigrationV3.audit(brokenData, debts: [], installments: [], fxHistory: [])
check(!brokenAudit.isHealthy && brokenAudit.duplicateTransactionIDs == 1 && brokenAudit.invalidTransactionCount == 1 && brokenAudit.missingCategoryCount == 2 && brokenAudit.missingAccountCount == 1, "data audit detects issues")
let repaired = DataMigrationV3.repair(brokenData)
check(repaired.removed == 1 && repaired.repaired == 1 && DataMigrationV3.audit(repaired.data, debts: [], installments: [], fxHistory: []).isHealthy, "data repair fixes issues")
check(BackupCodec.encodeCSV2(data).contains("原币金额,币种"), "csv 2.0 columns")

// 3. 完整双语 2.0：区域格式与文案
check(LedgerLocale.formatMoney(1234.5, lang: "zh") == "¥1,234.50" && LedgerLocale.formatMoney(1234.5, code: "USD", lang: "en") == "$1,234.50", "locale money format")
check(LedgerLocale.formatDate("2026-12-27", lang: "zh") == "12月27日" && LedgerLocale.formatDate("2026-12-27", lang: "en") == "Dec 27", "locale date format")
check(LedgerLocale.formatMonth("2026-12", lang: "en") == "Dec 2026" && LedgerLocale.formatMonth("2026-12", lang: "zh") == "2026年12月", "locale month format")
check(LedgerLocale.weekdayName(dayKey: "2026-12-27", lang: "en") == "Sun" && LedgerLocale.weekdayName(dayKey: "2026-12-27", lang: "zh") == "周日", "locale weekday format")
check(LedgerLocale.formatPercent(0.256, lang: "en") == "25.6%" && L10n.t38("提醒中心", AppLanguage.en.rawValue) == "Reminders" && L10n.t38("提醒中心", AppLanguage.zh.rawValue) == "提醒中心", "locale percent + l10n v38")

// 5. 自然语言记账 2.0
let seFood = SmartEntryEngine.parseOne("午饭 三十五块 微信 餐饮", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: invNow)
check(seFood.isValid && seFood.draft.amount == 35 && seFood.draft.type == .expense && seFood.draft.categoryId == "food" && seFood.draft.accountId == "wx", "smart entry chinese amount + explicit category")
let seTaxi = SmartEntryEngine.parseOne("昨天 打车 18 支付宝 交通", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: invNow)
check(seTaxi.draft.amount == 18 && seTaxi.draft.dateKey == "2026-12-26" && seTaxi.draft.categoryId == "transport" && seTaxi.draft.accountId == "alipay", "smart entry date + category + account")
let seSalary = SmartEntryEngine.parseOne("工资 5000 银行卡", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: invNow)
check(seSalary.isValid && seSalary.draft.type == .income && seSalary.draft.amount == 5000 && seSalary.draft.accountId == "bank", "smart entry income")
let seDays = SmartEntryEngine.parseOne("3天前 买了本书 45 京东 #学习", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: invNow)
check(seDays.draft.dateKey == "2026-12-24" && seDays.draft.note.contains("#学习") && seDays.draft.amount == 45, "smart entry days ago + tag")
let seBatch = SmartEntryEngine.parseBatch("午饭 32 微信 餐饮；打车 18 支付宝 交通；\n奶茶 12 现金", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: invNow)
check(seBatch.count == 3 && seBatch.filter(\.isValid).count == 3 && seBatch[0].draft.amount == 32 && seBatch[1].draft.categoryId == "transport", "smart entry batch")
let seTx = SmartEntryEngine.txDraft(from: seFood)
check(seTx.amountText == "35" && seTx.categoryId == "food" && seTx.accountId == "wx", "smart entry txDraft")

// 6. 账单雷达与提醒中心
var radarTx: [Tx] = []
for (i, d) in ["2026-10-15", "2026-11-15", "2026-12-15"].enumerated() {
    radarTx.append(Tx(id: "radar-\(i)", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: d, note: "视频会员", goalId: nil, recurringId: nil, createdAt: invNow))
}
radarTx.append(Tx(id: "radar-other", type: .expense, amount: 32, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-20", note: "午饭", goalId: nil, recurringId: nil, createdAt: invNow))
var radarData = data; radarData.transactions = radarTx
radarData.recurring = [RecurringRule(id: "rec-radar", type: .expense, amount: 50, categoryId: "phone", accountId: "wx", day: 30, note: "话费", enabled: true, sinceYM: "2026-01", createdAt: invNow)]
let bills = BillRadarEngine.detectBills(txs: radarTx, categories: data.categories, existing: [], now: invNow)
check(bills.count == 1 && bills[0].name == "视频会员" && bills[0].cadenceTitle == "Monthly" && bills[0].nextDateKey == "2027-01-15" && bills[0].daysUntilNext == 19 && abs(bills[0].averageAmount - 25) < 0.001, "bill radar monthly detection")
let videoRule = RecurringRule(id: "rec-video", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", day: 15, note: "视频会员", enabled: true, sinceYM: "2026-01", createdAt: invNow)
let billTracked = BillRadarEngine.detectBills(txs: radarTx, categories: data.categories, existing: [videoRule], now: invNow)
check(billTracked.first?.alreadyTracked == true, "bill radar tracked flag")
let radarItems = BillRadarEngine.reminders(data: radarData, debts: [dueDebt, overdueDebt], debtMeta: [:], budgetPlan: nil, now: invNow)
check(radarItems.contains(where: { $0.kind == .debt && $0.severity == .critical && $0.title.contains("逾期") }), "reminders debt overdue critical")
check(radarItems.contains(where: { $0.kind == .recurring && $0.id.contains("rec-radar") }), "reminders upcoming recurring")
check(radarItems.contains(where: { $0.kind == .budget }), "reminders budget insight")
check(radarItems.first?.kind == .debt, "reminders sorted severity first")

// 7. 预算 4.0
let bf = BudgetForecastEngine.forecast(ym: "2026-12", data: data, budgetPlan: plan36, now: now)
check(bf.daysInMonth == 31 && bf.dayOfMonth == 27 && bf.daysLeft == 5 && bf.monthBudget == 1500 && bf.spent == dec.expense && bf.hasBudget, "budget forecast basics")
check(bf.risk == (dec.expense > 1500 ? .over : (bf.projectedSpend > 1500 * 1.08 ? .high : (bf.projectedSpend > 1500 ? .medium : .low))), "budget forecast risk")
check(bf.safeDaily >= 0 && bf.projectedSpend == Money.round2(bf.dailyAverage * 31 + bf.upcomingFixed), "budget forecast projection")
let bfClosed = BudgetForecastEngine.forecast(ym: "2026-11", data: data, budgetPlan: plan36, now: now)
check(bfClosed.dayOfMonth == 30 && bfClosed.daysLeft == 1 || bfClosed.daysLeft == 0 || bfClosed.dayOfMonth == 30, "budget forecast closed month")
let bfReport = BudgetForecastEngine.report(ym: "2026-12", data: data, debts: [dueDebt], debtMeta: ["due-1": DebtMeta(aprPercent: 0, minimumPayment: 40)], budgetPlan: plan36, now: now)
check(bfReport.debtMonthlyCommitment == 40 && bfReport.debtRemaining == 200 && !bfReport.tips.isEmpty, "budget v4 report debt linkage")
var goalData38 = data
goalData38.goals = [Goal(id: "g38", name: "新手机", target: 3000, icon: "📱", colorHex: "#5AB8FF", deadline: "2027-01-10", createdAt: now)]
let paces = BudgetForecastEngine.savingsPaces(goals: goalData38.goals, data: goalData38, now: now)
check(paces.count == 1 && paces[0].progress >= 0 && paces[0].progress <= 1 && paces[0].daysLeft == 14 && (paces[0].requiredPerDay ?? 0) > 0, "budget v4 savings pace")

// 8. 自动规则 3.0 沙盒 / 优先级 / 撤销
let rLucky = AutomationRule(id: "r-lucky", name: "瑞幸归咖啡", enabled: true, field: .merchant, keyword: "瑞幸", actionCategoryId: "food", actionTag: "咖啡", createdAt: invNow)
let rBig = AutomationRule(id: "r-big", name: "大额改微信", enabled: true, field: .amountRange, keyword: "", minAmount: 100, actionAccountId: "wx", createdAt: invNow)
let rThird = AutomationRule(id: "r-third", name: "支付宝转花呗", enabled: true, field: .account, keyword: "alipay", actionAccountId: "alipay", actionTag: "支付宝", createdAt: invNow)
let movedRules = RulePriorityEngine.move(rules: [rLucky, rBig, rThird], id: "r-third", direction: -1)
check(movedRules.map(\.id) == ["r-lucky", "r-third", "r-big"] && RulePriorityEngine.move(rules: movedRules, id: "r-lucky", direction: -1).map(\.id) == movedRules.map(\.id), "rule priority move")
let sandbox = RuleSandboxEngine.preview(rules: [rLucky, rBig, rThird], data: data, limit: 50)
check(sandbox.scanned == data.transactions.filter({ $0.type == .expense && $0.goalId == nil }).count && sandbox.affected >= 1 && sandbox.items.allSatisfy({ $0.changed && $0.explanation.contains("命中规则") }), "rule sandbox preview")
let appliedRules = RuleSandboxEngine.applyToHistory(rules: [rLucky, rBig, rThird], data: data)
check(appliedRules.result.applied && appliedRules.result.changedCount == sandbox.affected && appliedRules.result.before.count == data.transactions.count, "rule apply to history count")
check(RuleSandboxEngine.preview(rules: [rLucky, rBig, rThird], data: appliedRules.data).affected == 0, "rule apply idempotent")
let undoneRules = RuleSandboxEngine.undo(data: appliedRules.data, before: appliedRules.result.before)
check(undoneRules == data, "rule undo restores")

// 9/10. 报告 3.0
let merchants12 = ReportV3Engine.merchants(txs: data.transactions, data: data, ym: "2026-12", limit: 50)
check(!merchants12.isEmpty && merchants12.count <= 50 && merchants12[0].total >= merchants12.last!.total && abs(merchants12.reduce(0) { $0 + $1.share } - 1.0) < 0.01, "report merchant ranking")
let cmp38 = ReportV3Engine.monthComparison(txs: data.transactions, data: data, ym: "2026-12")
check(cmp38.currentExpense == dec.expense && cmp38.previousYM == "2026-11" && !cmp38.topCategoryName.isEmpty, "report month comparison")
let yoy = ReportV3Engine.yearOverYear(txs: data.transactions, ym: "2026-12")
check(yoy.lastYearYM == "2025-12" && yoy.currentExpense == dec.expense, "report year over year")
let annual = ReportV3Engine.annualHighlights(txs: data.transactions, data: data, year: 2026)
check(annual.year == 2026 && annual.totalExpense >= dec.expense && !annual.topMerchantName.isEmpty && annual.topCategoryAmount > 0 && !ReportV3Engine.shareLines(year: 2026, txs: data.transactions, data: data, lang: "en").isEmpty, "report annual highlights + share lines")

// 12. 多场景账本
let travelData = SceneBookEngine.makeData(scene: .travel, from: data, name: "日本旅行", now: now)
check(travelData.transactions.isEmpty && travelData.goals.isEmpty && travelData.settings.totalBudget == 3000 && travelData.categories.count == data.categories.count, "scene book travel template")
check(BookScene.allCases.count == 5 && SceneBookEngine.suggestions(from: data).count == 5 && SceneBookEngine.suggestions(from: data).allSatisfy { !$0.suggestedCategoryIds.isEmpty }, "scene book suggestions")
var sceneBook = LedgerBook(id: "b-travel", name: "日本旅行", icon: "✈️", colorHex: "#5FE0C4", createdAt: now, scene: "travel")
let sceneBookRound = try JSONDecoder().decode(LedgerBook.self, from: try JSONEncoder().encode(sceneBook))
check(sceneBookRound.sceneTitle == "旅行账本", "scene book codable")

// 9. 性能索引 + 自动锁定策略
let idx = LedgerIndex(txs: data.transactions)
let idxDec = idx.monthStats(ym: "2026-12")
check(idx.totalCount == data.transactions.count && idxDec.expense == dec.expense && idxDec.income == dec.income && idx.categorySplit(ym: "2026-12").first?.amount == dec.byCategory.values.max(), "ledger index matches stats")
check(AutoLockPolicy.shouldLock(backgroundedAt: invNow, now: DateKey.addDays(0, to: invNow).addingTimeInterval(30), timeoutSeconds: 60) == false && AutoLockPolicy.shouldLock(backgroundedAt: invNow, now: invNow.addingTimeInterval(61), timeoutSeconds: 60) && AutoLockPolicy.shouldLock(backgroundedAt: invNow, now: invNow.addingTimeInterval(1), timeoutSeconds: 0), "auto lock policy")

print("CORE SMOKE PASSED (v3.8) · 2026-12 支出 \(dec.expense) · 徽章 \(AchievementEngine.catalog.count) 枚 · 投资 \(invSummary.count) 笔/市值 \(invSummary.marketValue) · 总回报 \(port.totalProfit) · 家庭 \(famState.members.count) 人 · 搬家 \(migPreview.drafts.count) 笔 · 预算年度 \(planYear.budget) · 雪球 \(snow.months) 月 · 查账 \(qMonth.amount ?? 0)")

