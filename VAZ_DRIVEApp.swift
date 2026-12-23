import SwiftUI
#if canImport(YandexMapsMobile)
import YandexMapsMobile
#endif


@main
struct VAZ_DRIVEApp: App {
    init() {
        #if canImport(YandexMapsMobile)
        YMKMapKit.setApiKey("ВСТАВЬТЕ_ВАШ_API_КЛЮЧ_YANDEX_MAPKIT")
        YMKMapKit.sharedInstance()
        #endif
    }
    @StateObject private var bluetooth = BluetoothOBDManager()
    @StateObject private var mediaPlayer = MediaPlayerManager()
    @StateObject private var gps = GPSLocationManager()
    @AppStorage("vazdrive.nightMode") private var nightMode = false

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(bluetooth)
                .environmentObject(mediaPlayer)
                .environmentObject(gps)
                .preferredColorScheme(nightMode ? .dark : .light)
        }
    }
}
