import SwiftUI

struct RootView: View {
    @StateObject private var client = TelegramClient()

    var body: some View {
        Group {
            if client.phase == .ready {
                ChatListView()
            } else {
                AuthView()
            }
        }
        .environmentObject(client)
        .task {
            client.start()
        }
    }
}
