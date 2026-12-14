import Foundation
import KotobaCore

/// Polls the vocab folder's fingerprint and calls `onChange` when files are added, removed or edited.
final class FolderWatcher {
    private var timer: Timer?
    private var last: String

    init(url: URL, interval: TimeInterval = 2, onChange: @escaping () -> Void) {
        last = VocabLoader.fingerprint(folder: url)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = VocabLoader.fingerprint(folder: url)
            if now != self.last {
                self.last = now
                onChange()
            }
        }
    }

    deinit { timer?.invalidate() }
}
