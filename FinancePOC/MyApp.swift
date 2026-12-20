import Foundation
import SwiftUI

@main struct MyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    let documentDirectoryURL = FileManager.default.urls(
                        for: .documentDirectory,
                        in: .userDomainMask
                    ).first
                    WidgetLaunchHandling.handleURL(
                        url,
                        diagnostics: FileDiagnosticLogStore(directoryURL: documentDirectoryURL)
                    )
                }
        }
    }
}