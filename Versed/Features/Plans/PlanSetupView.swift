import SwiftData
import SwiftUI

/// Sets up a new plan in a few choices: how long to take, and whether to read by day or by week.
/// The weekly schedule instead asks whether to join this week or start from the beginning.
struct PlanSetupView: View {
    let engine: PlanEngine
    let source: PlanSource
    /// Opens a plan that already exists or was just started.
    let onOpenPlan: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    /// How long to take over a book.
    private enum Length: Hashable, Identifiable {
        case days(Int)
        /// One chapter a day or week: as slow as a plan goes, offered when the usual lengths are
        /// longer than the book's chapters can fill.
        case slowest
        case byDate

        var id: Self { self }
    }

    @State private var pace: PlanPace
    @State private var length: Length
    @State private var finishDate: Date
    /// For the weekly schedule: follow the calendar, or start from the first week.
    @State private var joinsThisWeek = true
    @State private var course: String

    init(engine: PlanEngine, source: PlanSource, onOpenPlan: @escaping (String) -> Void) {
        self.engine = engine
        self.source = source
        self.onOpenPlan = onOpenPlan

        let today = VersedApp.today
        let calendar = engine.dates.calendar
        _pace = State(initialValue: source.isWeeklySchedule ? .week : .day)
        let chapters = engine.units(of: source).count
        let preferred = chapters > 300 ? 365 : chapters > 40 ? 90 : 30
        let latest = engine.latestFinish(of: source, pace: .day, today: today)
        let fits = (calendar.date(byAdding: .day, value: preferred - 1, to: today) ?? today) <= latest
        _length = State(initialValue: fits ? .days(preferred) : .slowest)
        // The end of the year, or of next year when this one is nearly over, but never later than
        // the book's chapters can fill.
        let year = calendar.component(.year, from: today)
        let yearEnd = calendar.date(from: DateComponents(year: year, month: 12, day: 31)) ?? today
        let isNearlyOver = engine.dates.days(from: today, to: yearEnd) < 14
        let usualDate = isNearlyOver ? calendar.date(byAdding: .year, value: 1, to: yearEnd) ?? yearEnd : yearEnd
        _finishDate = State(initialValue: min(usualDate, latest))
        _course = State(initialValue: engine.course(of: source) ?? engine.courses.first ?? "")
    }

    private var today: Date { VersedApp.today }

    /// The latest this plan can finish at the chosen pace, with a whole chapter each day or week.
    private var latestFinish: Date {
        engine.latestFinish(of: source, pace: pace, today: today)
    }

    private func finish(after days: Int) -> Date {
        engine.dates.calendar.date(byAdding: .day, value: days - 1, to: today) ?? today
    }

    /// Only lengths the book can fill, so the plan really takes as long as the button says.
    /// When the usual ones are too long, the slowest pace takes their place.
    private var lengths: [Length] {
        let latest = latestFinish
        let usual = [30, 90, 365].filter { finish(after: $0) <= latest }
        let isSlowestUsual = usual.last.map { finish(after: $0) == latest } ?? false
        let slowest: [Length] = usual.count < 3 && !isSlowestUsual ? [.slowest] : []
        return usual.map(Length.days) + slowest + [.byDate]
    }

    private func label(for length: Length) -> String {
        switch length {
        case .days(365): return "1 Year"
        case .days(let count): return "\(count) Days"
        case .slowest:
            // One chapter per day or week, so it takes as many days or weeks as there are chapters.
            let count = engine.units(of: source).count
            let word = pace == .day ? "Day" : "Week"
            return "\(count) \(word)\(count == 1 ? "" : "s")"
        case .byDate: return "By a Date"
        }
    }

    private var finish: Date? {
        switch length {
        case .days(let count): finish(after: count)
        case .slowest: latestFinish
        case .byDate: min(finishDate, latestFinish)
        }
    }

    /// What will actually be started, given the choices so far.
    private var chosenSource: PlanSource {
        guard source.isWeeklySchedule else { return source }
        return .weeklySchedule(course: joinsThisWeek ? nil : course)
    }

    private var store: ReadingPlanStore { ReadingPlanStore(context: modelContext, engine: engine) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Hardcover.sectionSpacing) {
                    if source.isWeeklySchedule {
                        startingPoint
                        if !joinsThisWeek && engine.courses.count > 1 { courseChoice }
                    } else {
                        lengthChoice
                    }
                    // A plan that's already going keeps its own pace, changed from its details.
                    if store.plan(for: chosenSource) == nil {
                        paceChoice
                        preview
                    }
                    startButton
                    if source.isWeeklySchedule {
                        Text(WeeklyPlanName.notice)
                            .font(.versedNote)
                            .foregroundStyle(.secondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .versedPage()
            }
            .versedScreen()
            .tint(Color.brand)
            // Reading by the week stretches what the chapters can fill, and by the day shrinks it,
            // so a length or date that no longer fits moves to the slowest that does.
            .onChange(of: pace) {
                if !lengths.contains(length) { length = lengths.last { $0 != .byDate } ?? .byDate }
                finishDate = min(finishDate, latestFinish)
            }
            .navigationTitle(engine.title(of: source))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DoneToolbarItem(title: "Cancel") { dismiss() }
            }
        }
    }

    private var startingPoint: some View {
        LedgerSection(title: "Where to Start") {
            ChoiceRow(
                title: "Join This Week",
                detail: engine.schedule.currentWeek().map { "\($0.dateRangeText()): \($0.displayLabel)" },
                isSelected: joinsThisWeek
            ) { joinsThisWeek = true }
            ChoiceRow(
                title: "Start from the Beginning",
                detail: "Week 1 starts now, at your own pace.",
                isSelected: !joinsThisWeek
            ) { joinsThisWeek = false }
        }
    }

    private var courseChoice: some View {
        LedgerSection(title: "Which Year") {
            ForEach(engine.courses, id: \.self) { option in
                ChoiceRow(title: option, isSelected: course == option) { course = option }
            }
        }
    }

    private var lengthChoice: some View {
        LedgerSection(title: "How Long") {
            ForEach(lengths) { option in
                ChoiceRow(title: label(for: option), isSelected: length == option) { length = option }
            }
            if length == .byDate {
                DateRow(title: "Finish By", date: $finishDate, earliest: today, latest: latestFinish)
            }
        }
    }

    private var paceChoice: some View {
        LedgerSection(title: "Read By") {
            BlockPicker(options: PlanPace.allCases, selection: $pace) { $0.label }
        }
    }

    private var preview: some View {
        let text = engine.preview(source: chosenSource, pace: pace, finish: finish)
        return VStack(spacing: 4) {
            Text(text.summary)
                .font(.versedRow)
                .foregroundStyle(.brand)
            if let finish = text.finish {
                Text(finish)
                    .font(.versedDetail)
                    .foregroundStyle(.secondaryText)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("Plan preview")
    }

    @ViewBuilder
    private var startButton: some View {
        if let existing = store.plan(for: chosenSource) {
            Button {
                dismiss()
                onOpenPlan(existing.id)
            } label: {
                Text("Open Your Plan").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
        } else {
            Button {
                let plan = store.start(source: chosenSource, pace: pace, finish: source.isWeeklySchedule ? nil : finish)
                dismiss()
                onOpenPlan(plan.id)
            } label: {
                Text("Start Plan").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
        }
    }
}
