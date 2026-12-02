import Observation
import SwiftUI

struct PlayerRequest: Identifiable, Sendable {
    let id = UUID()
    var routine: Routine
    var generic: Bool = false
    var getReady: Int = 5
    var resume: ActiveWorkout? = nil
}

@MainActor
@Observable
final class Router {
    var player: PlayerRequest?
    var tab: Int = 0
    var getReady: Int = 5

    func start(routine: Routine, getReady: Int, generic: Bool = false) {
        self.getReady = getReady
        self.player = PlayerRequest(
            routine: routine,
            generic: generic,
            getReady: getReady,
            resume: nil
        )
    }

    func resume(active: ActiveWorkout, routine: Routine?) {
        let placeholder = routine ?? Routine(
            id: active.routineId ?? "quick",
            name: active.routineName,
            notes: "",
            rounds: 1,
            blocks: [],
            createdAt: 0,
            updatedAt: 0
        )
        self.player = PlayerRequest(
            routine: placeholder,
            generic: active.routineId == nil || active.routineId == "quick",
            getReady: 0,
            resume: active
        )
    }
}

@main
struct BasicWorkoutApp: App {
    @State private var store = AppStore()
    @State private var router = Router()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
                .tint(AppColors.accent)
                .onAppear {
                    Notifier.shared.onOpenRoutine = { routineId in
                        if let routine = store.routine(id: routineId) {
                            router.start(
                                routine: routine,
                                getReady: store.data.settings.getReadySeconds
                            )
                        }
                    }
                }
                .onChange(of: phase) { _, newPhase in
                    if newPhase == .background {
                        store.flushSave()
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var bindRouter = router
        TabView(selection: $bindRouter.tab) {
            TodayView()
                .tabItem {
                    Label("Today", systemImage: "sun.max")
                }
                .tag(0)

            RoutinesView()
                .tabItem {
                    Label("Routines", systemImage: "figure.strengthtraining.traditional")
                }
                .tag(1)

            LibraryView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical")
                }
                .tag(2)

            GroupsView()
                .tabItem {
                    Label("Groups", systemImage: "square.grid.2x2")
                }
                .tag(3)

            ScheduleView()
                .tabItem {
                    Label("Schedule", systemImage: "calendar")
                }
                .tag(4)
        }
        .fullScreenCover(item: $bindRouter.player) { request in
            PlayerView(request: request)
                .environment(store)
                .preferredColorScheme(store.data.settings.theme.colorScheme)
                .tint(AppColors.accent)
        }
    }
}
