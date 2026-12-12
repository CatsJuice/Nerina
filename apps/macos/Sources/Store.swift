import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class Store: ObservableObject {
    private let transient = CommandLine.arguments.contains("--smoke-test")
    @Published var settings: Settings {
        didSet {
            if !transient, let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: "Nerina.settings.v2")
            }
            changed?(oldValue)
        }
    }
    @Published var stats = "准备渲染…"
    var changed: ((Settings) -> Void)?
    var takePhoto: ((URL) throws -> Void)?

    init() {
        if !transient, let data = UserDefaults.standard.data(forKey: "Nerina.settings.v2"),
           let value = try? Settings.decode(data) {
            settings = value
        } else { settings = Settings() }
    }
    func preset(_ id: Int) { settings = settings.scene(id) }
    func faceTank() {
        var s = settings
        s.yaw = 0; s.pitch = 0; s.zoom = 1
        settings = s
    }
    func resetCamera() {
        var s = settings
        s.yaw = 21; s.pitch = 10; s.zoom = 1
        settings = s
    }
    func shuffle() { settings.seed = Int.random(in: 1...999999) }
    func saveScene() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Nerina.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(settings).write(to: url, options: .atomic)
        } catch { NSAlert(error: error).runModal() }
    }
    func openScene() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var imported = try Settings.decode(Data(contentsOf:url))
            imported.wallpaper = settings.wallpaper
            imported.allScreens = settings.allScreens
            settings = imported
        } catch { NSAlert(error: error).runModal() }
    }
    func snapshot() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Nerina.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try takePhoto?(url) }
        catch { NSAlert(error: error).runModal() }
    }
}
