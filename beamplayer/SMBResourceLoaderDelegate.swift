//
//  SMBResourceLoaderDelegate.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import AMSMB2
import AVFoundation
import Foundation

class SMBResourceLoaderDelegate: NSObject, AVAssetResourceLoaderDelegate {

    private let smbClient: SMB2Manager
    private let filePath: String

    init(smbClient: SMB2Manager, filePath: String) {
        self.smbClient = smbClient
        self.filePath = filePath
        super.init()
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {

        Task {
            do {
                // Open a stream from AMSMB2 for the requested range
                let offset = loadingRequest.dataRequest!.requestedOffset
                let length = loadingRequest.dataRequest!.requestedLength
                let range = offset ..< (offset + Int64(length))

                let data = try await smbClient.contents(atPath: filePath, range: range)
                let attrs = try await smbClient.attributesOfItem(atPath: filePath)

                loadingRequest.dataRequest?.respond(with: data)
                loadingRequest.finishLoading()
            } catch {
                print("SMB stream error: \(error)")
                loadingRequest.finishLoading(with: error)
            }
        }

        return true
    }
}
