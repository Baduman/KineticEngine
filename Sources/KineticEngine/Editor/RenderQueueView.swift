import SwiftUI
import Cocoa

struct RenderQueueView: View {
    @EnvironmentObject var scene: KScene
    @Binding var isPresented: Bool

    // Settings
    @State private var startFrame: Int = 0
    @State private var endFrame: Int = 240
    @State private var fpsSelection: Double = 24.0
    @State private var presetIndex: Int = 1 // 1080p default
    @State private var customWidth: Int = 1920
    @State private var customHeight: Int = 1080
    @State private var outputFolder: String = ""

    // Presets
    struct ResolutionPreset: Identifiable {
        let id = UUID()
        let name: String
        let width: Int
        let height: Int
    }
    
    private let presets = [
        ResolutionPreset(name: "720p HD (1280x720)", width: 1280, height: 720),
        ResolutionPreset(name: "1080p Full HD (1920x1080)", width: 1920, height: 1080),
        ResolutionPreset(name: "4K Ultra HD (3840x2160)", width: 3840, height: 2160),
        ResolutionPreset(name: "Custom Resolution", width: 1920, height: 1080)
    ]

    // Active dimensions
    private var exportWidth: Int {
        if presetIndex < presets.count - 1 {
            return presets[presetIndex].width
        }
        return customWidth
    }

    private var exportHeight: Int {
        if presetIndex < presets.count - 1 {
            return presets[presetIndex].height
        }
        return customHeight
    }

