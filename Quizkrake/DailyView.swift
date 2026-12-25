import Observation
import QuizCore
import SwiftUI

/// Das Tagesquiz: Stand von heute, Serie und Uhr.
@MainActor
@Observable
final class DailyModel {
    private(set) var quiz: DailyQuiz?
    private(set) var streak = DailyStreak()
    private(set) var countdown: Countdown?
    private(set) var chosen: String?
    private(set) var isShowingSolution = false
    private(set) var isLoading = false
    /// Zwischen Startseite und Ergebnis
    private(set) var isPlaying = false
    private(set) var errorText: String?

    private struct Answer: Decodable { let questions: [Question] }
    private static let quizKey = "tagesquiz", streakKey = "tagesserie"

    init() {
        if ProcessInfo.processInfo.arguments.contains("-frischerStart") {
            [Self.quizKey, Self.streakKey].forEach(UserDefaults.standard.removeObject(forKey:))
        }
        quiz = Self.load(Self.quizKey)
        streak = Self.load(Self.streakKey) ?? DailyStreak()
    }

    var today: String { DailyQuiz.day(of: .now) }
    /// Nach Mitternacht zählt der Stand von gestern nicht mehr.
    var todaysQuiz: DailyQuiz? { quiz.flatMap { $0.day == today ? $0 : nil } }
    var currentStreak: Int { streak.current(on: today) }

    /// Nummer der Frage, die gerade auf dem Bildschirm steht
    var index: Int { max(0, (quiz?.results.count ?? 0) - (isShowingSolution ? 1 : 0)) }

    func start(_ timeMode: TimeMode) async {
        guard !isLoading else { return }
        errorText = nil
        if todaysQuiz == nil {
            guard let url = API.serverURL else { return }
            isLoading = true
            defer { isLoading = false }
            do {
                let day = today
                let answer: Answer = try await API(baseURL: url).get("api/tagesquiz?tag=\(day)")
                var rng = SystemRandomNumberGenerator()
                quiz = DailyQuiz(day: day, questions: answer.questions, using: &rng)
                Self.store(quiz, Self.quizKey)
            } catch {
                errorText = error.localizedDescription
                return
            }
        }
        isPlaying = true
        ask(timeMode)
    }

    /// Liefert, ob die Antwort stimmt.
    func answer(_ answer: String?) -> Bool? {
        guard var quiz, !isShowingSolution, !quiz.isFinished else { return nil }
        let isCorrect = quiz.submit(answer)
        self.quiz = quiz
        chosen = answer
        isShowingSolution = true
        countdown = nil
        if quiz.isFinished {
            streak.record(quiz.day)
            Self.store(streak, Self.streakKey)
        }
        Self.store(quiz, Self.quizKey)
        return isCorrect
    }

    func advance(_ timeMode: TimeMode) {
        if quiz?.isFinished == true { leave() } else { ask(timeMode) }
    }

    func leave() {
        isPlaying = false
        isShowingSolution = false
        countdown = nil
        errorText = nil
    }

