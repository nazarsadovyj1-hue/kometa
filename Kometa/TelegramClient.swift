import Foundation
import TDLibKit

// MARK: - Модели представления

struct ChatItem: Identifiable, Hashable {
    let id: Int64
    let title: String
    let preview: String
    let date: Int
    let unreadCount: Int
    let isPinned: Bool
    let order: Int64
}

enum AuthPhase: Equatable {
    case starting
    case waitPhone
    case waitCode
    case waitPassword
    case waitRegistration
    case ready
    case closed
}

// MARK: - Клиент

@MainActor
final class TelegramClient: ObservableObject {

    // Состояние авторизации
    @Published var phase: AuthPhase = .starting
    @Published var connectionText: String = "Подключение…"
    @Published var isBusy: Bool = false
    @Published var errorText: String?
    @Published var me: User?

    // Список чатов
    @Published private var chats: [Int64: Chat] = [:]
    @Published private var positions: [Int64: ChatPosition] = [:]
    @Published private var lastMessages: [Int64: Message] = [:]
    @Published private var titles: [Int64: String] = [:]
    @Published private var unread: [Int64: Int] = [:]

    // Открытый чат
    @Published var openedChatId: Int64?
    @Published var openedMessages: [Message] = []

    private let manager = TDLibClientManager()
    private var client: TDLibClient?
    private var started = false

    // MARK: Производные данные

    var chatItems: [ChatItem] {
        chats.values.compactMap { chat -> ChatItem? in
            guard let position = positions[chat.id]
                ?? chat.positions.first(where: { $0.list == .chatListMain })
            else { return nil }
            let message = lastMessages[chat.id] ?? chat.lastMessage
            return ChatItem(
                id: chat.id,
                title: titles[chat.id] ?? chat.title,
                preview: message?.displayText ?? "",
                date: message?.date ?? 0,
                unreadCount: unread[chat.id] ?? chat.unreadCount,
                isPinned: position.isPinned,
                order: position.order.rawValue
            )
        }
        .sorted { ($0.order, $0.id) > ($1.order, $1.id) }
    }

    // MARK: Запуск

    func start() {
        guard !started else { return }
        started = true

        guard Config.isConfigured else {
            phase = .closed
            errorText = "Не заданы apiId и apiHash. Откройте Config.swift и впишите данные с my.telegram.org"
            return
        }

        let newClient = manager.createClient { [weak self] data, client in
            do {
                let update = try client.decoder.decode(Update.self, from: data)
                Task { @MainActor [weak self] in
                    self?.handle(update)
                }
            } catch {
                print("Kometa: ошибка декодирования апдейта: \(error)")
            }
        }
        client = newClient
    }

    // MARK: Обработка апдейтов

    private func handle(_ update: Update) {
        switch update {
        case .updateAuthorizationState(let value):
            handleAuthorization(value.authorizationState)

        case .updateConnectionState(let value):
            switch value.state {
            case .connectionStateReady:
                connectionText = "Подключено"
            case .connectionStateConnecting:
                connectionText = "Соединение…"
            case .connectionStateConnectingToProxy:
                connectionText = "Подключение через прокси…"
            case .connectionStateUpdating:
                connectionText = "Обновление данных…"
            case .connectionStateWaitingForNetwork:
                connectionText = "Нет соединения"
            }

        case .updateNewChat(let value):
            let chat = value.chat
            chats[chat.id] = chat
            if let position = chat.positions.first(where: { $0.list == .chatListMain }),
               position.order.rawValue != 0 {
                positions[chat.id] = position
            }

        case .updateChatPosition(let value):
            guard value.position.list == .chatListMain else { break }
            if value.position.order.rawValue == 0 {
                positions[value.chatId] = nil
            } else {
                positions[value.chatId] = value.position
            }

        case .updateChatLastMessage(let value):
            lastMessages[value.chatId] = value.lastMessage
            if let position = value.positions.first(where: { $0.list == .chatListMain }) {
                positions[value.chatId] = position.order.rawValue == 0 ? nil : position
            }

        case .updateChatTitle(let value):
            titles[value.chatId] = value.title

        case .updateChatReadInbox(let value):
            unread[value.chatId] = value.unreadCount

        case .updateNewMessage(let value):
            handleNewMessage(value.message)

        case .updateMessageSendSucceeded(let value):
            let oldId = value.oldMessageId
            if openedChatId == value.message.chatId {
                openedMessages.removeAll { $0.id == oldId }
                upsert(value.message)
            }
            if lastMessages[value.message.chatId]?.id == oldId {
                lastMessages[value.message.chatId] = value.message
            }

        case .updateMessageContent(let value):
            let chatId = value.chatId
            let messageId = value.messageId
            Task { [weak self] in
                guard let self, let client = self.client else { return }
                if let fresh = try? await client.getMessage(chatId: chatId, messageId: messageId) {
                    if self.openedChatId == chatId {
                        self.upsert(fresh)
                    }
                    if self.lastMessages[chatId]?.id == messageId {
                        self.lastMessages[chatId] = fresh
                    }
                }
            }

        default:
            break
        }
    }

