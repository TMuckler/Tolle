import AppKit
import Foundation

/// All coordinated reads and read/merge/write transactions happen off the UI actor.
actor SyncDisk {
  func exchange(
    folder: URL, key: String, local: BookState, presenter: SyncPresenter? = nil
  ) throws -> BookState {
    let url = folder.appendingPathComponent(key + ".json")
    if FileManager.default.isUbiquitousItem(at: url) {
      try? FileManager.default.startDownloadingUbiquitousItem(at: url)
      let values = try url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
      if values.ubiquitousItemDownloadingStatus == .notDownloaded {
        throw BookError(message: "Waiting for iCloud to download this reading file.")
      }
    }
    var coordinationError: NSError?
    var result: Result<BookState, any Error>?
    NSFileCoordinator(filePresenter: presenter).coordinate(
      writingItemAt: url, options: .forMerging, error: &coordinationError
    ) { coordinated in
      result = Result {
        let remote: BookState
        if FileManager.default.fileExists(atPath: coordinated.path) {
          let values = try coordinated.resourceValues(forKeys: [.fileSizeKey])
          guard (values.fileSize ?? 0) < 8 * 1024 * 1024 else {
            throw BookError(message: "The sync file is too large.")
          }
          remote = try JSONDecoder().decode(BookState.self, from: Data(contentsOf: coordinated))
        } else {
          remote = BookState()
        }
        var merged = SyncMerge.merge(local, remote)
        let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: coordinated) ?? []
        var resolvedConflicts: [NSFileVersion] = []
        for version in conflicts {
          if let data = try? Data(contentsOf: version.url),
            let state = try? JSONDecoder().decode(BookState.self, from: data)
          {
            merged = SyncMerge.merge(merged, state)
            resolvedConflicts.append(version)
          }
        }
        if merged != remote || !FileManager.default.fileExists(atPath: coordinated.path) {
          let encoder = JSONEncoder()
          encoder.outputFormatting = [.sortedKeys]
          try encoder.encode(merged).write(to: coordinated, options: .atomic)
        }
        for version in resolvedConflicts { version.isResolved = true }
        return merged
      }
    }
    if let coordinationError { throw coordinationError }
    guard let result else { throw BookError(message: "The sync folder couldn't be reached.") }
    return try result.get()
  }
}
final class SyncPresenter: NSObject, NSFilePresenter, @unchecked Sendable {
  let presentedItemURL: URL?
  let presentedItemOperationQueue: OperationQueue
  let changed: @MainActor @Sendable () -> Void
  init(url: URL, changed: @escaping @MainActor @Sendable () -> Void) {
    presentedItemURL = url
    self.changed = changed
    presentedItemOperationQueue = OperationQueue()
    presentedItemOperationQueue.maxConcurrentOperationCount = 1
  }
  func presentedItemDidChange() { Task { @MainActor in changed() } }
  func presentedSubitemDidChange(at url: URL) { Task { @MainActor in changed() } }
  func presentedSubitemDidAppear(at url: URL) { Task { @MainActor in changed() } }
  func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) { Task { @MainActor in changed() } }
  func presentedSubitem(at url: URL, didGain version: NSFileVersion) {
    Task { @MainActor in changed() }
  }
}
@MainActor @Observable final class SyncFolder {
  static let shared = SyncFolder()
  private(set) var folder: URL?
  var status = "Local data only"
  @ObservationIgnored private let disk = SyncDisk()
  @ObservationIgnored private let store: StateStore
  @ObservationIgnored private var preparingToQuit = false
  @ObservationIgnored private var presenter: SyncPresenter?
  @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
  @ObservationIgnored private var watchTask: Task<Void, Never>?
  @ObservationIgnored private var scopeStarted = false
  private init() {
    store = .shared
    restore()
  }
  init(store: StateStore, folder: URL) {
    self.store = store
    activate(folder)
  }
  private func restore() {
    guard let data = UserDefaults.standard.data(forKey: "syncFolderBookmark") else { return }
    do {
      var stale = false
      let url = try URL(
        resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil,
        bookmarkDataIsStale: &stale)
      activate(url)
      if stale { try persist(url) }
    } catch { status = "Choose the sync folder again to reconnect." }
  }
  func choose() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false
    panel.title = "Choose Sync Folder"
    panel.prompt = "Use Folder"
    panel.message =
      "Choose the same folder in iCloud Drive on each Mac. Only reading positions and bookmarks are saved here."
    panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Mobile Documents/com~apple~CloudDocs")
    panel.nameFieldStringValue = AppIdentity.name
    if panel.runModal() == .OK, let url = panel.url {
      do {
        try persist(url)
        activate(url)
        reconcile()
      } catch { status = error.localizedDescription }
    }
  }
  private func persist(_ url: URL) throws {
    let started = url.startAccessingSecurityScopedResource()
    defer { if started { url.stopAccessingSecurityScopedResource() } }
    let data = try url.bookmarkData(
      options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    UserDefaults.standard.set(data, forKey: "syncFolderBookmark")
  }
  private func activate(_ url: URL) {
    stop()
    folder = url
    scopeStarted = url.startAccessingSecurityScopedResource()
    status = "Syncing with \(url.lastPathComponent)"
    let presenter = SyncPresenter(url: url) { [weak self] in self?.scheduleReconcile() }
    self.presenter = presenter
    NSFileCoordinator.addFilePresenter(presenter)
    // File presenters report coordinated iCloud changes; periodic reconciliation also retries offline failures.
    watchTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(20))
        guard !Task.isCancelled else { return }
        self?.reconcile()
      }
    }
  }
  func disconnect() {
    stop()
    folder = nil
    UserDefaults.standard.removeObject(forKey: "syncFolderBookmark")
    status = "Local data only"
  }
  func stop() {
    watchTask?.cancel()
    for task in tasks.values { task.cancel() }
    tasks = [:]
    if let presenter { NSFileCoordinator.removeFilePresenter(presenter) }
    presenter = nil
    if scopeStarted, let folder { folder.stopAccessingSecurityScopedResource() }
    scopeStarted = false
  }
  private func scheduleReconcile() { reconcile() }
  func reconcile() {
    guard !preparingToQuit else { return }
    for key in store.states.keys { enqueue(key) }
  }
  func flushForTermination() async {
    guard folder != nil else { return }
    preparingToQuit = true
    watchTask?.cancel()
    for key in Array(store.states.keys) { enqueue(key, immediate: true) }
    let pending = Array(tasks.values)
    for task in pending { await task.value }
  }
  func enqueue(_ key: String, immediate: Bool = false) {
    guard let folder, !preparingToQuit || immediate else { return }
    // A queued save always re-reads local state before and after its coordinated transaction.
    tasks[key]?.cancel()
    let activePresenter = presenter
    tasks[key] = Task { [weak self] in
      if !immediate { try? await Task.sleep(for: .milliseconds(300)) }
      guard !Task.isCancelled, let self else { return }
      let local = store.state(key)
      do {
        let remote = try await disk.exchange(
          folder: folder, key: key, local: local, presenter: activePresenter)
        guard !Task.isCancelled else { return }
        let merged = SyncMerge.merge(store.state(key), remote)
        if merged != store.state(key) {
          store.save(merged, key: key, publish: false)
        }
        status = "Syncing with \(folder.lastPathComponent)"
      } catch {
        guard !Task.isCancelled else { return }
        status = "Sync unavailable. Reading data is saved on this Mac; retrying automatically."
      }
    }
  }
}