    private func ask(_ timeMode: TimeMode) {
        chosen = nil
        isShowingSolution = false
        countdown = timeMode.seconds.map { Countdown(total: $0) }
        countdown?.resume(at: .now)
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func store(_ value: some Encodable, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}

struct DailyView: View {
    @Environment(GameModel.self) private var model
    @Environment(DailyModel.self) private var daily

    var body: some View {
        if daily.isPlaying, let quiz = daily.quiz {
            DailyQuestionView(quiz: quiz, index: daily.index).id(daily.index)
        } else if let quiz = daily.todaysQuiz, quiz.isFinished {
            DailyResultView(quiz: quiz)
        } else {
            start
        }
    }

    private var start: some View {
        Page {
            BackHeader(title: "Tagesquiz") { model.showHome() }
            KrakeView(mood: .thinking).frame(height: 200)
            Text("Fünf Fragen, für alle dieselben. Jeden Tag neu.")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            if daily.currentStreak > 0 { StreakLabel(count: daily.currentStreak) }
            ErrorNote(text: daily.errorText)
        } footer: {
            Button("Los geht’s") {
                Task {
                    await daily.start(model.timeMode)
                    if daily.isPlaying, model.screen == .daily { model.play(.los) }
                }
            }
                .buttonStyle(MainButtonStyle(isWorking: daily.isLoading))
                .disabled(daily.isLoading)
                .accessibilityIdentifier("tagesquiz-los")
        }
    }
}

private struct StreakLabel: View {
    let count: Int

    var body: some View {
        Label("Tage in Folge: \(count)", systemImage: "flame.fill").font(.headline).foregroundStyle(Theme.coral)
    }
}

private struct DailyQuestionView: View {
    @Environment(GameModel.self) private var model
    @Environment(DailyModel.self) private var daily
    let quiz: DailyQuiz
    let index: Int

    var body: some View {
        let question = quiz.questions[index]
        QuestionPage(
            category: question.category,
            position: index,
            total: quiz.questions.count,
            text: question.text,
            answers: quiz.answers[index],
            chosen: daily.chosen,
            solution: daily.isShowingSolution
                ? Solution(correctAnswer: question.correctAnswer, explanation: question.explanation, isCorrect: quiz.results.last ?? false)
                : nil,
            countdown: daily.countdown,
            onTick: { model.tick() },
            onAnswer: { answer in
                guard let isCorrect = daily.answer(answer) else { return }
                model.playAnswer(isCorrect: isCorrect, isTimeout: answer == nil)
                model.markSeen([question.id])
            },
            onNext: {
                daily.advance(model.timeMode)
                if !daily.isPlaying { model.play(quiz.score == quiz.questions.count ? .sieg : quiz.score >= 3 ? .serie : .rundeVerloren) }
            }
        ) {
            HStack {
                Button("Tagesquiz verlassen", systemImage: "xmark") {
                    daily.leave()
                    model.showHome()
                }
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
                Spacer()
                Text("Frage \(index + 1) von \(quiz.questions.count)").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        } extra: { ReportQuestionButton(question: question) }
    }
}

private struct DailyResultView: View {
    @Environment(GameModel.self) private var model
    @Environment(DailyModel.self) private var daily
    let quiz: DailyQuiz

    var body: some View {
        Page {
            BackHeader(title: "Tagesquiz") { model.showHome() }
            KrakeView(mood: quiz.score >= 3 ? .happy : .sad).frame(height: 190)
            Text("\(quiz.score) von \(quiz.questions.count) richtig")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: quiz.dots).font(.largeTitle).accessibilityHidden(true)
            StreakLabel(count: daily.currentStreak)
            Text("Morgen gibt es fünf neue Fragen.").multilineTextAlignment(.center)
            ForEach(Array(quiz.questions.enumerated()), id: \.element.id) { index, question in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: quiz.results[index] ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(quiz.results[index] ? Theme.good : Theme.bad)
                        .accessibilityLabel(quiz.results[index] ? "richtig" : "falsch")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(question.text).font(.subheadline.bold())
                        Text("Richtig: \(question.correctAnswer)").font(.subheadline)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(Theme.card, in: .rect(cornerRadius: 20))
                .accessibilityElement(children: .combine)
            }
        } footer: {
            ShareLink(item: String(localized: "Mein Tagesquiz in der App Quizkrake: \(quiz.score) von \(quiz.questions.count)") + "\n" + quiz.dots) {
                Label("Ergebnis teilen", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(MainButtonLook())
            Button("Zum Start") { model.showHome() }.buttonStyle(MainButtonStyle(prominent: false))
        }
        .overlay { if quiz.score == quiz.questions.count { ConfettiView() } }
    }
}

/// Führt vom Start zum Tagesquiz.
struct DailyCard: View {
    @Environment(GameModel.self) private var model
    @Environment(DailyModel.self) private var daily

    var body: some View {
        HomeCard(title: "Tagesquiz", symbol: "calendar") {
            if let quiz = daily.todaysQuiz, quiz.isFinished {
                Text("Heute \(quiz.score) von \(quiz.questions.count) richtig")
            } else {
                Text("Fünf Fragen, für alle dieselben")
            }
        } action: { model.showDaily() }
        .accessibilityIdentifier("tagesquiz")
    }
}

struct HomeCard<Subtitle: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @ViewBuilder let subtitle: Subtitle
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.title2).foregroundStyle(Theme.coral).frame(width: 32).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.bold())
                    subtitle.font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
    }
}

/// Stempel je Land für richtig beantwortete Fragen
struct CulturePass: View {
    let stats: PlayerStats

    private var lands: [Land] {
        Land.allCases.sorted {
            let (one, two) = (stats.known(in: $0), stats.known(in: $1))
            return one == two ? $0.name.localizedCompare($1.name) == .orderedAscending : one > two
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Kulturpass").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text("Jede richtig beantwortete Frage zu einem Land bringt dich dem nächsten Stempel näher.").font(.subheadline)
            LazyVStack(spacing: 14) {
                ForEach(lands) { land in
                    let known = stats.known(in: land)
                    let stamp = Stamp.earned(for: known)
                    HStack(spacing: 12) {
                        Text(verbatim: land.flag).font(.largeTitle).opacity(stamp == nil ? 0.5 : 1).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: land.name).font(.headline)
                            if let stamp {
                                Label(stamp.title, systemImage: "checkmark.seal.fill").font(.subheadline.bold()).foregroundStyle(Theme.good)
                            }
                            if let next = Stamp.next(after: known) {
                                ProgressView(value: Double(known), total: Double(next.rawValue)).tint(Theme.coral)
                                Text("\(known) von \(next.rawValue) bis zum nächsten Stempel").font(.footnote)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }
}

private extension Stamp {
    var title: LocalizedStringKey {
        switch self {
        case .besuch: "Zu Besuch"
        case .stammgast: "Stammgast"
        case .ortskundig: "Ortskundig"
        case .zuhause: "Wie zu Hause"
        }
    }
}
