import Foundation
import Metal
import MetalKit
import simd
import UniformTypeIdentifiers

struct Uniforms {
    var model: float4x4
    var view: float4x4
    var projection: float4x4
    // float3x3 in MSL aligns each column to 16 bytes -> we pad each column.
    var normalMatrix: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var baseColor: SIMD3<Float>
    var opacity: Float
    var cameraPos: SIMD3<Float>
    var isLight: Float
    var metallic: Float
    var roughness: Float
    var _pad2: Float
    var _pad3: Float
}

struct GPULight {
    var type: Int32
    var intensity: Float
    var _pad0: SIMD2<Float> = .zero
    var color: SIMD4<Float>
    var position: SIMD4<Float>
}

struct PostUniforms {
    var vignetteIntensity: Float
    var bloomIntensity: Float
    var bloomThreshold: Float
    var postProcessEnabled: Float
    var saturation: Float
    var contrast: Float
    var brightness: Float
    var hasLut: Float
    var lift: SIMD4<Float>
    var gamma: SIMD4<Float>
    var gain: SIMD4<Float>
    var overlayMode: Int32
    var showSafeFrame: Float
    var viewportWidth: Float
    var viewportHeight: Float
}

final class Renderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private let blendPipelineState: MTLRenderPipelineState
    private let linePipelineState: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let depthWriteDisabledState: MTLDepthStencilState
    private let meshRegistry: MeshRegistry
    private let gridMesh: GridMesh

    // Milestone 5 Post-processing states
    private var postPipelineState: MTLRenderPipelineState!
    private var bloomThresholdPipelineState: MTLRenderPipelineState!
    private var bloomBlurHPipelineState: MTLRenderPipelineState!
    private var bloomBlurVPipelineState: MTLRenderPipelineState!

    private var hdrColorTexture: MTLTexture?
    private var hdrDepthTexture: MTLTexture?
    private var bloomThresholdTexture: MTLTexture?
    private var bloomBlurTempTexture: MTLTexture?
    private var bloomBlurFinalTexture: MTLTexture?

    private var lutTexture: MTLTexture?
    private var lastLutName: String = ""
    
    private var dummyLutTexture: MTLTexture?
    private var dummyBloomTexture: MTLTexture?

    weak var scene: KScene?

    private var startTime: CFTimeInterval = CACurrentMediaTime()
    private var lastFrameTime: CFTimeInterval = 0.0
    var autoRotate: Bool = true
    var showGrid: Bool = true
    private var viewportSize: CGSize = .zero

    init?(mtkView: MTKView, scene: KScene) {
        guard let device = mtkView.device ?? MTLCreateSystemDefaultDevice() else {
            print("Metal is not supported on this device")
            return nil
        }
        mtkView.device = device
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.depthStencilPixelFormat = .depth32Float
        mtkView.sampleCount = 1
        mtkView.clearColor = MTLClearColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1.0)

        guard let queue = device.makeCommandQueue() else {
            print("Failed to create command queue")
            return nil
        }
        self.device = device
        self.commandQueue = queue
        self.scene = scene

        // Build library from embedded source
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: Shaders.source, options: nil)
        } catch {
            print("Shader compile error: \(error)")
            return nil
        }
        guard let vfn = library.makeFunction(name: "vertex_main"),
              let ffn = library.makeFunction(name: "fragment_main") else {
            print("Missing shader functions")
            return nil
        }

        // Vertex descriptor matching Vertex struct
        let vd = MTLVertexDescriptor()
        vd.attributes[0].format = .float3
        vd.attributes[0].offset = 0
        vd.attributes[0].bufferIndex = 0
        vd.attributes[1].format = .float3
        vd.attributes[1].offset = MemoryLayout<SIMD3<Float>>.stride
        vd.attributes[1].bufferIndex = 0
        vd.layouts[0].stride = MemoryLayout<Vertex>.stride

        let pd = MTLRenderPipelineDescriptor()
        pd.vertexFunction = vfn
        pd.fragmentFunction = ffn
        pd.vertexDescriptor = vd
        pd.colorAttachments[0].pixelFormat = .rgba16Float
        pd.depthAttachmentPixelFormat = mtkView.depthStencilPixelFormat

        do {
            self.pipelineState = try device.makeRenderPipelineState(descriptor: pd)
        } catch {
            print("Pipeline creation failed: \(error)")
            return nil
        }

        // Enable alpha blending for transparent/X-ray rendering
        pd.colorAttachments[0].isBlendingEnabled = true
        pd.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        pd.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        pd.colorAttachments[0].sourceAlphaBlendFactor = .one
        pd.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        
        do {
            self.blendPipelineState = try device.makeRenderPipelineState(descriptor: pd)
        } catch {
            print("Blend pipeline creation failed: \(error)")
            return nil
        }

        // --- Line pipeline (grid + axes) ---
        let lineLibrary: MTLLibrary
        do {
            lineLibrary = try device.makeLibrary(source: Shaders.lineSource, options: nil)
        } catch {
            print("Line shader compile error: \(error)")
            return nil
        }
        guard let lvfn = lineLibrary.makeFunction(name: "line_vertex"),
              let lffn = lineLibrary.makeFunction(name: "line_fragment") else {
            print("Missing line shader functions")
            return nil
        }

        let lvd = MTLVertexDescriptor()
        lvd.attributes[0].format = .float3
        lvd.attributes[0].offset = 0
        lvd.attributes[0].bufferIndex = 0
        lvd.attributes[1].format = .float3
        lvd.attributes[1].offset = MemoryLayout<SIMD3<Float>>.stride
        lvd.attributes[1].bufferIndex = 0
        lvd.layouts[0].stride = MemoryLayout<LineVertex>.stride

        let lpd = MTLRenderPipelineDescriptor()
        lpd.vertexFunction = lvfn
        lpd.fragmentFunction = lffn
        lpd.vertexDescriptor = lvd
        lpd.colorAttachments[0].pixelFormat = .rgba16Float
        lpd.depthAttachmentPixelFormat = mtkView.depthStencilPixelFormat

        do {
            self.linePipelineState = try device.makeRenderPipelineState(descriptor: lpd)
        } catch {
            print("Line pipeline creation failed: \(error)")
            return nil
        }

        let dd = MTLDepthStencilDescriptor()
        dd.depthCompareFunction = .less
        dd.isDepthWriteEnabled = true
        guard let ds = device.makeDepthStencilState(descriptor: dd) else {
            return nil
        }
        self.depthState = ds

        dd.isDepthWriteEnabled = false
        guard let dwd = device.makeDepthStencilState(descriptor: dd) else {
            return nil
        }
        self.depthWriteDisabledState = dwd

        // --- Compile post-processing pipelines ---
        guard let postVfn = library.makeFunction(name: "post_vertex"),
              let postFfn = library.makeFunction(name: "post_fragment"),
              let thresholdFfn = library.makeFunction(name: "bloom_threshold"),
              let blurHFfn = library.makeFunction(name: "bloom_blur_h"),
              let blurVFfn = library.makeFunction(name: "bloom_blur_v") else {
            print("Missing post-process shader functions")
            return nil
        }

        let postPd = MTLRenderPipelineDescriptor()
        postPd.vertexFunction = postVfn
        postPd.fragmentFunction = postFfn
        postPd.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat
        do {
            self.postPipelineState = try device.makeRenderPipelineState(descriptor: postPd)
        } catch {
            print("Post pipeline compilation failed: \(error)")
            return nil
        }

        let thresholdPd = MTLRenderPipelineDescriptor()
        thresholdPd.vertexFunction = postVfn
        thresholdPd.fragmentFunction = thresholdFfn
        thresholdPd.colorAttachments[0].pixelFormat = .rgba16Float
        do {
            self.bloomThresholdPipelineState = try device.makeRenderPipelineState(descriptor: thresholdPd)
        } catch {
            print("Bloom threshold pipeline failed: \(error)")
            return nil
        }

        let blurHPd = MTLRenderPipelineDescriptor()
        blurHPd.vertexFunction = postVfn
        blurHPd.fragmentFunction = blurHFfn
        blurHPd.colorAttachments[0].pixelFormat = .rgba16Float
        do {
            self.bloomBlurHPipelineState = try device.makeRenderPipelineState(descriptor: blurHPd)
        } catch {
            print("Bloom blur H pipeline failed: \(error)")
            return nil
        }

        let blurVPd = MTLRenderPipelineDescriptor()
        blurVPd.vertexFunction = postVfn
        blurVPd.fragmentFunction = blurVFfn
        blurVPd.colorAttachments[0].pixelFormat = .rgba16Float
        do {
            self.bloomBlurVPipelineState = try device.makeRenderPipelineState(descriptor: blurVPd)
        } catch {
            print("Bloom blur V pipeline failed: \(error)")
            return nil
        }

        // --- Create dummy textures for safety ---
        let dummyDesc = MTLTextureDescriptor()
        dummyDesc.textureType = .type3D
        dummyDesc.pixelFormat = .rgba32Float
        dummyDesc.width = 1
        dummyDesc.height = 1
        dummyDesc.depth = 1
        dummyDesc.usage = .shaderRead
        dummyDesc.storageMode = .shared
        if let dummyTex = device.makeTexture(descriptor: dummyDesc) {
            let pixel: [Float] = [0.0, 0.0, 0.0, 1.0]
            pixel.withUnsafeBytes { ptr in
                dummyTex.replace(
                    region: MTLRegionMake3D(0, 0, 0, 1, 1, 1),
                    mipmapLevel: 0,
                    slice: 0,
                    withBytes: ptr.baseAddress!,
                    bytesPerRow: 16,
                    bytesPerImage: 16
                )

            }
            self.dummyLutTexture = dummyTex
        }

        let dummy2DDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 1, height: 1, mipmapped: false)
        dummy2DDesc.usage = .shaderRead
        dummy2DDesc.storageMode = .shared
        if let dummyBloom = device.makeTexture(descriptor: dummy2DDesc) {
            let pixel: [Float] = [0.0, 0.0, 0.0, 1.0]
            pixel.withUnsafeBytes { ptr in
                dummyBloom.replace(
                    region: MTLRegionMake2D(0, 0, 1, 1),
                    mipmapLevel: 0,
                    withBytes: ptr.baseAddress!,
                    bytesPerRow: 16
                )
            }
            self.dummyBloomTexture = dummyBloom
        }

        self.meshRegistry = MeshRegistry(device: device)
        self.gridMesh = GridMesh(device: device)

        super.init()
        
        scene.activeRenderer = self
        NotificationCenter.default.addObserver(self, selector: #selector(handleExportNotification), name: .init("ExportViewportFrame"), object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }


    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        viewportSize = size
        recreateIntermediateTextures(width: Int(size.width), height: Int(size.height))
    }

    private func recreateIntermediateTextures(width: Int, height: Int) {
        guard width > 0, height > 0 else { return }
        print("[Renderer] Recreating intermediate offscreen textures to size: \(width)x\(height)")

        
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .private
        hdrColorTexture = device.makeTexture(descriptor: colorDesc)
        
        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        depthDesc.usage = .renderTarget
        depthDesc.storageMode = .private
        hdrDepthTexture = device.makeTexture(descriptor: depthDesc)
        
        // Bloom textures are 1/4 size
        let bloomWidth = max(1, width / 4)
        let bloomHeight = max(1, height / 4)
        
        let bloomDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: bloomWidth, height: bloomHeight, mipmapped: false)
        bloomDesc.usage = [.renderTarget, .shaderRead]
        bloomDesc.storageMode = .private
        
        bloomThresholdTexture = device.makeTexture(descriptor: bloomDesc)
        bloomBlurTempTexture = device.makeTexture(descriptor: bloomDesc)
        bloomBlurFinalTexture = device.makeTexture(descriptor: bloomDesc)
    }

    private func updateLUTTextureIfNeeded(scene: KScene) {
        if scene.lutName != lastLutName {
            lastLutName = scene.lutName
            if scene.lutDataSize > 0 && !scene.lutPixels.isEmpty {
                let size = scene.lutDataSize
                let desc = MTLTextureDescriptor()
                desc.textureType = .type3D
                desc.pixelFormat = .rgba32Float
                desc.width = size
                desc.height = size
                desc.depth = size
                desc.usage = .shaderRead
                desc.storageMode = .shared
                
                guard let texture = device.makeTexture(descriptor: desc) else {
                    print("Failed to create 3D LUT texture")
                    lutTexture = nil
                    return
                }
                
                let bytesPerPixel = 16 // RGBA32Float is 4 floats = 16 bytes
                let bytesPerRow = size * bytesPerPixel
                let bytesPerImage = size * bytesPerRow
                
                scene.lutPixels.withUnsafeBytes { ptr in
                    guard let baseAddress = ptr.baseAddress else { return }
                    texture.replace(
                        region: MTLRegionMake3D(0, 0, 0, size, size, size),
                        mipmapLevel: 0,
                        slice: 0,
                        withBytes: baseAddress,
                        bytesPerRow: bytesPerRow,
                        bytesPerImage: bytesPerImage
                    )

                }
                lutTexture = texture
            } else {
                lutTexture = nil
            }
        }
    }

    private func makePostUniforms(scene: KScene) -> PostUniforms {
        PostUniforms(
            vignetteIntensity: scene.vignetteIntensity,
            bloomIntensity: scene.bloomEnabled ? scene.bloomIntensity : 0.0,
            bloomThreshold: scene.bloomThreshold,
            postProcessEnabled: scene.postProcessEnabled ? 1.0 : 0.0,
            saturation: scene.saturation,
            contrast: scene.contrast,
            brightness: scene.brightness,
            hasLut: (scene.postProcessEnabled && lutTexture != nil) ? 1.0 : 0.0,
            lift: SIMD4<Float>(scene.lift, 0),
            gamma: SIMD4<Float>(scene.gamma, 1.0),
            gain: SIMD4<Float>(scene.gain, 1.0),
            overlayMode: Int32(scene.aspectOverlay),
            showSafeFrame: scene.showSafeFrame ? 1.0 : 0.0,
            viewportWidth: Float(viewportSize.width),
            viewportHeight: Float(viewportSize.height)
        )
    }

    func draw(in view: MTKView) {
        guard let scene = scene,
              let drawable = view.currentDrawable,
              let rpd = view.currentRenderPassDescriptor else { return }

        // 1) Update LUT if needed
        updateLUTTextureIfNeeded(scene: scene)
        
        // 2) Recreate intermediate textures if needed
        if hdrColorTexture == nil ||
           hdrColorTexture?.width != Int(view.drawableSize.width) ||
           hdrColorTexture?.height != Int(view.drawableSize.height) {
            viewportSize = view.drawableSize
            recreateIntermediateTextures(width: Int(viewportSize.width), height: Int(viewportSize.height))
        }

        
        guard let hdrColor = hdrColorTexture, let hdrDepth = hdrDepthTexture else { return }

        // Time evaluation
        let now = CACurrentMediaTime()
        let deltaTime = lastFrameTime == 0.0 ? 0.0 : (now - lastFrameTime)
        lastFrameTime = now

        if scene.isPlaying {
            scene.currentTime += deltaTime
            if scene.currentTime >= scene.duration {
                if scene.loopEnabled {
                    scene.currentTime = fmod(scene.currentTime, scene.duration)
                } else {
                    scene.currentTime = scene.duration
                    scene.isPlaying = false
                }
            }
        }
        
        scene.evaluateScene(at: scene.currentTime)

        // 3) Pass 1: Draw 3D scene offscreen into hdrColorTexture
        let sceneRenderPass = MTLRenderPassDescriptor()
        sceneRenderPass.colorAttachments[0].texture = hdrColor
        sceneRenderPass.colorAttachments[0].loadAction = .clear
        sceneRenderPass.colorAttachments[0].storeAction = .store
        let cc = scene.clearColor
        sceneRenderPass.colorAttachments[0].clearColor = MTLClearColor(red: Double(cc.x), green: Double(cc.y), blue: Double(cc.z), alpha: Double(cc.w))
        
        sceneRenderPass.depthAttachment.texture = hdrDepth
        sceneRenderPass.depthAttachment.loadAction = .clear
        sceneRenderPass.depthAttachment.storeAction = .store
        sceneRenderPass.depthAttachment.clearDepth = 1.0

        guard let cmd = commandQueue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: sceneRenderPass) else { return }

        let aspect = Float(max(viewportSize.width, 1) / max(viewportSize.height, 1))
        let proj = scene.camera.projectionMatrix(aspect: aspect)
        let viewM = scene.camera.viewMatrix()
        let camPos = scene.camera.position
        let viewProj = proj * viewM

        encode3DScene(enc: enc, scene: scene, aspect: aspect, viewM: viewM, proj: proj, viewProj: viewProj, camPos: camPos, t: Float(CACurrentMediaTime() - startTime))
        
        enc.endEncoding()

        // 4) Pass 2 & 3: Bloom (Threshold & separable blurs)
        var postUniforms = makePostUniforms(scene: scene)
        
        if scene.postProcessEnabled && scene.bloomEnabled && scene.bloomIntensity > 0 {
            // Bloom threshold pass
            let thresholdRP = MTLRenderPassDescriptor()
            thresholdRP.colorAttachments[0].texture = bloomThresholdTexture
            thresholdRP.colorAttachments[0].loadAction = .clear
            thresholdRP.colorAttachments[0].storeAction = .store
            thresholdRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let thresholdEnc = cmd.makeRenderCommandEncoder(descriptor: thresholdRP) {
                thresholdEnc.setRenderPipelineState(bloomThresholdPipelineState)
                thresholdEnc.setFragmentTexture(hdrColor, index: 0)
                thresholdEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                thresholdEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                thresholdEnc.endEncoding()
            }
            
            // Bloom blur horizontal pass
            let blurHRP = MTLRenderPassDescriptor()
            blurHRP.colorAttachments[0].texture = bloomBlurTempTexture
            blurHRP.colorAttachments[0].loadAction = .clear
            blurHRP.colorAttachments[0].storeAction = .store
            blurHRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let blurHEnc = cmd.makeRenderCommandEncoder(descriptor: blurHRP) {
                blurHEnc.setRenderPipelineState(bloomBlurHPipelineState)
                blurHEnc.setFragmentTexture(bloomThresholdTexture, index: 0)
                blurHEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                blurHEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                blurHEnc.endEncoding()
            }
            
            // Bloom blur vertical pass
            let blurVRP = MTLRenderPassDescriptor()
            blurVRP.colorAttachments[0].texture = bloomBlurFinalTexture
            blurVRP.colorAttachments[0].loadAction = .clear
            blurVRP.colorAttachments[0].storeAction = .store
            blurVRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let blurVEnc = cmd.makeRenderCommandEncoder(descriptor: blurVRP) {
                blurVEnc.setRenderPipelineState(bloomBlurVPipelineState)
                blurVEnc.setFragmentTexture(bloomBlurTempTexture, index: 0)
                blurVEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                blurVEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                blurVEnc.endEncoding()
            }
        }

        // 5) Pass 4: Final composite post-processing and overlay pass to screen (into drawable)
        guard let finalEnc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }
        
        finalEnc.setRenderPipelineState(postPipelineState)
        finalEnc.setFragmentTexture(hdrColor, index: 0)
        
        let bloomTex = (scene.postProcessEnabled && scene.bloomEnabled && scene.bloomIntensity > 0) ? (bloomBlurFinalTexture ?? dummyBloomTexture) : dummyBloomTexture
        finalEnc.setFragmentTexture(bloomTex, index: 1)
        
        let activeLutTex = (scene.postProcessEnabled && lutTexture != nil) ? lutTexture : dummyLutTexture
        finalEnc.setFragmentTexture(activeLutTex, index: 2)
        
        finalEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
        finalEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        finalEnc.endEncoding()

        cmd.present(drawable)
        cmd.commit()
    }

    private lazy var noDepthState: MTLDepthStencilState = {
        let dd = MTLDepthStencilDescriptor()
        dd.depthCompareFunction = .always
        dd.isDepthWriteEnabled = false
        return device.makeDepthStencilState(descriptor: dd)!
    }()

    private func drawSelectionBoxes(enc: MTLRenderCommandEncoder,
                                    scene: KScene,
                                    viewProj: float4x4) {
        let selected = scene.entities.filter { scene.selectedEntityIDs.contains($0.id) }
        guard !selected.isEmpty else { return }

        let primaryColor = SIMD3<Float>(1.00, 0.55, 0.10)   // bright orange
        let secondaryColor = SIMD3<Float>(0.95, 0.78, 0.30) // muted gold

        var verts: [LineVertex] = []
        verts.reserveCapacity(selected.count * 24)

        for entity in selected {
            let isPrimary = (entity.id == scene.primarySelectionID)
            let color = isPrimary ? primaryColor : secondaryColor
            
            let bounds: AABB
            switch entity.meshKind {
            case .custom(let assetID, _):
                if let asset = scene.assets[assetID], let bMin = asset.boundsMin, let bMax = asset.boundsMax {
                    bounds = AABB(min: bMin, max: bMax)
                } else {
                    bounds = entity.meshKind.localBounds
                }
            default:
                bounds = entity.meshKind.localBounds
            }
            
            let model = scene.worldMatrix(for: entity)
            let corners = bounds.corners.map { c -> SIMD3<Float> in
                let h = model * SIMD4<Float>(c, 1)
                return SIMD3<Float>(h.x, h.y, h.z)
            }
            for (a, b) in AABB.edgeIndices {
                verts.append(LineVertex(position: corners[a], color: color))
                verts.append(LineVertex(position: corners[b], color: color))
            }
        }

        let byteCount = MemoryLayout<LineVertex>.stride * verts.count
        guard let buffer = device.makeBuffer(bytes: verts, length: byteCount, options: [.storageModeShared]) else {
            return
        }

        enc.setRenderPipelineState(linePipelineState)
        enc.setDepthStencilState(noDepthState)
        enc.setCullMode(.none)
        var vp = viewProj
        enc.setVertexBuffer(buffer, offset: 0, index: 0)
        enc.setVertexBytes(&vp, length: MemoryLayout<float4x4>.stride, index: 1)
        enc.drawPrimitives(type: .line, vertexStart: 0, vertexCount: verts.count)
    }

    @objc private func handleExportNotification() {
        guard let scene = scene,
              let hdrColor = hdrColorTexture,
              let dummyBloom = dummyBloomTexture,
              let dummyLut = dummyLutTexture else {
            print("[Renderer] Cannot export: scene or textures not ready")
            return
        }
        
        let width = Int(viewportSize.width)
        let height = Int(viewportSize.height)
        guard width > 0, height > 0 else { return }
        
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        
        guard let exportTexture = device.makeTexture(descriptor: desc) else {
            print("[Renderer] Failed to create export texture")
            return
        }
        
        let exportRP = MTLRenderPassDescriptor()
        exportRP.colorAttachments[0].texture = exportTexture
        exportRP.colorAttachments[0].loadAction = .clear
        exportRP.colorAttachments[0].storeAction = .store
        exportRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        
        guard let cmd = commandQueue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: exportRP) else { return }
        
        enc.setRenderPipelineState(postPipelineState)
        enc.setFragmentTexture(hdrColor, index: 0)
        
        let bloomTex = (scene.postProcessEnabled && scene.bloomEnabled && scene.bloomIntensity > 0) ? (bloomBlurFinalTexture ?? dummyBloom) : dummyBloom
        enc.setFragmentTexture(bloomTex, index: 1)
        
        let activeLutTex = (scene.postProcessEnabled && lutTexture != nil) ? lutTexture : dummyLut
        enc.setFragmentTexture(activeLutTex, index: 2)
        
        var postUniforms = makePostUniforms(scene: scene)
        enc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        
        cmd.commit()
        cmd.waitUntilCompleted()
        
        let rowBytes = width * 4
        let totalBytes = rowBytes * height
        var data = Data(count: totalBytes)
        data.withUnsafeMutableBytes { ptr in
            exportTexture.getBytes(
                ptr.baseAddress!,
                bytesPerRow: rowBytes,
                from: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0
            )
        }
        
        guard let provider = CGDataProvider(data: data as CFData) else { return }
        guard let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: rowBytes,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ) else { return }
        
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        
        DispatchQueue.main.async {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "render_export.png"
            panel.canCreateDirectories = true
            
            if panel.runModal() == .OK, let url = panel.url {
                if let pngData = nsImage.pngData {
                    do {
                        try pngData.write(to: url)
                        print("[Renderer] Saved render export to: \(url.path)")
                    } catch {
                        print("[Renderer] Failed to save render export: \(error)")
                    }
                }
            }
        }
    }

    private func encode3DScene(
        enc: MTLRenderCommandEncoder,
        scene: KScene,
        aspect: Float,
        viewM: float4x4,
        proj: float4x4,
        viewProj: float4x4,
        camPos: SIMD3<Float>,
        t: Float
    ) {
        if showGrid {
            enc.setRenderPipelineState(linePipelineState)
            enc.setDepthStencilState(depthState)
            enc.setCullMode(.none)
            var lineUniforms = viewProj
            enc.setVertexBuffer(gridMesh.vertexBuffer, offset: 0, index: 0)
            enc.setVertexBytes(&lineUniforms, length: MemoryLayout<float4x4>.stride, index: 1)
            enc.drawPrimitives(type: .line, vertexStart: 0, vertexCount: gridMesh.vertexCount)
        }

        let isXRay = scene.isXRay
        let isWireframe = scene.isWireframe

        if isXRay {
            enc.setRenderPipelineState(blendPipelineState)
            enc.setDepthStencilState(depthWriteDisabledState)
        } else {
            enc.setRenderPipelineState(pipelineState)
            enc.setDepthStencilState(depthState)
        }

        if isWireframe {
            enc.setTriangleFillMode(.lines)
        } else {
            enc.setTriangleFillMode(.fill)
        }

        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)

        let lightEntities = scene.entities.filter { $0.light != nil && scene.isEntityEffectivelyVisible($0) }
        var gpuLights: [GPULight] = []
        
        for entity in lightEntities {
            guard let light = entity.light, gpuLights.count < 8 else { continue }
            
            let posOrDir: SIMD4<Float>
            let worldM = scene.worldMatrix(for: entity)
            if light.type == .directional {
                let forwardCol = worldM.columns.2
                let forward = simd_normalize(SIMD3<Float>(forwardCol.x, forwardCol.y, forwardCol.z))
                posOrDir = SIMD4<Float>(forward.x, forward.y, forward.z, 0.0)
            } else {
                let pos = SIMD3<Float>(worldM.columns.3.x, worldM.columns.3.y, worldM.columns.3.z)
                posOrDir = SIMD4<Float>(pos.x, pos.y, pos.z, 1.0)
            }
            
            gpuLights.append(GPULight(
                type: light.type == .directional ? 0 : 1,
                intensity: light.intensity,
                _pad0: .zero,
                color: SIMD4<Float>(light.color, 1.0),
                position: posOrDir
            ))
        }
        
        var lightCount = Int32(gpuLights.count)
        while gpuLights.count < 8 {
            gpuLights.append(GPULight(type: 0, intensity: 0, _pad0: .zero, color: .zero, position: .zero))
        }

        enc.setFragmentBytes(&gpuLights, length: MemoryLayout<GPULight>.stride * 8, index: 2)
        enc.setFragmentBytes(&lightCount, length: MemoryLayout<Int32>.stride, index: 3)

        let planes = scene.camera.frustumPlanes(aspect: aspect)

        for entity in scene.entities {
            if entity.isGroup { continue }
            guard scene.isEntityEffectivelyVisible(entity) else { continue }
            
            var modelMatrix = scene.worldMatrix(for: entity)
            if autoRotate {
                let spin = MathUtil.rotationY(t * 0.6) * MathUtil.rotationX(t * 0.3)
                modelMatrix = modelMatrix * spin
            }

            let worldCenter = SIMD3<Float>(modelMatrix.columns.3.x, modelMatrix.columns.3.y, modelMatrix.columns.3.z)
            let scaleX = simd_length(SIMD3<Float>(modelMatrix.columns.0.x, modelMatrix.columns.0.y, modelMatrix.columns.0.z))
            let scaleY = simd_length(SIMD3<Float>(modelMatrix.columns.1.x, modelMatrix.columns.1.y, modelMatrix.columns.1.z))
            let scaleZ = simd_length(SIMD3<Float>(modelMatrix.columns.2.x, modelMatrix.columns.2.y, modelMatrix.columns.2.z))
            let maxScale = max(scaleX, max(scaleY, scaleZ))
            
            let localRadius: Float
            switch entity.meshKind {
            case .custom(let assetID, _):
                if let asset = scene.assets[assetID], let bMin = asset.boundsMin, let bMax = asset.boundsMax {
                    localRadius = simd_length(bMax - bMin) * 0.5
                } else {
                    localRadius = 1.0
                }
            default:
                localRadius = 1.0
            }
            let worldRadius = localRadius * maxScale
            
            if entity.light == nil && !scene.camera.intersectsFrustum(planes: planes, center: worldCenter, radius: worldRadius) {
                continue
            }

            let nm3 = float3x3(
                SIMD3<Float>(modelMatrix.columns.0.x, modelMatrix.columns.0.y, modelMatrix.columns.0.z),
                SIMD3<Float>(modelMatrix.columns.1.x, modelMatrix.columns.1.y, modelMatrix.columns.1.z),
                SIMD3<Float>(modelMatrix.columns.2.x, modelMatrix.columns.2.y, modelMatrix.columns.2.z)
            )
            let nm = nm3.inverse.transpose

            var u = Uniforms(
                model: modelMatrix,
                view: viewM,
                projection: proj,
                normalMatrix: (
                    SIMD4<Float>(nm.columns.0, 0),
                    SIMD4<Float>(nm.columns.1, 0),
                    SIMD4<Float>(nm.columns.2, 0)
                ),
                baseColor: entity.color,
                opacity: isXRay ? 0.40 : 1.0,
                cameraPos: camPos,
                isLight: entity.light != nil ? 1.0 : 0.0,
                metallic: entity.metallic,
                roughness: entity.roughness,
                _pad2: 0,
                _pad3: 0
            )

            let mesh = meshRegistry.mesh(for: entity.meshKind, scene: scene)
            enc.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
            enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
            enc.drawIndexedPrimitives(
                type: .triangle,
                indexCount: mesh.indexCount,
                indexType: .uint16,
                indexBuffer: mesh.indexBuffer,
                indexBufferOffset: 0
            )
        }

        drawSelectionBoxes(enc: enc, scene: scene, viewProj: viewProj)
    }

    func renderFrameToImage(at time: Double, size: CGSize) -> NSImage? {
        recreateIntermediateTextures(width: Int(size.width), height: Int(size.height))
        
        guard let scene = scene,
              let hdrColor = hdrColorTexture,
              let hdrDepth = hdrDepthTexture,
              let dummyBloom = dummyBloomTexture,
              let dummyLut = dummyLutTexture else { return nil }
              
        updateLUTTextureIfNeeded(scene: scene)
        
        let aspect = Float(size.width / size.height)
        let proj = scene.camera.projectionMatrix(aspect: aspect)
        let viewM = scene.camera.viewMatrix()
        let camPos = scene.camera.position
        let viewProj = proj * viewM
        
        let sceneRP = MTLRenderPassDescriptor()
        sceneRP.colorAttachments[0].texture = hdrColor
        sceneRP.colorAttachments[0].loadAction = .clear
        sceneRP.colorAttachments[0].storeAction = .store
        let cc = scene.clearColor
        sceneRP.colorAttachments[0].clearColor = MTLClearColor(red: Double(cc.x), green: Double(cc.y), blue: Double(cc.z), alpha: Double(cc.w))
        sceneRP.depthAttachment.texture = hdrDepth
        sceneRP.depthAttachment.loadAction = .clear
        sceneRP.depthAttachment.storeAction = .store
        sceneRP.depthAttachment.clearDepth = 1.0
        
        guard let cmd = commandQueue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: sceneRP) else { return nil }
              
        encode3DScene(enc: enc, scene: scene, aspect: aspect, viewM: viewM, proj: proj, viewProj: viewProj, camPos: camPos, t: Float(time))
        enc.endEncoding()
        
        var postUniforms = makePostUniforms(scene: scene)
        postUniforms.viewportWidth = Float(size.width)
        postUniforms.viewportHeight = Float(size.height)
        
        if scene.postProcessEnabled && scene.bloomEnabled && scene.bloomIntensity > 0 {
            let thresholdRP = MTLRenderPassDescriptor()
            thresholdRP.colorAttachments[0].texture = bloomThresholdTexture
            thresholdRP.colorAttachments[0].loadAction = .clear
            thresholdRP.colorAttachments[0].storeAction = .store
            thresholdRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let thresholdEnc = cmd.makeRenderCommandEncoder(descriptor: thresholdRP) {
                thresholdEnc.setRenderPipelineState(bloomThresholdPipelineState)
                thresholdEnc.setFragmentTexture(hdrColor, index: 0)
                thresholdEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                thresholdEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                thresholdEnc.endEncoding()
            }
            
            let blurHRP = MTLRenderPassDescriptor()
            blurHRP.colorAttachments[0].texture = bloomBlurTempTexture
            blurHRP.colorAttachments[0].loadAction = .clear
            blurHRP.colorAttachments[0].storeAction = .store
            blurHRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let blurHEnc = cmd.makeRenderCommandEncoder(descriptor: blurHRP) {
                blurHEnc.setRenderPipelineState(bloomBlurHPipelineState)
                blurHEnc.setFragmentTexture(bloomThresholdTexture, index: 0)
                blurHEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                blurHEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                blurHEnc.endEncoding()
            }
            
            let blurVRP = MTLRenderPassDescriptor()
            blurVRP.colorAttachments[0].texture = bloomBlurFinalTexture
            blurVRP.colorAttachments[0].loadAction = .clear
            blurVRP.colorAttachments[0].storeAction = .store
            blurVRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            
            if let blurVEnc = cmd.makeRenderCommandEncoder(descriptor: blurVRP) {
                blurVEnc.setRenderPipelineState(bloomBlurVPipelineState)
                blurVEnc.setFragmentTexture(bloomBlurTempTexture, index: 0)
                blurVEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
                blurVEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                blurVEnc.endEncoding()
            }
        }
        
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width), height: Int(size.height), mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        
        guard let exportTexture = device.makeTexture(descriptor: desc) else { return nil }
        
        let exportRP = MTLRenderPassDescriptor()
        exportRP.colorAttachments[0].texture = exportTexture
        exportRP.colorAttachments[0].loadAction = .clear
        exportRP.colorAttachments[0].storeAction = .store
        exportRP.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        
        guard let finalEnc = cmd.makeRenderCommandEncoder(descriptor: exportRP) else { return nil }
        finalEnc.setRenderPipelineState(postPipelineState)
        finalEnc.setFragmentTexture(hdrColor, index: 0)
        
        let bloomTex = (scene.postProcessEnabled && scene.bloomEnabled && scene.bloomIntensity > 0) ? (bloomBlurFinalTexture ?? dummyBloom) : dummyBloom
        finalEnc.setFragmentTexture(bloomTex, index: 1)
        
        let activeLutTex = (scene.postProcessEnabled && lutTexture != nil) ? lutTexture : dummyLut
        finalEnc.setFragmentTexture(activeLutTex, index: 2)
        
        finalEnc.setFragmentBytes(&postUniforms, length: MemoryLayout<PostUniforms>.stride, index: 1)
        finalEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        finalEnc.endEncoding()
        
        cmd.commit()
        cmd.waitUntilCompleted()
        
        let rowBytes = Int(size.width) * 4
        let totalBytes = rowBytes * Int(size.height)
        var data = Data(count: totalBytes)
        data.withUnsafeMutableBytes { ptr in
            exportTexture.getBytes(
                ptr.baseAddress!,
                bytesPerRow: rowBytes,
                from: MTLRegionMake2D(0, 0, Int(size.width), Int(size.height)),
                mipmapLevel: 0
            )
        }
        
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        guard let cgImage = CGImage(
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: rowBytes,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ) else { return nil }
        
        return NSImage(cgImage: cgImage, size: size)
    }
}

fileprivate extension NSImage {
    var pngData: Data? {
        guard let tiff = tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
}

