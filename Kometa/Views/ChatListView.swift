import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var client: TelegramClient

    var body: some View {
        NavigationStack {
            Group {
                if client.chatItems.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 44))
                            .foregroundStyle(.secondary)
                        Text("Чатов пока нет")
                            .font(.headline)
                        Text("Список загружается или пуст")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    List(client.chatItems) { item in
                        NavigationLink(value: item) {
                            ChatRow(item: item)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Kometa")
            .navigationDestination(for: ChatItem.self) { item in
                ChatView(item: item)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Выйти") {
                        client.logout()
                    }
                }
            }
        }
    }
}

private struct ChatRow: View {
    let item: ChatItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.18))
                Text(String(item.title.prefix(1)).uppercased())
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text(item.title)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(item.listTimeText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(item.preview.isEmpty ? "Нет сообщений" : item.preview)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if item.unreadCount > 0 {
                        Text("\(item.unreadCount)")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor))
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}
