//
//  ViewController.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import AVFoundation
import AVKit
import Metal
import UIKit

class ViewController: UIViewController {

    var presented = false

    func showPlayerVC() {
        guard !presented else { return }
        presented = true

        var config = AVVideoComposition.Configuration()
        config.customVideoCompositorClass = CRTCompositor.self


        let url = Bundle.main.url(forResource: "demo_video", withExtension: "mp4")!
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        let videoTrack = asset.tracks(withMediaType: .video).first!
        let renderSize = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
        config.renderSize = CGSize(width: abs(renderSize.width), height: abs(renderSize.height))

        let fps = videoTrack.nominalFrameRate > 0 ? videoTrack.nominalFrameRate : 30
        config.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps.rounded()))

        let instruction = CRTVideoCompositionInstruction(
            configuration: .init(
                requiredSourceSampleDataTrackIDs: [videoTrack.trackID],
                timeRange: CMTimeRange(start: .zero, duration: asset.duration)))
        instruction.layerInstructions = [AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)]
        config.instructions = [instruction]

        let comp = AVVideoComposition(configuration: config)
        item.videoComposition = comp

        let playerVC = AVPlayerViewController()
        let player = AVPlayer(playerItem: item)
        playerVC.player = player

        present(playerVC, animated: false) {
            player.play()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        showPlayerVC()
    }

}

class CRTCompositor : NSObject, AVVideoCompositing {
    var sourcePixelBufferAttributes: [String : any Sendable]? = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true   // Important!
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

class CRTVideoCompositionInstruction: AVMutableVideoCompositionInstruction {

    var trackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid

    override var requiredSourceTrackIDs: [NSValue] {
        return [trackID as NSNumber]
    }

    // Optional: you can also set passthroughTrackID = kCMPersistentTrackID_Invalid
    // but requiredSourceTrackIDs is what matters for custom processing
}
