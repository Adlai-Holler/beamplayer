//
//  ShadedCompositor.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//


import AVFoundation
import Metal

class CRTCompositor : NSObject, AVVideoCompositing {
    var sourcePixelBufferAttributes: [String : any Sendable]? = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]
    var requiredPixelBufferAttributesForRenderContext: [String : any Sendable] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ]

    private let metalDevice: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let textureCache: CVMetalTextureCache
    private let pipelineState: MTLComputePipelineState


    // MARK: Init
    override init() {
        self.metalDevice = MTLCreateSystemDefaultDevice()!
        self.commandQueue = metalDevice.makeCommandQueue()!

        // Create texture cache for CVPixelBuffer ↔ MTLTexture conversion
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, metalDevice, nil, &cache)
        self.textureCache = cache!

        // Load the Metal shader and create pipeline
        let library = metalDevice.makeDefaultLibrary()!  // assumes CRTScanlines.metal is in your target
        let function = library.makeFunction(name: "crtScanlines")!
        self.pipelineState = try! metalDevice.makeComputePipelineState(function: function)

        super.init()
    }

    // MARK: Core frame processing
    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let trackID = request.sourceTrackIDs.first else {
            NSLog("No source track IDs")
            request.finishCancelledRequest()
            return
        }
        guard let sourceBuffer = request.sourceFrame(byTrackID: trackID.int32Value),
              let outputBuffer = request.renderContext.newPixelBuffer() else {
            assertionFailure()
            request.finish(with: NSError())
            return
        }

        // 1. Create Metal textures from the CVPixelBuffers
        var inputTexture: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, sourceBuffer, nil,
                                                  .bgra8Unorm, CVPixelBufferGetWidth(sourceBuffer),
                                                  CVPixelBufferGetHeight(sourceBuffer), 0, &inputTexture)

        var outputTexture: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache, outputBuffer, nil,
                                                  .bgra8Unorm, CVPixelBufferGetWidth(outputBuffer),
                                                  CVPixelBufferGetHeight(outputBuffer), 0, &outputTexture)

        guard let inMTL = CVMetalTextureGetTexture(inputTexture!),
              let outMTL = CVMetalTextureGetTexture(outputTexture!) else {
            request.finish(withComposedVideoFrame: sourceBuffer)  // fallback
            return
        }

        // 2. Dispatch the compute shader
        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let computeEncoder = commandBuffer.makeComputeCommandEncoder() else {
            request.finish(withComposedVideoFrame: sourceBuffer)
            return
        }

        computeEncoder.setComputePipelineState(pipelineState)
        computeEncoder.setTexture(inMTL, index: 0)
        computeEncoder.setTexture(outMTL, index: 1)

        // Threadgroup size (tune if you want, but 16×16 is fine for this)
        let threadgroupSize = MTLSize(width: 16, height: 16, depth: 1)
        let threadgroups = MTLSize(
            width: (inMTL.width + threadgroupSize.width - 1) / threadgroupSize.width,
            height: (inMTL.height + threadgroupSize.height - 1) / threadgroupSize.height,
            depth: 1
        )

        computeEncoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadgroupSize)
        computeEncoder.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()  // synchronous for simplicity; you can make it async later

        // 3. Hand the processed frame back to AVFoundation
        request.finish(withComposedVideoFrame: outputBuffer)
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        NSLog("rendercontextchanged")
    }
}
