import SwiftUI
import UIKit

// MARK: - v7.0 年度消费故事 2.0

struct AnnualStoryV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var year: Int = Int(DateKey.todayKey().prefix(4)) ?? 2026

    private var currentYear: Int { Int(DateKey.todayKey().prefix(4)) ?? 2026 }

    private var story: AnnualStoryPlusV7 {
        AnnualStoryV7Engine.make(data: store.data, year: year)
    }

    private var yearChoices: [Int] {
        [currentYear, currentYear - 1, currentYear - 2]
    }

    var body: some View {
        let s = story
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("年度消费故事")
                    V7Intro(emoji: "🎬", title: "年度消费故事 2.0",
                            message: "把一年的流水变成你的消费人格、成就徽章、年度高光卡片和可直接分享的文案；数据只在本机计算。",
                            gradientIndex: 1)
                    yearPicker
                    personaCard(s)
                    overviewCard(s)
                    cardsSection(s)
                    badgesSection(s)
                    highlightsSection(s)
                    shareCard(s)
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var yearPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(yearChoices, id: \.self) { y in
                    V6ChipButton(title: "\(y) 年", emoji: "📅", isSelected: year == y, tint: XMColor.blue) {
                        year = y
                        Haptics.tap()
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func personaCard(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MascotOrb(emoji: s.persona.emoji, size: 58, gradientIndex: 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(s.year) 消费人格")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(XMColor.textTertiary)
                        Text(s.persona.title)
                            .font(XMFont.rounded(22, weight: .heavy))
                            .foregroundStyle(Color(xmHex: s.persona.colorHex))
                        Text(s.persona.tagline)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    ForEach(s.persona.traits, id: \.self) { trait in
                        V6Tag(text: trait, color: Color(xmHex: s.persona.colorHex), emoji: "✦")
                    }
                }
                V7ShareButton(title: "分享我的消费人格", emoji: "📤", text: s.shareText)
            }
        }
    }

    private func overviewCard(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "\(s.year) 年度总览", trailingText: "\(s.unlockedBadgeCount) 枚徽章解锁")
                HStack(spacing: 8) {
                    V6MetricBox(title: "年度收入", value: Money.symbol(s.story.totalIncome), tint: XMColor.green, caption: "\(s.story.txCount) 笔记录")
                    V6MetricBox(title: "年度支出", value: Money.symbol(s.story.totalExpense), tint: XMColor.blue, caption: "活跃 \(s.story.activeDays) 天")
                }
                HStack(spacing: 8) {
                    V6MetricBox(title: "年度结余", value: Money.symbol(s.story.netSaved), tint: s.story.netSaved >= 0 ? XMColor.teal : XMColor.red, caption: s.story.netSaved >= 0 ? "攒下啦" : "超支")
                    V6MetricBox(title: "无消费日", value: "\(s.story.noSpendDays)", tint: XMColor.purple, caption: "最长连续 \(s.story.longestStreak) 天")
                    V6MetricBox(title: "日均消费", value: Money.symbol(s.story.averagePerSpendDay), tint: XMColor.orange, caption: "按消费日")
                }
                if s.story.txCount == 0 {
                    V7EmptyState(emoji: "🌱", title: "\(s.year) 年还没有流水", message: "记几笔真实支出，再回来看看你的年度人格与徽章。")
                }
            }
        }
    }

    private func cardsSection(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "年度故事卡片", trailingText: "\(s.cards.count) 张")
                ForEach(s.cards) { card in
                    HStack(alignment: .top, spacing: 10) {
                        Text(card.emoji).font(.system(size: 23))
                            .frame(width: 44, height: 44)
                            .background(Color(xmHex: card.tintHex).opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.title)
                                .font(XMFont.rounded(14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text(card.body)
                                .font(.system(size: 12.2, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(11)
                    .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color(xmHex: card.tintHex).opacity(0.20), lineWidth: 0.8))
                }
            }
        }
    }

    private func badgesSection(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "成就徽章", trailingText: "\(s.unlockedBadgeCount)/\(s.badges.count) 已解锁")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(s.badges) { b in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text(b.unlocked ? b.emoji : "🔒").font(.system(size: 20))
                                Text(b.title)
                                    .font(XMFont.rounded(12.5, weight: .bold))
                                    .foregroundStyle(b.unlocked ? XMColor.textPrimary : XMColor.textTertiary)
                                    .lineLimit(1)
                            }
                            Text(b.detail)
                                .font(.system(size: 10.8, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background((b.unlocked ? XMColor.blue.opacity(0.10) : Color.white.opacity(0.36)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .opacity(b.unlocked ? 1 : 0.72)
                    }
                }
            }
        }
    }

    private func highlightsSection(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "年度高光")
                ForEach(Array(s.highlights.enumerated()), id: \.offset) { idx, h in
                    V7TipRow(index: "\(idx + 1)", text: h)
                }
            }
        }
    }

    private func shareCard(_ s: AnnualStoryPlusV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(title: "分享文案", trailingText: "系统分享面板")
                Text(s.shareText)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                HStack(spacing: 8) {
                    V7ShareButton(title: "分享年度故事", emoji: "📤", text: s.shareText)
                    V7ActionChip(title: "复制文案", emoji: "📋", tint: XMColor.teal) {
                        UIPasteboard.general.string = s.shareText
                        Haptics.soft()
                        store.showToast("年度故事文案已复制", style: .success)
                    }
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "年度故事 2.0 说明")
                V7TipRow(index: "1", text: "消费人格根据最大支出分类占比、储蓄率与最贵单日自动判定，在不同年份可能变化。")
                V7TipRow(index: "2", text: "徽章按全年记录笔数、活跃天数、无消费日、连续记账、结余与商户探索度解锁。")
                V7TipRow(index: "3", text: "切换年份可回看过去两年的故事；所有统计只使用本机账本流水。")
            }
        }
    }
}

