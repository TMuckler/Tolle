import AppKit
import SwiftUI

struct ReaderImage: Identifiable {
  let id = UUID()
  let image: NSImage
}
struct ImageViewer: View {
  let image: ReaderImage
  let session: ReaderSession
  @State private var zoom: ImageScrollView?
  var body: some View {
    ZStack(alignment: .topTrailing) {
      Color.black.opacity(0.96).onTapGesture { session.image = nil }
      ZoomableImage(image: image.image, onReady: { zoom = $0 }, onClose: { session.image = nil })
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      HStack {
        Button {
          zoom?.changeZoom(1 / 1.25)
        } label: {
          Label("Zoom Out", systemImage: "minus.magnifyingglass")
        }.help("Zoom out")
        Button {
          zoom?.changeZoom(1.25)
        } label: {
          Label("Zoom In", systemImage: "plus.magnifyingglass")
        }.help("Zoom in")
        Button {
          session.image = nil
        } label: {
          Label("Close Image", systemImage: "xmark")
        }.help("Close image (Esc)")
      }.labelStyle(.iconOnly).padding(20)
    }.preferredColorScheme(.dark)
      .onExitCommand { session.image = nil }
      .onChange(of: session.imageZoomDelta) { old, value in
        zoom?.changeZoom(value > old ? 1.25 : 1 / 1.25)
      }
      .accessibilityLabel("Image viewer")
  }
}
private struct ZoomableImage: NSViewRepresentable {
  let image: NSImage
  let onReady: (ImageScrollView) -> Void
  let onClose: () -> Void
  func makeNSView(context: Context) -> ImageScrollView {
    let scroll = ImageScrollView()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = false
    scroll.hasHorizontalScroller = false
    scroll.allowsMagnification = true
    scroll.maxMagnification = 8
    scroll.onClose = onClose
    let view = PannableImage()
    view.image = image
    view.imageScaling = .scaleProportionallyUpOrDown
    view.frame = NSRect(origin: .zero, size: image.size)
    scroll.documentView = view
    scroll.contentView = CenteredClipView()
    scroll.contentView.drawsBackground = false
    scroll.documentView = view
    DispatchQueue.main.async {
      onReady(scroll)
      scroll.fit()
    }
    return scroll
  }
  func updateNSView(_ nsView: ImageScrollView, context: Context) {}
}
@MainActor final class ImageScrollView: NSScrollView {
  var onClose: (() -> Void)?
  private var fitted = false
  private var lastFitSize = NSSize.zero
  private var isAtFit: Bool { !fitted || abs(magnification - fitMagnification) < 0.001 }
  private(set) var fitMagnification: CGFloat = 1
  func fit() {
    guard let doc = documentView, doc.frame.width > 0, doc.frame.height > 0,
      contentSize.width > 1, contentSize.height > 1
    else { return }
    let scale = min(
      maxMagnification,
      min(contentSize.width / doc.frame.width, contentSize.height / doc.frame.height) * 0.92)
    fitted = true
    lastFitSize = contentSize
    fitMagnification = max(0.01, scale)
    minMagnification = min(1, fitMagnification)
    magnification = fitMagnification
  }
  override func setFrameSize(_ newSize: NSSize) {
    let shouldFit = isAtFit
    super.setFrameSize(newSize)
    if shouldFit { fit() }
  }
  override func layout() {
    super.layout()
    if isAtFit && contentSize != lastFitSize { fit() }
  }
  func changeZoom(_ factor: Double) {
    magnification = min(maxMagnification, max(minMagnification, magnification * factor))
  }
  override func mouseDown(with event: NSEvent) { onClose?() }
}
private final class CenteredClipView: NSClipView {
  override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
    var rect = super.constrainBoundsRect(proposedBounds)
    if let doc = documentView {
      if doc.frame.width < rect.width { rect.origin.x = (doc.frame.width - rect.width) / 2 }
      if doc.frame.height < rect.height { rect.origin.y = (doc.frame.height - rect.height) / 2 }
    }
    return rect
  }
}
private final class PannableImage: NSImageView {
  override func mouseDown(with event: NSEvent) {
    guard let scroll = enclosingScrollView else { return }
    if event.clickCount == 2 {
      scroll.magnification =
        abs(scroll.magnification - 1) < 0.01
        ? ((scroll as? ImageScrollView)?.fitMagnification ?? scroll.minMagnification) : 1
      return
    }
    let origin = scroll.contentView.bounds.origin
    let start = event.locationInWindow
    while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      if next.type == .leftMouseUp { break }
      let p = next.locationInWindow
      scroll.contentView.scroll(
        to: NSPoint(
          x: origin.x - (p.x - start.x) / scroll.magnification,
          y: origin.y - (p.y - start.y) / scroll.magnification))
      scroll.reflectScrolledClipView(scroll.contentView)
    }
  }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}
