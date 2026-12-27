import Foundation

// MARK: - v7.0 财务小课堂 2.0：每日 30 秒知识、小测验、打卡挑战

struct FinanceQuizV7: Equatable, Sendable {
    var question: String
    var options: [String]
    var answerIndex: Int
    var explanation: String
}

struct FinanceLessonV7: Identifiable, Equatable, Sendable {
    var id: Int
    var title: String
    var emoji: String
    var durationSeconds: Int
    var summary: String
    var body: String
    var quiz: FinanceQuizV7?
}

struct FinanceClassProgressV7: Codable, Equatable, Sendable {
    var readIDs: [Int] = []
    var correctIDs: [Int] = []
    var lastDateKey: String = ""
    var streak: Int = 0
    var totalAnswered: Int = 0
    var totalCorrect: Int = 0

    var completedCount: Int { readIDs.count }
    var quizAccuracy: Int { totalAnswered > 0 ? Int((Double(totalCorrect) / Double(totalAnswered) * 100).rounded()) : 0 }
}

enum FinanceClassV7Engine {
    static let progressKey = "xm.finance.class.progress.v7"

    static let lessons: [FinanceLessonV7] = [
        FinanceLessonV7(id: 1, title: "50/30/20 预算法则", emoji: "🧮", durationSeconds: 30,
                        summary: "把到手收入拆成必要支出、想要支出和储蓄三块。",
                        body: "拿到工资后先分三份：50% 用于房租、吃饭、交通等必要支出；30% 留给娱乐、购物等想要支出；20% 直接存起来或还高息负债。学生党可以按 60/20/20 起步，关键是先给储蓄留位置，而不是月底剩多少存多少。",
                        quiz: FinanceQuizV7(question: "50/30/20 法则里的 20% 应该优先做什么？",
                                            options: ["全部拿去娱乐", "储蓄或还高息负债", "买一件想要很久的东西"], answerIndex: 1,
                                            explanation: "20% 是安全垫，优先储蓄和还高息负债，长期收益最大。")),
        FinanceLessonV7(id: 2, title: "应急金要存多少", emoji: "🛟", durationSeconds: 30,
                        summary: "应急金 = 3–6 个月必要支出，放在随取随用的地方。",
                        body: "应急金不是投资，而是防止意外打乱生活的缓冲垫。上班族通常准备 3–6 个月必要支出；收入不稳定或自由职业者可以准备 6–12 个月。放在货币基金或活期，重点是随时能取，不要拿去买波动大的产品。",
                        quiz: FinanceQuizV7(question: "应急金最适合放在哪里？",
                                            options: ["随取随用、波动很低的地方", "波动很大的股票", "锁定期很长的理财"], answerIndex: 0,
                                            explanation: "应急金的第一目标是安全与流动性。")),
        FinanceLessonV7(id: 3, title: "先储蓄，后消费", emoji: "🌱", durationSeconds: 30,
                        summary: "发薪日先转走储蓄，再用剩下的钱生活。",
                        body: "月底剩多少存多少，通常等于存不下。更稳的做法是设置发薪日自动转账，先把目标金额转到储蓄账户，再用剩下的钱安排生活。哪怕先存 5%，也比完全不存强，习惯建立后再逐步提高比例。",
                        quiz: FinanceQuizV7(question: "哪种顺序更容易存下钱？",
                                            options: ["花完再看剩多少", "发薪日先存一部分再花", "等年终奖一次存"], answerIndex: 1,
                                            explanation: "先储蓄能避免“月底无钱可存”。")),
        FinanceLessonV7(id: 4, title: "识别订阅刺客", emoji: "🕵️", durationSeconds: 30,
                        summary: "小额自动续费最容易悄悄吃掉预算。",
                        body: "视频会员、音乐会员、云存储、修图和 AI 工具，单看每月十几块不心疼，乘 12 个月常常就是几百上千。每月检查一次自动续费：连续两个月没用的直接取消；涨价或重复的，换成年付或同类替代。",
                        quiz: FinanceQuizV7(question: "对付隐藏订阅最有效的动作是？",
                                            options: ["完全不管，反正是小钱", "每月检查一次自动续费", "多订几个对比"], answerIndex: 1,
                                            explanation: "定期清理自动续费，能立刻释放年度预算。")),
        FinanceLessonV7(id: 5, title: "复利与时间", emoji: "⏳", durationSeconds: 30,
                        summary: "时间比一次性投入金额更重要。",
                        body: "复利就是收益继续产生收益。每月固定投入一笔钱，即使金额不大，坚持十年后的差距会非常明显。别总想着等有钱再开始，越早开始，时间越能成为你的朋友；同时要接受短期波动，别频繁追涨杀跌。",
                        quiz: FinanceQuizV7(question: "复利最需要什么？",
                                            options: ["短期暴利", "时间和持续投入", "频繁买卖"], answerIndex: 1,
                                            explanation: "时间是复利最重要的放大器。")),
        FinanceLessonV7(id: 6, title: "信用卡账单日与还款日", emoji: "💳", durationSeconds: 30,
                        summary: "账单日后的消费免息期最长，还款日前要还清。",
                        body: "账单日决定本期账单包含哪些消费，还款日是最后还款期限。大额消费可以尽量安排在账单日之后，享受更长免息期；但无论免息多久，都要在还款日前全额还清，最低还款和分期手续费通常不便宜。",
                        quiz: FinanceQuizV7(question: "信用卡怎样避免产生利息？",
                                            options: ["只还最低还款额", "在还款日前全额还清", "经常取现"], answerIndex: 1,
                                            explanation: "全额按时还款才能享受免息期。")),
        FinanceLessonV7(id: 7, title: "通胀与购买力", emoji: "🎈", durationSeconds: 30,
                        summary: "钱放着不动，购买力会被通胀慢慢稀释。",
                        body: "如果物价每年涨 2%，100 元明年大约只能买到相当于今年 98 元的东西。长期不用的钱可以考虑低风险理财或分散投资，但短期要用的钱仍以安全为主。理解通胀，是为了不把“没亏本金”误当成“没有损失”。",
                        quiz: FinanceQuizV7(question: "通胀对现金购买力的影响是？",
                                            options: ["让现金更值钱", "让现金购买力慢慢下降", "完全没有影响"], answerIndex: 1,
                                            explanation: "物价上涨会让同样金额能买到的东西变少。")),
        FinanceLessonV7(id: 8, title: "保险配置的先后顺序", emoji: "🛡️", durationSeconds: 30,
                        summary: "先保大风险，再考虑理财型保险。",
                        body: "普通人的保障顺序通常是：医保、意外险、百万医疗险、重疾险，最后再考虑寿险和储蓄型保险。保费预算建议控制在年收入的 10% 以内，先给家庭经济支柱配齐，不要优先给孩子买一堆理财险却忽略大人的保障。",
                        quiz: FinanceQuizV7(question: "保险配置应优先保障谁？",
                                            options: ["家庭经济支柱", "先给孩子买理财险", "只买最贵的"], answerIndex: 0,
                                            explanation: "家庭经济支柱倒下对现金流影响最大，应优先配置。"))
    ]