    private func handleNewMessage(_ message: Message) {
        let chatId = message.chatId
        if let current = lastMessages[chatId] {
            if message.id >= current.id || message.date >= current.date {
                lastMessages[chatId] = message
            }
        } else {
            lastMessages[chatId] = message
        }

        if openedChatId == chatId {
            upsert(message)
        }
    }

    private func upsert(_ message: Message) {
        if let index = openedMessages.firstIndex(where: { $0.id == message.id }) {
            openedMessages[index] = message
        } else {
            openedMessages.append(message)
            openedMessages.sort { $0.id < $1.id }
        }
    }

    // MARK: Авторизация

    private func handleAuthorization(_ state: AuthorizationState) {
        switch state {
        case .authorizationStateWaitTdlibParameters:
            Task { await setupTdlib() }
        case .authorizationStateWaitPhoneNumber:
            phase = .waitPhone
        case .authorizationStateWaitCode:
            phase = .waitCode
        case .authorizationStateWaitPassword:
            phase = .waitPassword
        case .authorizationStateWaitRegistration:
            phase = .waitRegistration
        case .authorizationStateReady:
            phase = .ready
            Task { await onReady() }
        case .authorizationStateClosed:
            phase = .closed
        default:
            break
        }
    }

    private func setupTdlib() async {
        guard let client else { return }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let databaseDirectory = documents.appendingPathComponent("tdlib-db", isDirectory: true).path
        let filesDirectory = documents.appendingPathComponent("tdlib-files", isDirectory: true).path

        do {
            try await client.setTdlibParameters(
                apiHash: Config.apiHash,
                apiId: Config.apiId,
                applicationVersion: "1.0",
                databaseDirectory: databaseDirectory,
                databaseEncryptionKey: databaseKey(),
                deviceModel: "iPhone",
                filesDirectory: filesDirectory,
                systemLanguageCode: "ru",
                systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
                useChatInfoDatabase: true,
                useFileDatabase: true,
                useMessageDatabase: true,
                useSecretChats: false,
                useTestDc: false
            )
        } catch {
            errorText = describe(error)
        }
    }

