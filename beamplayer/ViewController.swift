//
//  ViewController.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import AVFoundation
import AVKit
import AMSMB2

import UIKit

class ViewController: UIViewController {

    var presented = false
    var playerVC: AVPlayerViewController?
    var client: SMB2Manager!
    var loaderDelegate: SMBResourceLoaderDelegate!

    func showPlayerVC() {
        guard !presented else { return }
        presented = true
        Task {
            do {
                let asset: AVURLAsset
                let dummy = false
                if dummy {
                    asset = AVURLAsset(url: Bundle.main.url(forResource: "demo_video", withExtension: "mp4")!)
                } else {
                    asset = AVURLAsset(url: URL(string: "customsmb://dummy/file.mp4")!)
                    self.loaderDelegate = SMBResourceLoaderDelegate(smbClient: client, filePath: "tv/chainsaw_man/chainsaw_man_s01_e01.mkv")

                    asset.resourceLoader.setDelegate(loaderDelegate, queue: DispatchQueue(label: "crt.smbloader"))
                }

                let playerItem = AVPlayerItem(asset: asset)
                playerItem.videoComposition = try await AVVideoComposition.createCustom(asset: asset)
                playerIsReady(item: playerItem)
            } catch {
                print("Failed to create video composition: \(error)")
            }
        }
    }

    private func playerIsReady(item: AVPlayerItem) {
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        self.playerVC = playerVC

        present(playerVC, animated: true) {
            player.play()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let cred = URLCredential(user: "afriend", password: "1000ribeyes", persistence: .none)
        let url = URL(string: "smb://truenas.local")!
        let share = "ark"
//        let file = "
        client = SMB2Manager(url: url, credential: cred)!
        Task {
            do {
                try await client.connectShare(name: share)
                let contents = try await client.contentsOfDirectory(atPath: "")
                print(contents)
                showPlayerVC()
            } catch {
                assertionFailure()
            }
        }
//        showPlayerVC()
    }
}
