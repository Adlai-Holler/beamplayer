//
//  SMBFilePicker.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import AMSMB2
import Combine
import Foundation

@MainActor
class SMBFilePicker: ObservableObject {

    @Published var isConnecting = false
    @Published var errorMessage: String?
    @Published var files: [SMBFile] = []          // For browsing
    @Published var selectedFileURL: URL?          // The final playable URL

    private var client: SMB2Manager?
    private var shareName: String = ""

    struct SMBFile: Identifiable {
        let id = UUID()
        let name: String
        let path: String
        let isDirectory: Bool
        let fileSize: Int64?
    }

    // MARK: - Connect & List Root
    func connect(server: String, share: String, username: String = "", password: String = "") async {
        isConnecting = true
        errorMessage = nil

        do {
            let serverURL = URL(string: "smb://\(server)")!
            let credential = URLCredential(user: username, password: password, persistence: .forSession)

            client = SMB2Manager(url: serverURL, credential: credential)
            shareName = share

            try await client?.connectShare(name: share)

            // List root of the share
            await listDirectory(at: "/")

        } catch {
            errorMessage = "Connection failed: \(error.localizedDescription)"
            print("SMB Error: \(error)")
        }

        isConnecting = false
    }

    // MARK: - List directory
    func listDirectory(at path: String) async {
        guard let client = client else { return }

        do {
            let items = try await client.contentsOfDirectory(atPath: path)

            files = items.compactMap { dict in
                guard let name = dict[.nameKey] as? String,
                      let path = dict[.pathKey] as? String else { return nil }

                let isDir = (dict[.isDirectoryKey] as? Bool) ?? false
                let size = dict[.fileSizeKey] as? Int64

                // Filter to video files or directories
                if isDir || isVideoFile(name) {
                    return SMBFile(name: name, path: path, isDirectory: isDir, fileSize: size)
                }
                return nil
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        } catch {
            errorMessage = "Failed to list directory: \(error.localizedDescription)"
        }
    }

    private func isVideoFile(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["mp4", "mkv", "mov", "m4v", "avi", "mpg", "mpeg"].contains(ext)
    }

    // MARK: - Pick / Get playable URL for a file
    func selectFile(_ file: SMBFile) async -> URL? {
        guard let client = client, !file.isDirectory else { return nil }

        do {
            // AMSMB2 gives you a temporary local URL that AVPlayer can read
            assertionFailure()
            return nil
        } catch {
            errorMessage = "Failed to access file: \(error.localizedDescription)"
            return nil
        }
    }
}
