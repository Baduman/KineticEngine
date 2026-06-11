import SwiftUI
import simd

struct HierarchyPanel: View {
    @EnvironmentObject var scene: KScene
    @State private var editingEntityID: UUID? = nil
    @State private var collapsedGroupIDs: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("HIERARCHY")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundColor(.secondary)
                Spacer()

                Button {
                    scene.groupSelected()
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .buttonStyle(.borderless)
                .disabled(scene.selectedEntityIDs.isEmpty)
                .help("Group Selected")

                Menu {
                    Section("Primitives") {
                        ForEach(MeshKind.primitives, id: \.self) { kind in
                            Button {
                                addEntity(kind: kind)
                            } label: {
                                Label(kind.displayName, systemImage: kind.symbolName)
                            }
                        }
                    }
                    
                    Section("Lights") {
                        Button {
                            scene.addLight(type: .directional)
                        } label: {
                            Label("Directional Light", systemImage: "sun.max.fill")
                        }
                        Button {
                            scene.addLight(type: .point)
                        } label: {
                            Label("Point Light", systemImage: "lightbulb.fill")
                        }
                    }
                    
                    Section("Assets") {
                        Button {
                            importGLTF()
                        } label: {
                            Label("Import glTF…", systemImage: "square.and.arrow.down.fill")
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Add Element")

                Button {
                    scene.duplicateSelected()
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("d", modifiers: .command)
                .disabled(scene.selectedEntityIDs.isEmpty)
                .help("Duplicate (⌘D)")

                Button {
                    scene.deleteSelected()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(scene.selectedEntityIDs.isEmpty)
                .help("Delete (⌫)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.13))

            Divider().overlay(Color(white: 0.05))

            List(selection: Binding(
                get: { scene.selectedEntityIDs },
                set: { newSet in
                    scene.selectedEntityIDs = newSet
                    if let pid = scene.primarySelectionID, !newSet.contains(pid) {
                        scene.primarySelectionID = newSet.first
                    } else if scene.primarySelectionID == nil {
                        scene.primarySelectionID = newSet.first
                    }
                }
            )) {
                ForEach(scene.entities.filter { isShownInHierarchy($0) }) { entity in
                    EntityRow(
                        entity: entity,
                        editingEntityID: $editingEntityID,
                        collapsedGroupIDs: $collapsedGroupIDs,
                        indentation: indentationLevel(for: entity)
                    )
                    .tag(entity.id)
                    .contextMenu {
                        Button {
                            editingEntityID = entity.id
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        
                        if entity.isGroup {
                            Button {
                                scene.select(entity.id)
                                scene.ungroupSelected()
                            } label: {
                                Label("Ungroup", systemImage: "folder.badge.minus")
                            }
                        }
                        
                        Button {
                            scene.select(entity.id)
                            scene.duplicateSelected()
                        } label: {
                            Label("Duplicate", systemImage: "plus.square.on.square")
                        }
                        Button {
                            scene.select(entity.id)
                            scene.deleteSelected()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Divider()
                        Button {
                            entity.isVisible.toggle()
                        } label: {
                            Label(entity.isVisible ? "Hide" : "Show", systemImage: entity.isVisible ? "eye.slash" : "eye")
                        }
                        Button {
                            scene.select(entity.id)
                            NotificationCenter.default.post(name: .init("FocusCameraOnSelected"), object: nil)
                        } label: {
                            Label("Focus on Selected (F)", systemImage: "scope")
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
        .background(Color(white: 0.11))
        .onReceive(NotificationCenter.default.publisher(for: .init("StartInlineRename"))) { notification in
            if let id = notification.object as? UUID {
                editingEntityID = id
            }
        }
    }

    private func addEntity(kind: MeshKind) {
        let n = scene.entities.count
        let entity = Entity(
            name: "\(kind.displayName) \(n + 1)",
            transform: Transform(position: SIMD3<Float>(Float(n) * 1.4 - 1.0, 0, 0)),
            color: SIMD3<Float>(
                Float.random(in: 0.3...0.95),
                Float.random(in: 0.3...0.95),
                Float.random(in: 0.3...0.95)
            ),
            meshKind: kind
        )
        scene.add(entity)
        scene.select(entity.id)
    }

    private func importGLTF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "gltf")!, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Import glTF Model"

        if panel.runModal() == .OK, let url = panel.url {
            do {
                let (vertices, indices, name, boundsMin, boundsMax) = try GLTFParser.parse(from: url)
                scene.addCustomMesh(vertices: vertices, indices: indices, name: name, boundsMin: boundsMin, boundsMax: boundsMax)
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "Failed to import glTF"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
        }
    }

    private func indentationLevel(for entity: Entity) -> CGFloat {
        var level: CGFloat = 0
        var pId = entity.parentID
        while let currentPId = pId {
            if let parent = scene.entities.first(where: { $0.id == currentPId }) {
                level += 1
                pId = parent.parentID
            } else {
                break
            }
        }
        return level * 16
    }

    private func isShownInHierarchy(_ entity: Entity) -> Bool {
        var pId = entity.parentID
        while let currentPId = pId {
            if collapsedGroupIDs.contains(currentPId) {
                return false
            }
            if let parent = scene.entities.first(where: { $0.id == currentPId }) {
                pId = parent.parentID
            } else {
                break
            }
        }
        return true
    }
}

private struct EntityRow: View {
    @ObservedObject var entity: Entity
    @Binding var editingEntityID: UUID?
    @Binding var collapsedGroupIDs: Set<UUID>
    let indentation: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            Spacer()
                .frame(width: indentation)

            if entity.isGroup {
                Button {
                    if collapsedGroupIDs.contains(entity.id) {
                        collapsedGroupIDs.remove(entity.id)
                    } else {
                        collapsedGroupIDs.insert(entity.id)
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(collapsedGroupIDs.contains(entity.id) ? -90 : 0))
                        .animation(.easeInOut(duration: 0.15), value: collapsedGroupIDs.contains(entity.id))
                }
                .buttonStyle(.plain)
                .frame(width: 12)
            } else {
                Spacer()
                    .frame(width: 12)
            }

            Button {
                entity.isVisible.toggle()
            } label: {
                Image(systemName: entity.isVisible ? "eye" : "eye.slash")
                    .foregroundColor(entity.isVisible ? Color.secondary : Color(white: 0.35))
                    .font(.system(size: 11))
                    .frame(width: 16)
            }
            .buttonStyle(.plain)
            .help(entity.isVisible ? "Hide" : "Show")

            Image(systemName: entity.isGroup ? "folder.fill" : (entity.light != nil ? "lightbulb.fill" : entity.meshKind.symbolName))
                .foregroundColor(entity.isGroup ? Color(red: 0.95, green: 0.68, blue: 0.22) : (entity.light != nil ? Color.yellow : .accentColor))
                .font(.system(size: 11))

            if editingEntityID == entity.id {
                TextField("", text: $entity.name, onCommit: {
                    editingEntityID = nil
                })
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(.primary)
                .onSubmit {
                    editingEntityID = nil
                }
            } else {
                Text(entity.name)
                    .font(.system(size: 12))
                    .foregroundColor(entity.isVisible ? .primary : Color(white: 0.45))
                    .onTapGesture(count: 2) {
                        editingEntityID = entity.id
                    }
            }
            Spacer()
        }
    }
}
