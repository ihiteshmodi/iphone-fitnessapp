import BackgroundTasks
import FitnessCore
import SwiftUI
import UIKit

@main
struct FitnessApp: App {
    @StateObject private var session = AppSession()

    init() {
        DbCallProfiler.shared.isEnabled = UserDefaults.standard.bool(forKey: "dbProfilerEnabled")
        LiveWorkoutNotificationDispatcher.shared.installDelegate()
        let tabBar = UITabBarAppearance()
        tabBar.configureWithOpaqueBackground()
        tabBar.backgroundColor = UIColor(Theme.card)
        UITabBar.appearance().standardAppearance = tabBar
        UITabBar.appearance().scrollEdgeAppearance = tabBar

        let navigationBar = UINavigationBarAppearance()
        navigationBar.configureWithOpaqueBackground()
        navigationBar.backgroundColor = UIColor(Theme.background)
        navigationBar.titleTextAttributes = [.foregroundColor: UIColor(Theme.text)]
        navigationBar.largeTitleTextAttributes = [.foregroundColor: UIColor(Theme.text)]
        UINavigationBar.appearance().standardAppearance = navigationBar
        UINavigationBar.appearance().scrollEdgeAppearance = navigationBar
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .environmentObject(session.whoop)
                .preferredColorScheme(.dark)
                .tint(Theme.green)
        }
        .backgroundTask(.appRefresh(WhoopBLEManager.bgProcessingID)) {
            await MainActor.run {
                session.whoop.reconnectSavedBand()
                session.whoop.sendBackgroundHighFreqPrompt()
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        Group {
            switch session.phase {
            case .loading:
                ProgressView().tint(Theme.green)
            case .needsImport:
                ImportDatabaseView()
            case .failed(let message):
                VStack(spacing: 12) {
                    Text("Something went wrong").font(.headline).foregroundColor(Theme.text)
                    Text(message).font(.footnote).foregroundColor(Theme.muted).multilineTextAlignment(.center)
                    Button("Try again") { session.recheck() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.green)
                }
                .padding()
            case .ready:
                if let services = session.services {
                    MainTabs().environmentObject(services)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
        .task { session.start() }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var session: AppSession

    var body: some View {
        VStack(spacing: 0) {
            LiveHeartRateBanner(tabIndex: session.selectedTab)
            tabs
        }
    }

    private var tabs: some View {
        TabView(selection: $session.selectedTab) {
            WorkoutTabView()
                .tabItem { Label("Workout", systemImage: "dumbbell.fill") }
                .tag(0)
            BodyTabView()
                .tabItem { Label("Body", systemImage: "scalemass.fill") }
                .tag(1)
            DietTabView()
                .tabItem { Label("Diet", systemImage: "fork.knife") }
                .tag(2)
            ProgressTabView()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(3)
            MoreTabView()
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
                .tag(4)
        }
    }
}
