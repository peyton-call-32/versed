import SwiftData
import SwiftUI

/// One plan's page: how far along it is, what's coming up, its pace, and a way to remove it.
struct PlanDetailView: View {
    let engine: PlanEngine
    let plan: ReadingPlan
    let openSchedule: () -> Void
    let onRemoved: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var confirmsRemoval = false

    private var store: ReadingPlanStore { ReadingPlanStore(context: modelContext, engine: engine) }
    private var state: PlanState { plan.state }

    var body: some View {
        let status = engine.status(of: state)
        let upcoming = engine.upcoming(for: state)
        ScrollView {
            VStack(spacing: Hardcover.sectionSpacing) {
                LedgerSection(title: "Progress") {
                    LedgerRowLabel(title: status.periodText, detail: "\(Int((status.progress * 100).rounded()))% read", symbol: nil)
                    if let reading = status.reading {
                        LedgerRowLabel(title: reading.displayLabel, detail: status.doneText ?? "Up next", symbol: nil)
                    }
                }

                if !upcoming.isEmpty {
                    LedgerSection(title: followsCalendar ? "Coming Weeks" : "Coming Up") {
                        ForEach(upcoming, id: \.self) { item in
                            LedgerRowLabel(title: item.when, detail: item.label, symbol: nil, hasLeader: true)
                        }
                    }
                }

                if !status.isFinished {
                    LedgerSection(title: "Read By", footer: paceFooter) {
                        BlockPicker(options: PlanPace.allCases, selection: paceBinding) { $0.label }
                    }
                }

                if state.finishDay != nil, !status.isFinished {
                    LedgerSection(title: "Finish", footer: "Change the date anytime. The reading left spreads across the days left.") {
                        DateRow(title: "Finish By", date: finishBinding, earliest: VersedApp.today, latest: engine.latestFinish(of: state))
                    }
                }

                if state.source.isWeeklySchedule {
                    Ledger {
                        Button(action: openSchedule) {
                            LedgerRowLabel(title: "Reading Schedule")
                        }
                        .buttonStyle(.ledgerRow)
                    }
                }

                Button {
                    confirmsRemoval = true
                } label: {
                    Text("Remove Plan").frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)

                if state.source.isWeeklySchedule {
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
        .navigationTitle(engine.title(of: state.source))
        .navigationBarTitleDisplayMode(.inline)
        .versedBackButton()
        .confirmationDialog("Remove this plan?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
            Button("Remove Plan", role: .destructive) {
                store.remove(plan)
                onRemoved()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your saved verses and streak stay.")
        }
    }

    /// The weekly plan that follows the calendar: its weeks keep the schedule's dates at either pace.
    private var followsCalendar: Bool { state.source == .weeklySchedule(course: nil) }

    /// What Day and Week change, so it's clear the toggle splits the reading rather than moving the plan.
    private var paceFooter: String {
        followsCalendar
            ? "Day splits each week’s chapters across its seven days. The weeks keep the schedule’s dates."
            : "Day or Week sets how often a new reading comes."
    }

    private var paceBinding: Binding<PlanPace> {
        Binding { state.pace } set: { store.setPace($0, of: plan) }
    }

    private var finishBinding: Binding<Date> {
        Binding {
            state.finishDay.flatMap { ReadingDay.date(forKey: $0, calendar: engine.dates.calendar) } ?? VersedApp.today
        } set: {
            store.setFinish($0, of: plan)
        }
    }
}
