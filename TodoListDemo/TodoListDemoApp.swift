import SwiftUI

import FirebaseCore



class AppDelegate: NSObject, UIApplicationDelegate {

    func application(_ application: UIApplication,

                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {

        FirebaseApp.configure()

        print("✅ Firebase berhasil terhubung!")

        return true

    }

}



@main

struct L25020028_ToDoAppApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate



    var body: some Scene {

        WindowGroup {

            ContentView()

        }

    }

}