    // Render Progress State
    @State private var isRendering: Bool = false
    @State private var currentFrame: Int = 0
    @State private var progress: Double = 0.0
    @State private var lastRenderedImage: NSImage? = nil
    @State private var statusMessage: String = "Ready to start export"
    @State private var elapsedSeconds: Double = 0.0
    @State private var remainingSeconds: Double = 0.0
    @State private var framesPerSecond: Double = 0.0
    @State private var activeTask: Task<Void, Never>? = nil

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    var body: some View {
        HStack(spacing: 24) {
            // Left Column: Render Settings & Actions
            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack(spacing: 8) {
                    Image(systemName: "video.badge.plus")
                        .font(.system(size: 20))
                        .foregroundColor(.accentColor)
                    Text("Render Queue & Exporter")
                        .font(.system(size: 16, weight: .bold))
                }
                .padding(.bottom, 4)

                // Settings Group
                VStack(alignment: .leading, spacing: 14) {
                    // Output folder selector
                    VStack(alignment: .leading, spacing: 5) {
                        Text("OUTPUT FOLDER")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                        
                        HStack(spacing: 8) {
                            TextField("Select folder...", text: $outputFolder)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                                .disabled(isRendering)
                            
                            Button(action: selectFolder) {
                                Text("Browse...")
                            }
                            .controlSize(.small)
                            .disabled(isRendering)
                        }
                    }

                    // Frame Range Group
                    VStack(alignment: .leading, spacing: 5) {
                        Text("FRAME RANGE")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                        
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Start").font(.system(size: 9)).foregroundColor(.secondary)
                                TextField("0", value: $startFrame, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    .frame(width: 60)
                                    .disabled(isRendering)
                            }
                            
                            VStack(alignment: .leading, spacing: 3) {
                                Text("End").font(.system(size: 9)).foregroundColor(.secondary)
                                TextField("240", value: $endFrame, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    .frame(width: 60)
                                    .disabled(isRendering)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("FPS").font(.system(size: 9)).foregroundColor(.secondary)
                                Picker("", selection: $fpsSelection) {
                                    Text("12").tag(12.0)
                                    Text("24").tag(24.0)
                                    Text("30").tag(30.0)
                                    Text("60").tag(60.0)
                                }
                                .labelsHidden()
                                .controlSize(.small)
                                .frame(width: 65)
                                .disabled(isRendering)
                            }
                        }
                    }

                    // Resolution Preset Picker
                    VStack(alignment: .leading, spacing: 5) {
                        Text("RESOLUTION PRESET")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.secondary)
                        
                        Picker("", selection: $presetIndex) {
                            ForEach(0..<presets.count, id: \.self) { idx in
                                Text(presets[idx].name).tag(idx)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                        .disabled(isRendering)
                    }

                    // Custom Width/Height (only editable if "Custom" preset is selected)
                    if presetIndex == presets.count - 1 {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Width").font(.system(size: 9)).foregroundColor(.secondary)
                                TextField("1920", value: $customWidth, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    .frame(width: 80)
                                    .disabled(isRendering)
                            }
                            
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Height").font(.system(size: 9)).foregroundColor(.secondary)
                                TextField("1080", value: $customHeight, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    .frame(width: 80)
                                    .disabled(isRendering)
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .padding(12)
                .background(Color(white: 0.16))
                .cornerRadius(6)

                Spacer()

                // Bottom Buttons
                HStack(spacing: 12) {
                    if isRendering {
                        Button(action: cancelRender) {
                            HStack {
                                Image(systemName: "stop.fill")
                                Text("Cancel")
                            }
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity)
                        }
                        .controlSize(.large)
                    } else {
                        Button(action: startRender) {
                            HStack {
                                Image(systemName: "play.fill")
                                Text("Render Sequence")
                            }
                            .bold()
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(outputFolder.isEmpty)
                        
                        Button("Close") {
                            isPresented = false
                        }
                        .controlSize(.large)
                    }
                }
            }
            .frame(width: 320)

            Divider()

            // Right Column: Monitor Preview & Detailed Stats
            VStack(spacing: 16) {
                // Monitor Container
                VStack(spacing: 0) {
                    // Title Bar / Tally Light
                    HStack {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(isRendering ? Color.red : Color.gray)
                                .frame(width: 8, height: 8)
                                .shadow(color: isRendering ? .red : .clear, radius: 4)
                            Text(isRendering ? "REC" : "STBY")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(isRendering ? .red : .secondary)
                        }
                        Spacer()
                        Text("\(exportWidth) x \(exportHeight)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.08))

                    // Image Display area
                    ZStack {
                        Color(white: 0.05)
                        
                        if let img = lastRenderedImage {
                            Image(nsImage: img)
                                .resizable()
                                .scaledToFit()
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "camera.viewfinder")
                                    .font(.system(size: 32))
                                    .foregroundColor(Color(white: 0.3))
                                Text("No Active Render Frame")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(white: 0.4))
                            }
                        }
                    }
                    .aspectRatio(16/9, contentMode: .fit)
                    .cornerRadius(2)
                    .padding(8)
                    .background(Color(white: 0.12))
                }
                .cornerRadius(6)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.2), lineWidth: 1))

                // Progress Bar & Info
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(statusMessage)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Spacer()
                        if isRendering {
                            Text(String(format: "%.1f%%", progress * 100.0))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                    }

                    // Custom Sleek Progress Bar
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color(white: 0.18))
                            
