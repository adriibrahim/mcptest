import SwiftUI
import FirebaseCore
import FirebaseAppCheck

class AppDelegate: NSObject, UIApplicationDelegate {}

@main
struct YourApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

  init() {
    #if DEBUG
    AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
    #endif

    if let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
       let options = FirebaseOptions(contentsOfFile: path) {
      FirebaseApp.configure(options: options)
    } else {
      FirebaseApp.configure()
      print("[Firebase] WARNING: GoogleService-Info.plist not found in Bundle.main (add it to Copy Bundle Resources, or this may be a SwiftUI Preview).")
    }

    #if DEBUG
    let pid = FirebaseApp.app()?.options.projectID ?? "nil"
    print("[Firebase] Configured projectID=\(pid)")
    print("[App Check DEBUG] First run: copy the **App Check debug token** from the console into Firebase Console → App Check → your iOS app → Manage debug tokens. Or turn OFF App Check enforcement for Firestore while testing.")
    #endif
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}
