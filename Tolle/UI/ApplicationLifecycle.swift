import AppKit

extension Notification.Name {
  static let readerWillQuit = Notification.Name("readerWillQuit")
}

/// Keeps the main run loop available to file presenters while the last sync writes finish.
@MainActor final class QuitCoordinator {
  private var flushTask: Task<Void, Never>?
  private var deadlineTask: Task<Void, Never>?
  private var completion: (@MainActor () -> Void)?

  func start(
    timeout: Duration = .seconds(3), save: () -> Void,
    synchronize: @escaping @MainActor () async -> Void,
    completion: @escaping @MainActor () -> Void
  ) {
    guard self.completion == nil else { return }
    save()
    self.completion = completion
    flushTask = Task { [weak self] in
      await synchronize()
      guard !Task.isCancelled else { return }
      self?.finish()
    }
    deadlineTask = Task { [weak self] in
      try? await Task.sleep(for: timeout)
      guard !Task.isCancelled else { return }
      // An unreachable folder must not prevent Quit. Local JSON is already saved.
      self?.finish()
    }
  }

  private func finish() {
    guard let completion else { return }
    self.completion = nil
    flushTask?.cancel()
    deadlineTask?.cancel()
    flushTask = nil
    deadlineTask = nil
    completion()
  }
}

@MainActor final class TolleAppDelegate: NSObject, NSApplicationDelegate {
  private let quit = QuitCoordinator()
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    quit.start(
      save: { NotificationCenter.default.post(name: .readerWillQuit, object: nil) },
      synchronize: { await SyncFolder.shared.flushForTermination() },
      completion: { sender.reply(toApplicationShouldTerminate: true) })
    return .terminateLater
  }
}
