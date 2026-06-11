import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FileCommands: Commands {
    @ObservedObject var scene: KScene

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Scene") {
                newScene()
            }
            .keyboardShortcut("n", modifiers: .command)

            Divider()

            Button("Open Scene…") {
                openScene()
            }
            .keyboardShortcut("o", modifiers: .command)

            Button("Save Scene…") {
                saveScene()
            }
            .keyboardShortcut("s", modifiers: .command)
        }
    }

    private func newScene() {
        scene.loadDTO(SceneDTO(
            entities: [
                EntityDTO(
                    name: "Cube",
                    transform: Transform(),
                    color: SIMD3<Float>(0.30, 0.65, 1.0),
                    meshKind: .cube,
                    isVisible: true,
                    parentID: nil,
                    isGroup: false,
                    light: nil,
                    metallic: 0.2,
                    roughness: 0.4
                ),
                EntityDTO(
                    name: "Directional Light",
                    transform: Transform(
                        position: SIMD3<Float>(2, 3, 2),
                        rotationEuler: SIMD3<Float>(-0.6, 0.5, 0)
                    ),
                    color: SIMD3<Float>(1.0, 0.95, 0.85),
                    meshKind: .sphere,
                    isVisible: true,
                    parentID: nil,
                    isGroup: false,
                    light: KLight(type: .directional, color: SIMD3<Float>(1.0, 0.95, 0.85), intensity: 2.0),
                    metallic: 0.0,
                    roughness: 0.5
                )
            ],
            camera: CameraDTO(
                position: SIMD3<Float>(0, 1.5, 4),
                target: SIMD3<Float>(0, 0, 0),
                up: SIMD3<Float>(0, 1, 0),
                fovYDegrees: 60,
                nearZ: 0.1,
                farZ: 100
            ),
            clearColor: SIMD4<Float>(0.07, 0.08, 0.10, 1.0),
            assets: [:]
        ))
    }

    private func saveScene() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "scene.kscene.json"
        panel.canCreateDirectories = true
        panel.title = "Save Scene"

        if panel.runModal() == .OK, let url = panel.url {
            do {
                try scene.save(to: url)
            } catch {
                presentError(error, title: "Failed to save scene")
            }
        }
    }

    private func openScene() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Open Scene"

        if panel.runModal() == .OK, let url = panel.url {
            do {
                try scene.load(from: url)
            } catch {
                presentError(error, title: "Failed to open scene")
            }
        }
    }

    private func presentError(_ error: Error, title: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
