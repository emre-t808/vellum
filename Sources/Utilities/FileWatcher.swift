import Foundation

@MainActor
final class FileWatcher {
  private var watchedURL: URL?
  private var fileDescriptor: Int32 = -1
  private var source: DispatchSourceFileSystemObject?
  private var debounceWorkItem: DispatchWorkItem?
  private let onChange: @MainActor () -> Void

  init(onChange: @escaping @MainActor () -> Void) {
    self.onChange = onChange
  }

  func watch(url: URL) {
    stop()
    watchedURL = url
    attachSource(for: url)
  }

  func stop() {
    debounceWorkItem?.cancel()
    debounceWorkItem = nil
    source?.cancel()
    source = nil
    if fileDescriptor >= 0 {
      close(fileDescriptor)
      fileDescriptor = -1
    }
    watchedURL = nil
  }

  private func attachSource(for url: URL) {
    let fd = open(url.path, O_EVTONLY)
    guard fd >= 0 else { return }
    fileDescriptor = fd

    let dispatchSource = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd,
      eventMask: [.write, .rename, .delete, .attrib, .extend],
      queue: .main
    )

    dispatchSource.setEventHandler { [weak self] in
      guard let self else { return }
      let flags = dispatchSource.data
      if flags.contains(.rename) || flags.contains(.delete) {
        self.reattachSoon()
      }
      self.scheduleCallback()
    }

    dispatchSource.setCancelHandler {
      close(fd)
    }

    // Ownership of closing fd transfers to the cancel handler.
    fileDescriptor = -1
    source = dispatchSource
    dispatchSource.resume()
  }

  private func reattachSoon() {
    guard let url = watchedURL else { return }
    source?.cancel()
    source = nil
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
      guard let self, self.watchedURL == url else { return }
      self.attachSource(for: url)
    }
  }

  private func scheduleCallback() {
    debounceWorkItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      self?.onChange()
    }
    debounceWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)
  }

  deinit {
    source?.cancel()
    if fileDescriptor >= 0 {
      close(fileDescriptor)
    }
  }
}
