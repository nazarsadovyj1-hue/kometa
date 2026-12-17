import Foundation
import TDLibKit

extension Message {
    /// Текст сообщения для списка чатов и пузыря
    var displayText: String {
        switch content {
        case .messageText(let value):
            return value.text.text
        case .messagePhoto(let value):
            return value.caption.text.isEmpty ? "Фото" : value.caption.text
        case .messageVideo(let value):
            return value.caption.text.isEmpty ? "Видео" : value.caption.text
        case .messageDocument(let value):
            return value.caption.text.isEmpty ? "Файл" : value.caption.text
        case .messageAnimation(let value):
            return value.caption.text.isEmpty ? "GIF" : value.caption.text
        case .messageSticker:
            return "Стикер"
        case .messageVoiceNote:
            return "Голосовое сообщение"
        case .messageVideoNote:
            return "Видеосообщение"
        case .messageLocation:
            return "Геолокация"
        case .messageContact:
            return "Контакт"
        case .messagePoll:
            return "Опрос"
        default:
            return "Сообщение"
        }
    }

    /// Время сообщения в формате ЧЧ:ММ
    var timeText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(date)))
    }
}

extension ChatItem {
    /// Время последнего сообщения для списка чатов
    var listTimeText: String {
        guard date > 0 else { return "" }
        let messageDate = Date(timeIntervalSince1970: TimeInterval(date))
        let calendar = Calendar.current
        let formatter = DateFormatter()
        if calendar.isDateInToday(messageDate) {
            formatter.dateFormat = "HH:mm"
        } else if calendar.isDateInYesterday(messageDate) {
            return "Вчера"
        } else {
            formatter.dateFormat = "dd.MM.yy"
        }
        return formatter.string(from: messageDate)
    }
}