                            RoundedRectangle(cornerRadius: 3)
                                .fill(LinearGradient(
                                    gradient: Gradient(colors: [Color.blue, Color.purple]),
                                    startPoint: .leading, endPoint: .trailing
                                ))
                                .frame(width: geo.size.width * CGFloat(progress))
                        }
                    }
                    .frame(height: 6)

                    // Stats Grid
                    if isRendering || progress > 0 {
                        HStack(spacing: 24) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("ELAPSED")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.secondary)
                                Text(formatTime(elapsedSeconds))
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("REMAINING")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.secondary)
                                Text(formatTime(remainingSeconds))
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text("SPEED")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.secondary)
                                Text(String(format: "%.2f fps", framesPerSecond))
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                            }
                        }
                        .padding(.top, 4)
                        .transition(.opacity)
                    }
                }
                .padding(12)
                .background(Color(white: 0.16))
                .cornerRadius(6)

                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
        .padding(20)
        .frame(width: 720, height: 460)
        .background(Color(white: 0.10))
        .preferredColorScheme(.dark)
        .onAppear {
            // Set defaults from scene properties
            self.fpsSelection = scene.fps
            self.endFrame = Int(scene.duration * scene.fps)
            if self.outputFolder.isEmpty {
                self.outputFolder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? ""
            }
        }
    }

    // Helper functions
    private func selectFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.title = "Select Output Folder"
        
        if !outputFolder.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: outputFolder)
        } else {
            panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        }
        
        if panel.runModal() == .OK {
            self.outputFolder = panel.url?.path ?? ""
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        if seconds.isNaN || seconds.isInfinite || seconds <= 0 { return "00:00:00" }
        let total = Int(seconds)
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        return String(format: "%02d:%02d:%02d", hrs, mins, secs)
    }

    private func startRender() {
        let start = startFrame
        let end = endFrame
        let fps = fpsSelection
        let width = exportWidth
        let height = exportHeight
        let path = outputFolder

        guard start <= end else {
            statusMessage = "Error: Start frame must be <= End frame."
            return
        }

        guard !path.isEmpty else {
            statusMessage = "Error: Please select an output folder."
            return
        }

        isRendering = true
        progress = 0.0
        currentFrame = start
        statusMessage = "Initializing..."
        lastRenderedImage = nil
        elapsedSeconds = 0.0
        remainingSeconds = 0.0
        framesPerSecond = 0.0

        let totalFramesCount = end - start + 1

        activeTask = Task.detached(priority: .userInitiated) {
            let renderStartTime = Date()
            
            for frame in start...end {
                if Task.isCancelled { break }

                let time = Double(frame) / fps
                
                await MainActor.run {
                    self.currentFrame = frame
                    self.statusMessage = "Rendering frame \(frame) of \(end)..."
                }

                // Render offscreen image and convert to PNG data on MainActor to avoid non-Sendable warnings
                let pngData = await MainActor.run { () -> Data? in
                    scene.evaluateScene(at: time)
                    scene.currentTime = time // Synchronize playhead for visual feedback in active renderer
                    
                    guard let img = scene.activeRenderer?.renderFrameToImage(at: time, size: CGSize(width: width, height: height)) else {
                        return nil
                    }
                    
                    self.lastRenderedImage = img
                    
                    if let tiffData = img.tiffRepresentation,
                       let bitmap = NSBitmapImageRep(data: tiffData) {
                        return bitmap.representation(using: .png, properties: [:])
                    }
                    return nil
                }

                guard !Task.isCancelled else { break }

                // Save PNG image on background thread
                if let data = pngData {
                    let folderURL = URL(fileURLWithPath: path)
                    let filename = String(format: "frame_%04d.png", frame)
                    let fileURL = folderURL.appendingPathComponent(filename)
                    
                    do {
                        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true, attributes: nil)
                        try data.write(to: fileURL)
                    } catch {
                        print("Error writing frame \(frame) to disk: \(error)")
                    }
                } else {
                    print("Warning: rendered image/data was nil at frame \(frame) (time: \(time))")
                }

                // Stats calculation
                let now = Date()
                let elapsed = now.timeIntervalSince(renderStartTime)
                let completedCount = frame - start + 1
                let currentProgress = Double(completedCount) / Double(totalFramesCount)
                
                let secPerFrame = elapsed / Double(completedCount)
                let remaining = Double(totalFramesCount - completedCount) * secPerFrame
                let fpsSpeed = 1.0 / secPerFrame

                await MainActor.run {
                    self.progress = currentProgress
                    self.elapsedSeconds = elapsed
                    self.remainingSeconds = remaining
                    self.framesPerSecond = fpsSpeed
                }
            }

            await MainActor.run {
                self.isRendering = false
                self.activeTask = nil
                if Task.isCancelled {
                    self.statusMessage = "Render Cancelled"
                } else {
                    self.statusMessage = "Render Complete! Exported \(totalFramesCount) frames."
                    self.progress = 1.0
                }
            }
        }
    }

    private func cancelRender() {
        activeTask?.cancel()
        activeTask = nil
        isRendering = false
        statusMessage = "Render Cancelled"
    }
}
