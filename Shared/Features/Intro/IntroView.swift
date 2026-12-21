import SwiftUI

/// Where the shield of the next screen is, so the opening can hand its own over without a cut.
@MainActor @Observable
final class IntroStage {
    var isPlaying: Bool
    var landing: CGRect?
    init(isPlaying: Bool) { self.isPlaying = isPlaying }
}

/// The shield at the top of the first screen. It stays hidden until the opening's shield lands on it.
struct LandingShield: View {
    var width: CGFloat
    @Environment(IntroStage.self) private var intro

    var body: some View {
        ShieldMark()
            .frame(width: width)
            .opacity(intro.isPlaying ? 0 : 1)
            .background(GeometryReader { proxy in
                Color.clear
                    .onAppear { intro.landing = proxy.frame(in: .global) }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in if intro.isPlaying { intro.landing = frame } }
            })
    }
}

struct IntroView: View {
    @Environment(IntroStage.self) private var intro
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trace = 0.0
    @State private var fill = 0.0
    @State private var peek = 0.0
    @State private var letters = 0
    @State private var tagline = 0.0
    @State private var credits = 0.0
    @State private var landing = false
    @State private var fade = 1.0
    @State private var script: Task<Void, Never>?

    private let name = Array("KidGuard")
    private let shieldWidth: CGFloat = 132

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            let resting = CGPoint(x: proxy.size.width / 2, y: proxy.size.height * 0.38)
            let target = intro.landing.map { CGPoint(x: $0.midX - frame.minX, y: $0.midY - frame.minY) }
            ZStack {
                Backdrop().opacity(landing ? 0 : 1)

                Mascot(mood: .happy, showsShield: false)
                    .frame(width: 150, height: 150)
                    .offset(y: 50 - peek * 118)
                    .opacity(peek)
                    .mask(alignment: .bottom) { Rectangle().frame(width: 260, height: 260).offset(y: -76) }
                    .position(resting)
                    .opacity(landing ? 0 : 1)

                ZStack {
                    ShieldMark(fill: fill)
                    ShieldShape().trim(from: 0, to: trace)
                        .stroke(Theme.brandGradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .opacity(landing ? 0 : 1)
                }
                .aspectRatio(0.88, contentMode: .fit)
                .frame(width: shieldWidth)
                .scaleEffect(landing ? (intro.landing?.width ?? shieldWidth) / shieldWidth : 1)
                .position(landing ? target ?? resting : resting)
                .opacity(landing && target == nil ? 0 : 1)

                VStack(spacing: Theme.Space.s) {
                    HStack(spacing: 0) {
                        ForEach(name.indices, id: \.self) { index in
                            Text(String(name[index]))
                                .opacity(index < letters ? 1 : 0)
                                .offset(y: index < letters ? 0 : 18)
                        }
                    }
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.text)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("KidGuard")
                    Text(t("intro.tagline")).font(.display(.title3, .medium)).foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center).opacity(tagline)
                }
                .padding(.horizontal, Theme.Space.xl)
                .position(x: resting.x, y: resting.y + 152)
                .opacity(landing ? 0 : 1)

                VStack(spacing: 5) {
                    Text(verbatim: "Developed by David Arsénio Martins").font(.footnote.weight(.semibold)).foregroundStyle(Theme.text)
                    Text(verbatim: "https://ividi.dev/").font(.footnote).foregroundStyle(Theme.brand)
                    Text(verbatim: "https://github.com/VidiPT89/").font(.footnote).foregroundStyle(Theme.brand)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, max(proxy.safeAreaInsets.bottom, Theme.Space.l) + Theme.Space.s)
                .opacity(landing ? 0 : credits)
            }
        }
        .ignoresSafeArea()
        .opacity(fade)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .accessibilityAction { leave() }
        .onAppear { script = Task { await play() } }
    }

    private func play() async {
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        if reduceMotion {
            (trace, fill, peek, letters, tagline, credits) = (0, 1, 1, name.count, 1, 1)
            await wait(Theme.Motion.reducedIntroLength - 0.3)
            guard !Task.isCancelled else { return }
            leave()
            return
        }
        // The first frame can be late on a cold start; the clock only starts once it is on screen.
        await wait(0.05)
        withAnimation(.easeInOut(duration: 0.7)) { trace = 1 }
        withAnimation(.easeOut(duration: 0.5)) { credits = 1 }
        await wait(0.55)
        withAnimation(.easeOut(duration: 0.35)) { fill = 1 }
        await wait(0.2)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { peek = 1 }
        for index in 1...name.count {
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) { letters = index }
            await wait(0.06)
        }
        withAnimation(.easeOut(duration: 0.35)) { tagline = 1 }
        await wait(Theme.Motion.introLength - 1.28)
        guard !Task.isCancelled else { return }
        leave()
    }

    private func leave() {
        guard !landing, fade == 1 else { return }
        script?.cancel()
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.3)) { fade = 0 } completion: { intro.isPlaying = false }
            return
        }
        fill = 1
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { landing = true } completion: { intro.isPlaying = false }
    }
}
