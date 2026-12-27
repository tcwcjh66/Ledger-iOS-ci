import Foundation

// MARK: - 示例数据生成器（与网页版 1:1 移植：mulberry32 固定种子，结果可复现）
//
// 固定种子 20261227，覆盖 2026-07-01 ～ min(今天, 2026-12-27)，
// 生成 588 笔日常流水 + 12 笔月度转账 + 2 笔兼职 + 周期记账 18 笔 = 606 笔。

final class Mulberry32 {
    private var a: UInt32
    init(seed: UInt32) { a = seed }
    func next() -> Double {
        a = a &+ 0x6D2B79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4294967296.0
    }
}

enum SampleData {
    static let seed: UInt32 = 20261227
    static let lastDayCap = "2026-12-27"
    static let firstDay = "2026-07-01"
    static let totalBudget: Double = 2000
    static let categoryBudgets: [String: Double] = [
        "food": 1000, "transport": 200, "shopping": 300, "daily": 160, "fun": 200,
        "study": 120, "phone": 60, "gift": 100, "clothes": 220, "medical": 80, "housing": 80
    ]

    private static func roundHalf(_ n: Double) -> Double { (n * 2).rounded() / 2 }
    private static func between(_ a: Double, _ b: Double, _ rng: Mulberry32) -> Double { a + rng.next() * (b - a) }
    private static func pick<T>(_ arr: [T], _ rng: Mulberry32) -> T { arr[Int(rng.next() * Double(arr.count)) % arr.count] }

    private static func accPick(_ rng: Mulberry32) -> String {
        if rng.next() < 0.60 { return "wx" }
        if rng.next() < 0.90 { return "alipay" }
        return rng.next() < 0.50 ? "cash" : "bank"
    }

