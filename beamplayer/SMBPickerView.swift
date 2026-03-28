//
//  SMBPickerView.swift
//  beamplayer
//
//  Created by Adlai on 3/28/26.
//

import SwiftUI

// In your SwiftUI view (or wrap in UIKit)
struct SMBPickerView: View {
    @StateObject private var picker = SMBFilePicker()

    var body: some View {
        NavigationView {
            List(picker.files) { file in
                Button {
                    Task {
                        if let url = await picker.selectFile(file) {
                            // Feed this URL into your CRT player
//                            playVideoWithCRTShader(url: url)
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: file.isDirectory ? "folder" : "film")
                        Text(file.name)
                    }
                }
            }
            .navigationTitle("SMB Share")
            .overlay {
                if picker.isConnecting {
                    ProgressView("Connecting...")
                }
            }
            .alert("Error", isPresented: .constant(picker.errorMessage != nil)) {
                Button("OK") { picker.errorMessage = nil }
            } message: {
                Text(picker.errorMessage ?? "")
            }
        }
        .task {
            // Example connection — replace with your values
            await picker.connect(
                server: "192.168.1.100",      // or your NAS hostname
                share: "Movies",              // share name
                username: "youruser",         // leave empty for guest
                password: "yourpassword"
            )
        }
    }
}
#Preview {
    SMBPickerView()
}
