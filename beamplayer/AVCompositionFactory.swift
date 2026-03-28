//
//  VideoHandling.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//
import AVFoundation
import Foundation

extension AVVideoComposition {
    static func createCustom(asset: AVAsset) async throws -> AVVideoComposition {
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = tracks.first else {
            throw NSError(domain: "CRTCompositor", code: -1, userInfo: [NSLocalizedDescriptionKey: "No video track"])
        }

        var config = AVVideoComposition.Configuration()
        config.customVideoCompositorClass = CRTCompositor.self

        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let nominalFrameRate = try await videoTrack.load(.nominalFrameRate)
        let duration = try await asset.load(.duration)
        let renderSize = naturalSize.applying(preferredTransform)
        config.renderSize = CGSize(width: abs(renderSize.width), height: abs(renderSize.height))

        let fps = nominalFrameRate > 0 ? nominalFrameRate : 30
        config.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps.rounded()))

        let instruction = AVVideoCompositionInstruction(
            configuration: .init(
                layerInstructions:
                    [.init(configuration:
                            .init(assetTrack: videoTrack))],
                requiredSourceSampleDataTrackIDs: [videoTrack.trackID],
                timeRange: CMTimeRange(start: .zero, duration: duration)))
        config.instructions = [instruction]

        return AVVideoComposition(configuration: config)
    }
}