    private func databaseKey() -> Data {
        let defaults = UserDefaults.standard
        if let saved = defaults.data(forKey: "kometa.tdlib.key"), saved.count == 32 {
            return saved
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let data = Data(bytes)
        defaults.set(data, forKey: "kometa.tdlib.key")
        return data
    }

    private func onReady() async {
        guard let client else { return }
        errorText = nil
        do {
            me = try await client.getMe()
        } catch {
            errorText = describe(error)
        }
        do {
            try await client.loadChats(chatList: .chatListMain, limit: 100)
        } catch {
            // Все чаты уже загружены — это не ошибка
        }
        do {
            let result = try await client.getChats(chatList: .chatListMain, limit: 100)
            for chatId in result.chatIds {
                if let chat = try? await client.getChat(chatId: chatId) {
                    chats[chat.id] = chat
                    if let position = chat.positions.first(where: { $0.list == .chatListMain }) {
                        positions[chat.id] = position.order.rawValue == 0 ? nil : position
                    }
                    if let message = chat.lastMessage {
                        lastMessages[chat.id] = message
                    }
                }
            }
        } catch {
            errorText = describe(error)
        }
    }

    func submitPhone(_ raw: String) {
        guard let client else { return }
        let phone = normalizePhone(raw)
        guard phone.count >= 8 else {
            errorText = "Введите номер телефона в формате +7 999 123-45-67"
            return
        }
        errorText = nil
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await client.setAuthenticationPhoneNumber(
                    phoneNumber: phone,
                    settings: PhoneNumberAuthenticationSettings(
                        allowFlashCall: false,
                        allowMissedCall: false,
                        allowSmsRetrieverApi: false,
                        authenticationTokens: [],
                        firebaseAuthenticationSettings: nil,
                        hasUnknownPhoneNumber: false,
                        isCurrentPhoneNumber: false
                    )
                )
            } catch {
                errorText = describe(error)
            }
        }
    }

    func submitCode(_ raw: String) {
        guard let client else { return }
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        errorText = nil
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await client.checkAuthenticationCode(code: code)
            } catch {
                errorText = describe(error)
            }
        }
    }

    func submitPassword(_ password: String) {
        guard let client else { return }
        guard !password.isEmpty else { return }
        errorText = nil
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await client.checkAuthenticationPassword(password: password)
            } catch {
                errorText = describe(error)
            }
        }
    }

    func submitRegistration(firstName: String, lastName: String) {
        guard let client else { return }
        errorText = nil
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                try await client.registerUser(
                    disableNotification: false,
                    firstName: firstName,
                    lastName: lastName
                )
            } catch {
                errorText = describe(error)
            }
        }
    }

    func logout() {
        guard let client else { return }
        Task {
            do {
                try await client.logOut()
            } catch {
                errorText = describe(error)
            }
        }
    }

    // MARK: Чаты и сообщения

    func openChat(_ chatId: Int64) async {
        guard let client else { return }
        openedChatId = chatId
        openedMessages = []
        do {
            let history = try await client.getChatHistory(
                chatId: chatId,
                fromMessageId: 0,
                limit: 50,
                offset: 0,
                onlyLocal: false
            )
            openedMessages = (history.messages ?? []).sorted { $0.id < $1.id }
            _ = try? await client.openChat(chatId: chatId)
            let ids = openedMessages.suffix(20).map { $0.id }
            if !ids.isEmpty {
                _ = try? await client.viewMessages(
                    chatId: chatId,
                    forceRead: true,
                    messageIds: ids,
                    source: nil
                )
            }
            unread[chatId] = 0
        } catch {
            errorText = describe(error)
        }
    }

    func closeChat() {
        openedChatId = nil
        openedMessages = []
    }

    func sendMessage(_ text: String) {
        guard let client, let chatId = openedChatId else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task {
            do {
                let message = try await client.sendMessage(
                    chatId: chatId,
                    inputMessageContent: .inputMessageText(
                        InputMessageText(
                            clearDraft: true,
                            linkPreviewOptions: nil,
                            text: FormattedText(entities: [], text: trimmed)
                        )
                    ),
                    options: nil,
                    replyMarkup: nil,
                    replyTo: nil,
                    topicId: nil
                )
                upsert(message)
            } catch {
                errorText = describe(error)
            }
        }
    }

    // MARK: Утилиты

    private func normalizePhone(_ raw: String) -> String {
        var result = ""
        for (index, character) in raw.enumerated() {
            if character == "+" {
                if index == 0 { result.append(character) }
            } else if character.isNumber {
                result.append(character)
            }
        }
        return result
    }

    private func describe(_ error: Swift.Error) -> String {
        if let td = error as? TDLibKit.Error {
            return "\(td.message) (код \(td.code))"
        }
        return error.localizedDescription
    }
}
