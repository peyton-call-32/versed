import SwiftUI

/// One verse, filling the screen. Double-tap or tap the heart to save it, and tap the tray above
/// the heart to share it. A single tap brings back the controls that step aside while reading.
struct VerseCard: View {
    let verse: Verse
    let isSaved: Bool
    /// Double-tapping always saves (it never un-saves), like most feed apps.
    let onDoubleTap: () -> Void
    /// The heart button saves or un-saves.
    let onHeartTap: () -> Void
    var onTap: () -> Void = {}

    /// Where the double-tap landed, while its heart is on screen.
    @State private var burst: HeartBurst?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.screenInsets) private var screenInsets

    private struct HeartBurst: Identifiable {
        let id = UUID()
        let location: CGPoint
    }

    var body: some View {
        ShrinkToFit {
            VStack(spacing: 20) {
                VerseText(verse.text, size: verseSize.points, relativeTo: verseSize.style)
                    .lineSpacing(6)
                    .foregroundStyle(.brand)

                VStack(spacing: 14) {
                    Ornament()
                    SmallCapsLabel(verse.reference)
                }
                .padding(.top, 6)
            }
            // VoiceOver reads the reference, then the verse, as one item.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(verse.reference)
            .accessibilityValue(verse.text)
            .accessibilityAction(named: isSaved ? "Remove from Saved" : "Save Verse", onHeartTap)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Hardcover.margin + 6)
        .padding(.top, FeedInsets.top)
        .padding(.bottom, FeedInsets.bottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageDepth(drift: reduceMotion ? 0 : 0.14, fade: 1.6)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { location in
            onDoubleTap()
            showHeartBurst(at: location)
        }
        .onTapGesture(perform: onTap)
        .overlay {
            if let burst {
                GlyphView(.heart, size: 84, fill: 1)
                    .foregroundStyle(.brand)
                    .rotationEffect(.degrees(reduceMotion ? 0 : -8))
                    .position(burst.location)
                    .id(burst.id)
                    // It pops in where the finger landed, then floats up and away.
                    // With Reduce Motion on, it simply fades.
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .scale(scale: 0.35).combined(with: .opacity),
                        removal: .offset(y: -70).combined(with: .opacity)
                    ))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            pageButtons
        }
        // A soft tap when saving, and just a tick when taking it back.
        .sensoryFeedback(trigger: isSaved) { _, nowSaved in
            nowSaved ? .impact(flexibility: .soft, intensity: 0.9) : .selection
        }
    }

    /// Share sits right above the heart, and both stay in one place, just above the band that holds
    /// the progress line or the tab bar.
    private var pageButtons: some View {
        VStack(spacing: 4) {
            shareButton
            heartButton
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.trailing, Hardcover.margin - 12)
        .padding(.bottom, screenInsets.bottom + VersedTabBar.height + 4)
    }

    /// Opens the phone's share sheet with the verse and its reference, ready to text or post.
    private var shareButton: some View {
        ShareLink(item: verse.shareText) {
            GlyphView(.share, size: 23, lineWidth: 1.2)
                .foregroundStyle(.brand)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Share verse")
    }

    private var heartButton: some View {
        Button(action: onHeartTap) {
            GlyphView(.heart, size: 25, lineWidth: 1.2, fill: isSaved ? 1 : 0)
                .foregroundStyle(.brand)
                // The ink pours in with a small lift; taking it back just settles.
                .animation(reduceMotion ? nil : .spring(duration: 0.34, bounce: 0.45), value: isSaved)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSaved ? "Remove from saved" : "Save verse")
    }

    private func showHeartBurst(at location: CGPoint) {
        let next = HeartBurst(location: location)
        withAnimation(reduceMotion ? .easeIn(duration: 0.2) : .spring(duration: 0.35, bounce: 0.45)) { burst = next }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            // A newer double-tap keeps its own heart on screen.
            guard burst?.id == next.id else { return }
            withAnimation(.easeOut(duration: 0.45)) { burst = nil }
        }
    }

    /// Shorter verses get bigger text so every verse fills the screen comfortably.
    private var verseSize: (points: CGFloat, style: Font.TextStyle) {
        switch verse.text.count {
        case ..<160: (33, .title)
        case ..<360: (29, .title)
        case ..<600: (25, .title2)
        default: (21, .title3)
        }
    }
}

#Preview {
    @Previewable @State var isSaved = false
    VerseCard(
        verse: Verse(
            id: VerseID(bookID: "jer", chapter: 31, verse: 3),
            bookName: "Jeremiah",
            text: "The LORD hath appeared of old unto me, saying, Yea, I have loved thee with an everlasting love: therefore with lovingkindness have I drawn thee."
        ),
        isSaved: isSaved,
        onDoubleTap: { isSaved = true },
        onHeartTap: { isSaved.toggle() }
    )
}
