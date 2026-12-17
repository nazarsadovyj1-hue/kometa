import SwiftUI

struct AuthView: View {
    @EnvironmentObject private var client: TelegramClient

    @State private var phone = ""
    @State private var code = ""
    @State private var password = ""
    @State private var firstName = ""
    @State private var lastName = ""

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "paperplane.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("Kometa")
                    .font(.largeTitle.bold())
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            content

            if client.isBusy {
                ProgressView()
            }

            if let errorText = client.errorText {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer()

            Text(client.connectionText)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
    }

    private var subtitle: String {
        switch client.phase {
        case .starting:
            return "Запуск…"
        case .waitPhone:
            return "Введите номер телефона"
        case .waitCode:
            return "Введите код из Telegram"
        case .waitPassword:
            return "Введите облачный пароль"
        case .waitRegistration:
            return "Придумайте имя и фамилию"
        case .ready:
            return "Готово"
        case .closed:
            return "Соединение закрыто"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch client.phase {
        case .starting:
            EmptyView()

        case .waitPhone:
            VStack(spacing: 12) {
                TextField("+7 999 123-45-67", text: $phone)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    #endif
                Button("Получить код") {
                    client.submitPhone(phone)
                }
                .buttonStyle(.borderedProminent)
                .disabled(client.isBusy)
            }

        case .waitCode:
            VStack(spacing: 12) {
                TextField("Код из Telegram", text: $code)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    #endif
                Button("Подтвердить") {
                    client.submitCode(code)
                }
                .buttonStyle(.borderedProminent)
                .disabled(client.isBusy)
            }

        case .waitPassword:
            VStack(spacing: 12) {
                SecureField("Пароль", text: $password)
                    .textFieldStyle(.roundedBorder)
                    #if os(iOS)
                    .textContentType(.password)
                    #endif
                Button("Войти") {
                    client.submitPassword(password)
                }
                .buttonStyle(.borderedProminent)
                .disabled(client.isBusy)
            }

        case .waitRegistration:
            VStack(spacing: 12) {
                TextField("Имя", text: $firstName)
                    .textFieldStyle(.roundedBorder)
                TextField("Фамилия", text: $lastName)
                    .textFieldStyle(.roundedBorder)
                Button("Продолжить") {
                    client.submitRegistration(firstName: firstName, lastName: lastName)
                }
                .buttonStyle(.borderedProminent)
                .disabled(client.isBusy)
            }

        case .ready:
            EmptyView()

        case .closed:
            EmptyView()
        }
    }
}