    static func generateTransactions(now: Date = Date()) -> [Tx] {
        let rng = Mulberry32(seed: seed)
        var txs: [Tx] = []
        var counter = 0

        func append(_ type: TxType, _ amount: Double, _ cat: String, _ acc: String, _ dateKey: String, _ note: String, time: Bool = true) {
            let h = 7 + Int(rng.next() * 15)
            let mi = Int(rng.next() * 60)
            counter += 1
            txs.append(Tx(
                id: String(format: "t_%04d", counter),
                type: type,
                amount: Money.round2(amount),
                categoryId: cat,
                accountId: acc,
                toAccountId: nil,
                date: dateKey,
                note: note,
                goalId: nil,
                recurringId: nil,
                createdAt: DateKey.dateAt(dayKey: dateKey, hour: h, minute: mi)
            ))
        }

        let start = DateKey.date(from: firstDay)
        // 以“账本日”粒度比较（当天零点，DateKey.date 返回当天正午），确保今天也会生成
        let todayKey = DateKey.key(from: now)
        let lastKey = min(todayKey, lastDayCap)
        let end = DateKey.date(from: lastKey)

        var day = start
        while day <= end {
            let ds = DateKey.key(from: day)
            let dow = DateKey.weekdayIndex(ds)
            let wknd = (dow == 1 || dow == 7)

            // 早饭
            if !wknd && rng.next() < 0.62 {
                let amt = roundHalf(between(4, 8.5, rng)); let acc = accPick(rng)
                let note = pick(["食堂早饭 包子豆浆", "肠粉+豆浆", "面包牛奶", "小笼包", "食堂早餐"], rng)
                append(.expense, amt, "food", acc, ds, note)
            }
            // 午饭（注意：JS 的 || / && 短路顺序要一致，随机数消耗才一致）
            if (!wknd && rng.next() < 0.9) || (wknd && rng.next() < 0.55) {
                let amt = roundHalf(between(12, 22, rng)); let acc = accPick(rng)
                let note = pick(["食堂午饭", "猪脚饭", "麻辣烫", "螺蛳粉", "黄焖鸡", "沙县小吃", "外卖午饭", "自选餐"], rng)
                append(.expense, amt, "food", acc, ds, note)
            }
            // 晚饭
            if rng.next() < 0.80 {
                let amt = roundHalf(between(13, 24, rng)); let acc = accPick(rng)
                let note = pick(["食堂晚饭", "自选餐", "煲仔饭", "面馆", "烧烤", "小炒", "外卖晚饭"], rng)
                append(.expense, amt, "food", acc, ds, note)
            }
            // 奶茶咖啡
            if rng.next() < 0.24 {
                let amt = roundHalf(between(8, 16, rng)); let acc = accPick(rng)
                let note = pick(["蜜雪冰城", "瑞幸咖啡", "奶茶", "果茶", "柠檬茶"], rng)
                append(.expense, amt, "food", acc, ds, note)
            }
            // 交通
            if !wknd && rng.next() < 0.48 {
                let amt = Double(pick([2, 4, 6, 6, 7], rng)); let acc = accPick(rng)
                let note = pick(["地铁", "公交", "地铁通勤", "共享单车"], rng)
                append(.expense, amt, "transport", acc, ds, note)
            }
            if wknd && rng.next() < 0.20 {
                let amt = roundHalf(between(12, 36, rng)); let acc = accPick(rng)
                let note = pick(["滴滴打车", "打车回校", "公交地铁"], rng)
                append(.expense, amt, "transport", acc, ds, note)
            }
            // 购物
            if rng.next() < 0.085 {
                let amt = between(25, 110, rng); let acc = rng.next() < 0.7 ? "alipay" : accPick(rng)
                let note = pick(["淘宝", "拼多多", "超市采购", "抖音小店", "便利店"], rng)
                append(.expense, amt, "shopping", acc, ds, note)
            }
            // 日用
            if rng.next() < 0.11 {
                let amt = between(10, 40, rng); let acc = accPick(rng)
                let note = pick(["抽纸", "洗发水", "洗衣液", "牙膏", "垃圾袋", "水果"], rng)
                append(.expense, amt, "daily", acc, ds, note)
            }
            // 娱乐
            if rng.next() < 0.075 {
                let amt = between(18, 80, rng); let acc = accPick(rng)
                let note = pick(["电影票", "游戏充值", "B站大会员", "KTV", "剧本杀", "桌游"], rng)
                append(.expense, amt, "fun", acc, ds, note)
            }
            // 学习
            if rng.next() < 0.055 {
                let amt = between(12, 55, rng); let acc = accPick(rng)
                let note = pick(["打印资料", "买书", "网课", "文具"], rng)
                append(.expense, amt, "study", acc, ds, note)
            }
            // 医疗
            if rng.next() < 0.02 {
                let amt = between(12, 55, rng); let acc = accPick(rng)
                let note = pick(["感冒药", "校医院", "创可贴", "药店"], rng)
                append(.expense, amt, "medical", acc, ds, note)
            }
            // 服饰
            if rng.next() < 0.02 {
                let amt = between(59, 180, rng); let acc = rng.next() < 0.6 ? "alipay" : accPick(rng)
                let note = pick(["优衣库T恤", "运动鞋", "卫衣", "袜子"], rng)
                append(.expense, amt, "clothes", acc, ds, note)
            }
            // 人情
            if rng.next() < 0.02 {
                let amt = between(28, 100, rng); let acc = accPick(rng)
                let note = pick(["室友生日礼物", "请室友喝奶茶", "发红包", "聚餐AA"], rng)
                append(.expense, amt, "gift", acc, ds, note)
            }
            // 居住
            if rng.next() < 0.015 {
                let amt = between(25, 60, rng)
                let note = pick(["宿舍水电", "桶装水"], rng)
                append(.expense, amt, "housing", "alipay", ds, note)
            }
            day = DateKey.addDays(1, to: day)
        }

        // 每月 2 号：储蓄卡 → 微信 / 支付宝
        for ym in ["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12"] {
            for (to, amount) in [("wx", 1100.0), ("alipay", 800.0)] {
                let dkey = ym + "-02"
                if dkey <= lastKey {
                    counter += 1
                    txs.append(Tx(
                        id: String(format: "t_%04d", counter),
                        type: .transfer, amount: amount, categoryId: nil,
                        accountId: "bank", toAccountId: to, date: dkey,
                        note: "转账到" + (to == "wx" ? "微信钱包" : "支付宝"),
                        goalId: nil, recurringId: nil,
                        createdAt: DateKey.dateAt(dayKey: dkey, hour: 9, minute: 0)
                    ))
                }
            }
        }

        // 兼职收入（常量金额，只消耗记账时间的两个随机数）
        if "2026-11-14" <= lastKey { append(.income, 300, "parttime", "wx", "2026-11-14", "周末兼职") }
        if "2026-12-06" <= lastKey { append(.income, 200, "parttime", "wx", "2026-12-06", "发传单兼职") }

        return txs
    }

    static func recurringRules(sinceYM: String) -> [RecurringRule] {
        let created = DateKey.date(from: sinceYM + "-01")
        return [
            RecurringRule(id: "r_allow", type: .income, amount: 2000, categoryId: "allowance", accountId: "bank", day: 1, note: "本月生活费", enabled: true, sinceYM: sinceYM, createdAt: created),
            RecurringRule(id: "r_phone", type: .expense, amount: 39, categoryId: "phone", accountId: "alipay", day: 10, note: "话费充值", enabled: true, sinceYM: sinceYM, createdAt: created),
            RecurringRule(id: "r_vip", type: .expense, amount: 15, categoryId: "fun", accountId: "wx", day: 15, note: "视频会员", enabled: true, sinceYM: sinceYM, createdAt: created)
        ]
    }
}