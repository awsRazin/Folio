import Flutter
import UIKit
import PhotosUI
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var notebook: NotebookFiles?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      notebook = NotebookFiles(controller)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private enum ImportError: LocalizedError {
  case pdf, picture, invalid
  var errorDescription: String? {
    switch self {
    case .pdf: return "Choose a readable, unlocked PDF that permits copying and annotation."
    case .picture: return "Unable to read this image."
    case .invalid: return "Unable to access the selected file."
    }
  }
}

private final class NotebookFiles: NSObject, UIDocumentPickerDelegate, PHPickerViewControllerDelegate, UIDropInteractionDelegate {
  weak var controller: FlutterViewController?
  let channel: FlutterMethodChannel
  let worker = DispatchQueue(label: "com.awsrazin.folio.documents", qos: .userInitiated)
  let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Folio", isDirectory: true)
  private var pending: FlutterResult?
  private var exportDirectory: URL?
  private var pickingPDF = false

  init(_ controller: FlutterViewController) {
    self.controller = controller
    channel = FlutterMethodChannel(name: "folio/files", binaryMessenger: controller.binaryMessenger)
    super.init()
    controller.view.addInteraction(UIDropInteraction(delegate: self))
    channel.setMethodCallHandler { [weak self] call, reply in
      self?.handle(call, reply)
    }
  }

  func handle(_ call: FlutterMethodCall, _ reply: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    do {
      switch call.method {
      case "root":
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reply(root.path)
      case "smoke":
        #if targetEnvironment(simulator)
        reply(ProcessInfo.processInfo.arguments.contains("--folio-smoke-test"))
        #else
        reply(false)
        #endif
      case "render":
        guard let name = args["name"] as? String, name == (name as NSString).lastPathComponent,
          let index = args["page"] as? Int else { throw ImportError.invalid }
        perform(reply) { try self.render(self.root.appendingPathComponent(name), index) }
      case "import":
        guard let path = args["path"] as? String else { throw ImportError.invalid }
        perform(reply) { try self.slides(URL(fileURLWithPath: path)) }
      case "paste":
        guard let image = UIPasteboard.general.image else { reply(nil); return }
        perform(reply) { try self.photo(image) }
      case "save", "pick", "photos":
        guard pending == nil, let host = controller, host.presentedViewController == nil else {
          throw ImportError.invalid
        }
        if call.method == "photos" {
          var configuration = PHPickerConfiguration()
          configuration.filter = .images
          configuration.selectionLimit = 1
          let picker = PHPickerViewController(configuration: configuration)
          picker.delegate = self
          pending = reply
          host.present(picker, animated: true)
          return
        }
        let picker: UIDocumentPickerViewController
        if call.method == "save" {
          guard let path = args["path"] as? String, let title = args["title"] as? String,
            title == (title as NSString).lastPathComponent else { throw ImportError.invalid }
          let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
          exportDirectory = folder
          let target = folder.appendingPathComponent(title)
          let source = URL(fileURLWithPath: path)
          if let images = args["attachments"] as? [FlutterStandardTypedData], !images.isEmpty,
             let token = args["token"] as? String {
            try richPackage(source, images, token, target)
          } else {
            try FileManager.default.copyItem(at: source, to: target)
          }
          picker = UIDocumentPickerViewController(forExporting: [target], asCopy: true)
        } else {
          pickingPDF = args["type"] as? String == "application/pdf"
          picker = UIDocumentPickerViewController(forOpeningContentTypes: pickingPDF ? [.pdf] : [.image], asCopy: true)
        }
        picker.delegate = self
        pending = reply
        host.present(picker, animated: true)
      default: reply(FlutterMethodNotImplemented)
      }
    } catch {
      if pending == nil { clearExport() }
      reply(failure(error))
    }
  }

  func failure(_ error: Error) -> FlutterError {
    FlutterError(code: "notebook", message: error.localizedDescription, details: nil)
  }

  func perform(_ reply: @escaping FlutterResult, _ work: @escaping () throws -> Any) {
    worker.async {
      autoreleasepool {
        do {
          let value = try work()
          DispatchQueue.main.async { reply(value) }
        } catch {
          DispatchQueue.main.async { reply(self.failure(error)) }
        }
      }
    }
  }

  func clearExport() {
    if let dir = exportDirectory { try? FileManager.default.removeItem(at: dir) }
    exportDirectory = nil
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let reply = pending
    pending = nil
    clearExport()
    reply?(nil)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let reply = pending else { return }
    pending = nil
    if exportDirectory != nil {
      clearExport()
      reply(!urls.isEmpty)
      return
    }
    guard let url = urls.first else { reply(nil); return }
    let pdf = pickingPDF
    perform(reply) {
      defer { try? FileManager.default.removeItem(at: url) } // asCopy makes a private temporary file
      if pdf { return try self.slides(url) }
      guard let image = UIImage(contentsOfFile: url.path) else { throw ImportError.picture }
      return try self.photo(image)
    }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let reply = pending else { return }
    pending = nil
    guard let item = results.first?.itemProvider else { reply(nil); return }
    loadPhoto(item, reply)
  }