// MARK: - v7.0 财务小课堂 2.0

struct FinanceClassV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var progress = FinanceClassProgressV7()
    @State private var loaded = false
    @State private var expandedId: Int?
    @State private var selectedAnswers: [Int: Int] = [:]
    @State private var feedback: [Int: Bool] = [:]

    private var daily: FinanceLessonV7 { FinanceClassV7Engine.dailyPick() }

    private var otherLessons: [FinanceLessonV7] {
        FinanceClassV7Engine.lessons.filter { $0.id != daily.id }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("财务小课堂 2.0")
                    V7Intro(emoji: "🎓", title: "财务小课堂 2.0",
                            message: "每天 30 秒学一个真正用得上的理财常识，做一道小测验巩固，连续打卡养成财商肌肉。",
                            gradientIndex: 2)
                    progressCard
                    dailyCard
                    lessonsCard
                    challengeCard
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !loaded {
                progress = FinanceClassV7Engine.loadProgress()
                loaded = true
            }
        }
    }

    private var progressCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "学习进度", trailingText: "连续打卡 \(progress.streak) 天")
                HStack(spacing: 8) {
                    V6MetricBox(title: "已完成", value: "\(progress.completedCount)/\(FinanceClassV7Engine.lessons.count)", tint: XMColor.blue, caption: "课程")
                    V6MetricBox(title: "答对题数", value: "\(progress.totalCorrect)/\(progress.totalAnswered)", tint: XMColor.green, caption: "正确率 \(progress.quizAccuracy)%")
                    V6MetricBox(title: "打卡", value: "\(progress.streak) 天", tint: XMColor.orange, caption: progress.streak > 0 ? "继续保持" : "今天开始")
                }
                V6ProgressRow(title: "课程完成度", leading: "\(progress.completedCount)/\(FinanceClassV7Engine.lessons.count)", trailing: "\(Int(Double(progress.completedCount) / Double(max(1, FinanceClassV7Engine.lessons.count)) * 100))%",
                              progress: Double(progress.completedCount) / Double(max(1, FinanceClassV7Engine.lessons.count)), tint: XMColor.blue)
                Text(FinanceClassV7Engine.summary(progress))
                    .font(.system(size: 11.8, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
            }
        }
    }

    private var dailyCard: some View {
        let lesson = daily
        let read = progress.readIDs.contains(lesson.id)
        return V7Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    SectionHeader(title: "今日 30 秒", trailingText: "\(lesson.durationSeconds) 秒阅读")
                    Spacer(minLength: 0)
                    if read { V6Tag(text: "已读", color: XMColor.green, emoji: "✅") }
                }
                HStack(alignment: .top, spacing: 10) {
                    Text(lesson.emoji).font(.system(size: 26))
                        .frame(width: 46, height: 46)
                        .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lesson.title).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text(lesson.summary).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.blue)
                    }
                }
                Text(lesson.body)
                    .font(.system(size: 12.8, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let quiz = lesson.quiz {
                    quizBlock(lesson: lesson, quiz: quiz)
                }
                if !read {
                    V7ActionChip(title: "读完了，打卡今日课程", emoji: "✅", tint: XMColor.green) {
                        progress = FinanceClassV7Engine.recordRead(id: lesson.id, progress: progress)
                        FinanceClassV7Engine.saveProgress(progress)
                        Haptics.success()
                        store.showToast("今日课程已打卡，连续 \(progress.streak) 天", style: .success)
                    }
                }
            }
        }
    }

    private var lessonsCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "全部课程", trailingText: "\(FinanceClassV7Engine.lessons.count) 课 · 共约 4 分钟")
                ForEach(otherLessons) { lesson in
                    lessonRow(lesson)
                }
            }
        }
    }

    private func lessonRow(_ lesson: FinanceLessonV7) -> some View {
        let expanded = expandedId == lesson.id
        let read = progress.readIDs.contains(lesson.id)
        let correct = progress.correctIDs.contains(lesson.id)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expandedId = expanded ? nil : lesson.id }
                if !read {
                    progress = FinanceClassV7Engine.recordRead(id: lesson.id, progress: progress)
                    FinanceClassV7Engine.saveProgress(progress)
                }
                Haptics.tap()
            } label: {
                HStack(alignment: .top, spacing: 9) {
                    Text(lesson.emoji).font(.system(size: 21))
                        .frame(width: 38, height: 38)
                        .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(lesson.title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            if read { V6Tag(text: "已读", color: XMColor.green) }
                            if correct { V6Tag(text: "答对", color: XMColor.blue, emoji: "💡") }
                        }
                        Text(lesson.summary).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary).padding(.top, 8)
                }
                .padding(10)
                .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text(lesson.body)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if let quiz = lesson.quiz { quizBlock(lesson: lesson, quiz: quiz) }
                }
                .padding(11)
                .background(XMColor.blue.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.68), lineWidth: 0.8))
            }
        }
    }

    @ViewBuilder
    private func quizBlock(lesson: FinanceLessonV7, quiz: FinanceQuizV7) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Text("📝").font(.system(size: 14))
                Text("小测验").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer(minLength: 0)
                if progress.correctIDs.contains(lesson.id) { V6Tag(text: "已答对", color: XMColor.green) }
            }
            Text(quiz.question)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, option in
                let selected = selectedAnswers[lesson.id] == idx
                let answered = selectedAnswers[lesson.id] != nil
                let letter = ["A", "B", "C", "D"][min(idx, 3)]
                let letterColor: Color = selected ? Color.white : XMColor.blue
                let letterBg: Color = selected ? XMColor.blue : XMColor.blue.opacity(0.12)
                let rowBg: Color = selected ? XMColor.blue.opacity(0.12) : Color.white.opacity(0.55)
                let rowStroke: Color = selected ? XMColor.blue.opacity(0.4) : Color.white.opacity(0.72)
                let isCorrect = feedback[lesson.id] == true
                let markIcon = isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill"
                let markColor: Color = isCorrect ? XMColor.green : XMColor.red
                let rowOpacity: Double = (selectedAnswers[lesson.id] == nil || selected) ? 1 : 0.65
                let corner = RoundedRectangle(cornerRadius: 14, style: .continuous)
                Button {
                    answer(lesson: lesson, quiz: quiz, choice: idx)
                } label: {
                    HStack(spacing: 8) {
                        Text(letter)
                            .font(XMFont.rounded(11.5, weight: .heavy))
                            .foregroundStyle(letterColor)
                            .frame(width: 22, height: 22)
                            .background(letterBg, in: Circle())
                        Text(option)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(XMColor.textPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if answered && selected {
                            Image(systemName: markIcon)
                                .foregroundStyle(markColor)
                        }
                    }
                    .padding(10)
                    .background(rowBg, in: corner)
                    .overlay(corner.strokeBorder(rowStroke, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .disabled(selectedAnswers[lesson.id] != nil)
                .opacity(rowOpacity)
            }
            if let correct = feedback[lesson.id] {
                V6InfoBanner(icon: correct ? "🎉" : "💡",
                             title: correct ? "回答正确！" : "这次没选对",
                             message: quiz.explanation + (correct ? "" : " 正确答案：\(quiz.options[min(quiz.answerIndex, quiz.options.count - 1)])。"),
                             color: correct ? XMColor.green : XMColor.orange)
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white.opacity(0.68), lineWidth: 0.8))
    }

    private var challengeCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 9) {
                SectionHeader(title: "7 天财商打卡挑战", trailingText: progress.streak >= 7 ? "挑战达成 🏆" : "已连续 \(progress.streak) 天")
                V7TipRow(index: "1", text: "每天打开小课堂读 1 课并答对 1 题，连续打卡天数 +1；中断后从 1 重新开始。")
                V7TipRow(index: "2", text: "8 课全部读完、全部答对，你会掌握预算、应急金、复利、订阅清理、信用卡与保险的核心常识。")
                V7TipRow(index: "3", text: "课程内容为通用理财教育，不构成个性化投资建议。")
                V7ShareButton(title: "分享我的学习进度", emoji: "📤", text: "🎓 我正在用 Ledger 财务小课堂学理财\n\(FinanceClassV7Engine.summary(progress))")
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "每日一题怎么选")
                V7TipRow(index: "1", text: "每日课程按一年中的第几天轮换，每天打开都会换一课，第二天自动刷新。")
                V7TipRow(index: "2", text: "答错也会记录答题次数但不会增加答对题数，可以重新读一遍再挑战。")
            }
        }
    }

    private func answer(lesson: FinanceLessonV7, quiz: FinanceQuizV7, choice: Int) {
        let res = FinanceClassV7Engine.answer(lessonID: lesson.id, choice: choice, progress: progress)
        progress = res.progress
        if !progress.readIDs.contains(lesson.id) {
            progress = FinanceClassV7Engine.recordRead(id: lesson.id, progress: progress)
        }
        FinanceClassV7Engine.saveProgress(progress)
        selectedAnswers[lesson.id] = choice
        feedback[lesson.id] = res.correct
        if res.correct { Haptics.success() } else { Haptics.soft() }
    }
}