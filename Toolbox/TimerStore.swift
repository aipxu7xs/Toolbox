import SwiftUI

// ============================================================
// 番茄钟状态：首页组件、番茄钟工具页共用一份
// 关掉页面计时继续走，回到首页组件还能看到剩余时间
// ============================================================

@MainActor
final class TimerStore: ObservableObject {
    @Published private(set) var remaining: Double = 25 * 60
    @Published private(set) var running = false
    @Published private(set) var isBreak = false
    @Published private(set) var round: Int = 1

    let focusLength: Double = 25 * 60
    let breakLength: Double = 5 * 60

    private var ticker: Task<Void, Never>?

    var display: String {
        let s = Int(remaining.rounded())
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var progress: Double {
        let total = isBreak ? breakLength : focusLength
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / total))
    }

    func start() {
        guard !running, remaining > 0 else { return }
        running = true
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self else { return }
                await MainActor.run { self.tick(0.25) }
            }
        }
    }

    func pause() {
        running = false
        ticker?.cancel()
        ticker = nil
    }

    func reset() {
        pause()
        remaining = isBreak ? breakLength : focusLength
    }

    private func tick(_ delta: Double) {
        guard running else { return }
        remaining = max(0, remaining - delta)
        guard remaining == 0 else { return }

        running = false
        ticker?.cancel()
        ticker = nil
        ToolAlert.fire()

        if isBreak { round += 1 }
        isBreak.toggle()
        remaining = isBreak ? breakLength : focusLength
    }
}
