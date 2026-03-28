//
//  ViewController.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import AVFoundation
import AVKit
import UIKit

class ViewController: UIViewController {

    var presented = false
    var playerVC: AVPlayerViewController?

    func showPlayerVC() {
        guard !presented else { return }
        presented = true
        Task {
            do {
                let asset = AVURLAsset(url: Bundle.main.url(forResource: "demo_video", withExtension: "mp4")!)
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
        let playerVC = AVPlayerViewController()
        playerVC.player = player
        self.playerVC = playerVC

        present(playerVC, animated: true) {
            player.play()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showPlayerVC()
    }
}
