import Foundation
import UserNotifications

/// Lokale notificatie als vangnet voor de wekker-radio: als iOS het
/// app-proces in de achtergrond heeft beëindigd, kan de engine-taak
/// niet afvuren. De notificatie wekt dan in elk geval de gebruiker;
/// de stream zelf start zodra de app weer geopend wordt.
enum WekkerMelding {
    static let id = "cliamp.wekker"

    @MainActor
    static func vraagToestemming() async -> Bool {
        let centrum = UNUserNotificationCenter.current()
        let status = await centrum.notificationSettings().authorizationStatus
        switch status {
        case .authorized, .provisional: return true
        case .notDetermined:
            return (try? await centrum.requestAuthorization(options: [.alert, .sound])) ?? false
        default: return false
        }
    }

    static func plan(tijd: Date, station: String) {
        let inhoud = UNMutableNotificationContent()
        inhoud.title = "Cliamp wekker"
        inhoud.body = "\(station) begint nu te spelen."
        inhoud.sound = .default
        let componenten = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: tijd)
        let trigger = UNCalendarNotificationTrigger(dateMatching: componenten, repeats: false)
        let verzoek = UNNotificationRequest(identifier: id, content: inhoud, trigger: trigger)
        UNUserNotificationCenter.current().add(verzoek)
    }

    static func annuleer() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
