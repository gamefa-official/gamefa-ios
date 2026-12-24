import Foundation

/**
 * The Microsoft sign-in in progress (its code, and the wait for it). F220 (#1545 on Android): it belongs to the app, not to the
 * Source page: leaving the page used to end the wait without a word, and the code typed at Microsoft was then never taken.
 * Only "Cancel" or a newer code ends it now.
 */
final class XboxSignIn: ObservableObject {
    static let shared = XboxSignIn()
    @Published private(set) var code: XboxAuth.DeviceCode?
    @Published private(set) var error: String?
    /** one more with each sign-in that went through */
    @Published private(set) var done = 0
    private var task: Task<Void, Never>?

    /** [refused], [unreachable]: the words for the player */
    func start(refused: @escaping @MainActor (String) -> String, unreachable: @escaping @MainActor (Error) -> String) {
        cancel()
        error = nil
        task = Task { @MainActor [weak self] in
            do {
                let dc = try await XboxAuth.requestCode()
                guard let self, !Task.isCancelled else { return }
                self.code = dc
                let r = await XboxAuth.waitForSignIn(dc)
                guard !Task.isCancelled, self.code == dc else { return }
                self.code = nil
                switch r {
                case .done: self.done += 1
                case let .failed(reason): self.error = refused(reason)
                case .cancelled: break
                }
            } catch {
                if !Task.isCancelled { self?.error = unreachable(error) }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        code = nil
    }
}