  func loadPhoto(_ provider: NSItemProvider, _ reply: @escaping FlutterResult) {
    provider.loadObject(ofClass: UIImage.self) { object, _ in
      self.perform(reply) {
        guard let image = object as? UIImage else { throw ImportError.picture }
        return try self.photo(image)
      }
    }
  }

  func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
    session.hasItemsConforming(toTypeIdentifiers: [UTType.pdf.identifier, UTType.image.identifier])
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
    UIDropProposal(operation: .copy)
  }

  func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
    guard let item = session.items.first?.itemProvider else { return }
    let deliver: FlutterResult = { [weak self] value in
      if let data = value as? [String: Any] {
        self?.channel.invokeMethod("drop", arguments: data)
      } else {
        self?.channel.invokeMethod("dropError", arguments: nil)
      }
    }
    if item.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
      item.loadFileRepresentation(forTypeIdentifier: UTType.pdf.identifier) { url, _ in
        // The provider's temporary URL expires when this callback returns.
        do {
          guard let url = url else { throw ImportError.pdf }
          let data = try self.slides(url)
          DispatchQueue.main.async { deliver(data) }
        } catch { DispatchQueue.main.async { deliver(nil) } }
      }
    } else { loadPhoto(item, deliver) }
  }

  func richPackage(_ source: URL, _ images: [FlutterStandardTypedData], _ token: String, _ target: URL) throws {
    let text = try NSMutableAttributedString(data: Data(contentsOf: source),
      options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
    for (index, data) in images.enumerated() {
      let range = (text.string as NSString).range(of: token + String(index) + "_")
      guard range.location != NSNotFound else { throw ImportError.picture }
      let attachment = NSTextAttachment()
      let image = FileWrapper(regularFileWithContents: data.data)
      image.preferredFilename = "Folio-\(index).png"
      attachment.fileWrapper = image
      text.replaceCharacters(in: range, with: NSAttributedString(attachment: attachment))
    }
    let wrapper = try text.fileWrapper(from: NSRange(location: 0, length: text.length),
      documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
    try wrapper.write(to: target, options: .atomic, originalContentsURL: nil)
  }

  func photo(_ image: UIImage) throws -> [String: Any] {
    let size = image.size
    guard size.width > 0, size.height > 0 else { throw ImportError.picture }
    let scale = min(image.scale, 1800 / max(size.width, size.height))
    let box = CGRect(x: 0, y: 0, width: max(1, size.width * scale), height: max(1, size.height * scale))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let data = UIGraphicsImageRenderer(size: box.size, format: format).pngData { _ in image.draw(in: box) }
    let name = UUID().uuidString + ".png"
    try data.write(to: root.appendingPathComponent(name), options: .atomic)
    return ["name": name]
  }

  func slides(_ source: URL) throws -> [String: Any] {
    guard let doc = CGPDFDocument(source as CFURL), doc.isUnlocked,
      doc.accessPermissions.contains([.allowsContentCopying, .allowsCommenting]), doc.numberOfPages > 0 else { throw ImportError.pdf }
    var ratios: [Double] = []
    for i in 1...doc.numberOfPages {
      guard let page = doc.page(at: i) else { throw ImportError.pdf }
      let bounds = page.getBoxRect(.cropBox)
      guard bounds.width > 0 && bounds.height > 0 else { throw ImportError.pdf }
      let rotated = page.rotationAngle % 180 != 0
      ratios.append(Double(rotated ? bounds.width/bounds.height : bounds.height/bounds.width))
    }
    let name = UUID().uuidString + ".pdf"
    try FileManager.default.copyItem(at: source, to: root.appendingPathComponent(name))
    return ["name": name, "title": source.lastPathComponent, "ratios": ratios]
  }

  func render(_ url: URL, _ index: Int) throws -> FlutterStandardTypedData {
    guard let doc = CGPDFDocument(url as CFURL), index >= 0, index < doc.numberOfPages,
      let reference = doc.page(at: index + 1) else { throw ImportError.pdf }
    let source = reference.getBoxRect(.cropBox)
    let rotated = reference.rotationAngle % 180 != 0
    let scale = 2400 / max(1, max(source.width, source.height))
    let box = CGRect(x: 0, y: 0, width: (rotated ? source.height : source.width) * scale,
                     height: (rotated ? source.width : source.height) * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let data = UIGraphicsImageRenderer(size: box.size, format: format).pngData { renderer in
      let context = renderer.cgContext
      context.setFillColor(UIColor.white.cgColor)
      context.fill(box)
      context.translateBy(x: 0, y: box.height)
      context.scaleBy(x: 1, y: -1)
      context.concatenate(reference.getDrawingTransform(.cropBox, rect: box, rotate: 0, preserveAspectRatio: true))
      context.drawPDFPage(reference)
    }
    return FlutterStandardTypedData(bytes: data)
  }
}