    static func loadProgress(defaults: UserDefaults = .standard) -> FinanceClassProgressV7 {
        guard let d = defaults.data(forKey: progressKey),
              let p = try? JSONDecoder().decode(FinanceClassProgressV7.self, from: d) else { return FinanceClassProgressV7() }
        return p
    }

    static func saveProgress(_ progress: FinanceClassProgressV7, defaults: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(progress) { defaults.set(d, forKey: progressKey) }
    }

    static func recordRead(id: Int, progress: FinanceClassProgressV7, now: Date = Date()) -> FinanceClassProgressV7 {
        guard lessons.contains(where: { $0.id == id }) else { return progress }
        var p = progress
        let today = DateKey.todayKey(now: now)
        if !p.readIDs.contains(id) { p.readIDs.append(id); p.readIDs.sort() }
        if p.lastDateKey != today {
            let yesterday = DateKey.key(from: DateKey.addDays(-1, to: now))
            p.streak = p.lastDateKey == yesterday ? max(1, p.streak + 1) : 1
            p.lastDateKey = today
        }
        return p
    }

    static func answer(lessonID: Int, choice: Int, progress: FinanceClassProgressV7, now: Date = Date()) -> (correct: Bool, progress: FinanceClassProgressV7) {
        guard let lesson = lessons.first(where: { $0.id == lessonID }), let quiz = lesson.quiz else {
            return (false, progress)
        }
        var p = progress
        let correct = choice == quiz.answerIndex
        p.totalAnswered += 1
        if correct {
            p.totalCorrect += 1
            if !p.correctIDs.contains(lessonID) { p.correctIDs.append(lessonID); p.correctIDs.sort() }
        }
        let today = DateKey.todayKey(now: now)
        if p.lastDateKey != today {
            let yesterday = DateKey.key(from: DateKey.addDays(-1, to: now))
            p.streak = p.lastDateKey == yesterday ? max(1, p.streak + 1) : 1
            p.lastDateKey = today
        }
        return (correct, p)
    }

    static func dailyPick(now: Date = Date()) -> FinanceLessonV7 {
        let day = DateKey.calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let idx = max(0, (day - 1) % max(1, lessons.count))
        return lessons[idx]
    }

    static func summary(_ progress: FinanceClassProgressV7) -> String {
        "已完成 \(progress.completedCount)/\(lessons.count) 课 · 答对 \(progress.totalCorrect)/\(progress.totalAnswered) 题 · 正确率 \(progress.quizAccuracy)% · 连续打卡 \(progress.streak) 天"
    }
}