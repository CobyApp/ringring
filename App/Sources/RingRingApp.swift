import RingRingCore
import RingRingDesign
import SwiftData
import SwiftUI
import UserNotifications

@main
struct RingRingApp: App {
    @State private var app = AppModel()
    private let container: ModelContainer
    /// Set when the saved words could not be opened and the app is running on
    /// an empty store that will not be kept.
    @State private var storeFailed: Bool
    private let notifications = NotificationRouter()

    init() {
        do {
            container = try JustSchema.container()
            _storeFailed = State(initialValue: false)
        } catch {
            // A store that won't open is unrecoverable at launch; fall back to
            // memory so the app still runs and can report the problem.
            container = try! JustSchema.container(inMemory: true)
            _storeFailed = State(initialValue: true)
        }

        // Registered here rather than in a view: a notification tapped from a
        // cold start is delivered before any view exists.
        UNUserNotificationCenter.current().delegate = notifications
        let model = app
        NotificationRouter.onRoute = { route in model.go(to: route) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(JustTheme.Kawaii.accent)
                // Bright by default so status/navigation chrome stays legible
                // on the bright top-level screens. The lyric player opts back
                // into dark explicitly for long-form reading.
                .preferredColorScheme(.light)
                .alert("저장된 기록을 열지 못했습니다", isPresented: $storeFailed) {
                    Button("확인", role: .cancel) {}
                } message: {
                    Text("단어장과 복습 기록이 비어 보이고, 지금 담는 단어는 저장되지 않습니다. 앱을 완전히 닫았다가 다시 열어 주세요. 기존 기록은 지우지 않았습니다.")
                }
        }
        .modelContainer(container)
        .commands { AppCommands(app: app) }
    }
}

/// The Mac's menu bar, and the same menus and keys on an iPad with a keyboard.
/// Playback keys belong to the buttons they press — see `TransportControls`.
private struct AppCommands: Commands {
    let app: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("설정") {
                show(.groups)
                app.showsSettings = true
            }
            .keyboardShortcut(",")
        }
        // One window: there is one player, and it can be in only one place.
        CommandGroup(replacing: .newItem) {}
        CommandGroup(before: .sidebar) {
            Button("노래 찾기") { show(.groups) }.keyboardShortcut("1")
            Button("내 노래") { show(.mySongs) }.keyboardShortcut("2")
            Button("단어장") { show(.words) }.keyboardShortcut("3")
            Button("연습") { show(.practice) }.keyboardShortcut("4")
            Divider()
        }
    }

    private func show(_ tab: AppModel.Tab) {
        if app.openTrack != nil { app.closePlayer() }
        app.tab = tab
    }
}
