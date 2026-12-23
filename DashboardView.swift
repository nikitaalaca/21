import AVFoundation
import SwiftUI
import MapKit
import Charts
import UIKit

// MARK: - Тактильная анимация нажатия и виброотклик (CarPlay)
private struct CarPlayPressStyle: ButtonStyle {
    var haptic: UIImpactFeedbackGenerator.FeedbackStyle = .light
    var scale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .brightness(configuration.isPressed ? 0.06 : 0.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.62), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed {
                    UIImpactFeedbackGenerator(style: haptic).impactOccurred()
                }
            }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @EnvironmentObject private var media: MediaPlayerManager
    @EnvironmentObject private var gps: GPSLocationManager
    @AppStorage("vazdrive.nightMode") private var nightMode = false

    @State private var selectedTab = 0 // 0=Grid, 1=Maps, 2=Media, 3=Diag, 4=Settings, 5=CarPlay Split
    @State private var showSafety = false
    @State private var showHUD = false
    @State private var showConsole = false
    @State private var showDevicePicker = false
    @State private var customCommand = "ATRV"
    @Namespace private var dockNamespace

    // Внутренний поиск и маршруты на карте
    @State private var searchQuery = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var selectedPlace: MKMapItem?
    @State private var activeRoute: MKRoute?
    @State private var isSearchingMap = false
    @State private var mapErrorText: String?
    @State private var yandexRecenterTrigger = 0

    // 10+ новых практичных функций
    @AppStorage("vazdrive.parkingLat") private var parkingLat: Double = 0
    @AppStorage("vazdrive.parkingLon") private var parkingLon: Double = 0
    @AppStorage("vazdrive.parkingNote") private var parkingNote: String = ""
    @AppStorage("vazdrive.fuelPrice") private var fuelPriceRub: Double = 58.5
    @AppStorage("vazdrive.speedLimit") private var speedLimitKmh: Double = 80
    @AppStorage("vazdrive.refuelLog") private var refuelLogText: String = ""
    @State private var refuelLitersInput: String = "20"
    @State private var tireFL: String = "2.2"
    @State private var tireFR: String = "2.2"
    @State private var tireRL: String = "2.1"
    @State private var tireRR: String = "2.1"
    @State private var flashlightOn = false
    @State private var tripTimerRunning = false
    @State private var tripStartDate: Date?
    @State private var costKmInput: String = "100"

    // 20 дополнительных функций (11–30)
    @AppStorage("vazdrive.oilChangeKm") private var oilChangeIntervalKm: Int = 7500
    @AppStorage("vazdrive.lastOilKm") private var lastOilKm: Int = 140000
    @AppStorage("vazdrive.vinText") private var vinText: String = "XTA211440..."
    @AppStorage("vazdrive.insuranceDate") private var insuranceDateText: String = "2027-04-15"
    @AppStorage("vazdrive.washCount") private var washCount: Int = 0
    @AppStorage("vazdrive.expensesTotal") private var expensesTotalRub: Double = 0
    @AppStorage("vazdrive.carNote") private var carNoteText: String = ""
    @AppStorage("vazdrive.winterMode") private var winterMode: Bool = false
    @AppStorage("vazdrive.warmUpTargetC") private var warmUpTargetC: Double = 55
    @AppStorage("vazdrive.antiFreezeCheck") private var antiFreezeCheck: String = "Норма (-40°C)"
    @AppStorage("vazdrive.brakeFluidDate") private var brakeFluidDate: String = "2026-08-01"
    @AppStorage("vazdrive.sparkPlugsKm") private var sparkPlugsLastKm: Int = 132000
    @AppStorage("vazdrive.timingBeltKm") private var timingBeltLastKm: Int = 120000
    @State private var expenseInputRub: String = "500"
    @State private var engineDisplacementL: String = "1.6"
    @State private var avgSpeedInput: String = "75"
    @State private var routeDistInput: String = "240"
    @State private var checkEngineHint: String = "Нажмите «Проверить» для подсказки"
    @State private var checklistLights = false
    @State private var checklistOil = false
    @State private var checklistTires = false
    @State private var checklistWasher = false
    @State private var strobeOn = false
    @State private var batteryHealthText = "Нажмите «Оценить»"
    @State private var altitudeText = "—"

    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183),
            span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)
        )
    )

    private let accent = Color(red: 0.0, green: 0.48, blue: 1.0)
    private let carPlayOrange = Color(red: 1.0, green: 0.34, blue: 0.08)

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            Group {
                if isLandscape {
                    carPlayLandscapeRoot(size: geo.size)
                        .preferredColorScheme(.dark)
                        .environment(\.colorScheme, .dark)
                } else {
                    portraitTabRoot
                        .preferredColorScheme(nightMode ? .dark : .light)
                        .environment(\.colorScheme, nightMode ? .dark : .light)
                }
            }
        }
        .tint(accent)
        .onAppear { gps.requestAndStart() }
        .fullScreenCover(isPresented: $showHUD) {
            HUDClusterView().environmentObject(obd).environmentObject(gps)
        }
        .sheet(isPresented: $showConsole) { consoleSheet }
        .sheet(isPresented: $showDevicePicker) {
            NavigationStack {
                List {
                    if obd.devices.isEmpty {
                        HStack(spacing: 10) {
                            if obd.isScanning { ProgressView() }
                            Text(obd.isScanning ? "Поиск ELM327 BLE..." : "Адаптеры не найдены. Убедитесь, что это BLE (4.0), а не Bluetooth Classic.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(obd.devices, id: \.identifier) { device in
                            Button {
                                obd.connect(peripheral: device)
                                showDevicePicker = false
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name ?? "Неизвестное устройство")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text(device.identifier.uuidString)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Выбор ELM327")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Обновить") { obd.startScan() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Закрыть") { showDevicePicker = false }
                    }
                }
            }
        }
        .alert("Безопасность", isPresented: $showSafety) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text("Используйте приложение только на стоянке. Не отвлекайтесь от дороги во время движения.")
        }
    }

    // MARK: - Portrait Root

    private var portraitTabRoot: some View {
        let pageBg = nightMode ? Color(red: 0.04, green: 0.05, blue: 0.07) : Color(red: 0.955, green: 0.96, blue: 0.975)
        return TabView(selection: $selectedTab) {
            VStack(spacing: 0) {
                topBar
                home
            }
            .background(pageBg.ignoresSafeArea())
            .tabItem { Label("Главная", systemImage: "house.fill") }
            .tag(0)

            VStack(spacing: 0) {
                topBar
                maps
            }
            .background(pageBg.ignoresSafeArea())
            .tabItem { Label("Карты", systemImage: "map.fill") }
            .tag(1)

            VStack(spacing: 0) {
                topBar
                mediaView(isLandscape: false)
            }
            .background(pageBg.ignoresSafeArea())
            .tabItem { Label("Музыка", systemImage: "music.note") }
            .tag(2)

            VStack(spacing: 0) {
                topBar
                diagnostics
            }
            .background(pageBg.ignoresSafeArea())
            .tabItem { Label("Авто", systemImage: "waveform.path.ecg") }
            .tag(3)

            VStack(spacing: 0) {
                topBar
                settings
            }
            .background(pageBg.ignoresSafeArea())
            .tabItem { Label("Ещё", systemImage: "slider.horizontal.3") }
            .tag(4)
        }
    }

    // MARK: - Landscape CarPlay Mode

    private func carPlayLandscapeRoot(size: CGSize) -> some View {
        let bg = Color(red: 0.04, green: 0.045, blue: 0.055)
        let dockWidth: CGFloat = min(74, max(62, size.width * 0.088))

        return ZStack {
            bg.ignoresSafeArea()

            HStack(spacing: 10) {
                carPlayDock(height: size.height - 16)
                    .frame(width: dockWidth)

                Group {
                    switch selectedTab {
                    case 0:
                        carPlayHomeGrid(height: size.height - 16)
                            .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
                    case 5:
                        carPlaySplitDashboard
                            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                    case 1:
                        maps
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    case 2:
                        mediaView(isLandscape: true)
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    case 3:
                        diagnostics
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    default:
                        settings
                            .padding(.top, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    private func carPlayDock(height: CGFloat) -> some View {
        let btnSize: CGFloat = min(44, max(34, (height - 150) / 5.4))

        return VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(Date.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 3) {
                    Circle()
                        .fill(obd.isConnected ? Color.green : (obd.isDemoMode ? carPlayOrange : Color.gray))
                        .frame(width: 6, height: 6)
                    Text(obd.isConnected ? "OBD" : (obd.isDemoMode ? "DEMO" : "OFF"))
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
            }
            .padding(.top, 4)

            Spacer(minLength: 2)

            carPlayDockButton(icon: "gauge.with.needle.fill", tint: carPlayOrange, size: btnSize, isActive: false) {
                showHUD = true
            }
            carPlayDockButton(icon: "map.fill", tint: Color(red: 0.20, green: 0.78, blue: 0.48), size: btnSize, isActive: selectedTab == 1) {
                switchTab(1)
            }
            carPlayDockButton(icon: "music.note", tint: Color(red: 0.98, green: 0.26, blue: 0.42), size: btnSize, isActive: selectedTab == 2) {
                switchTab(2)
            }
            carPlayDockButton(icon: "waveform.path.ecg", tint: accent, size: btnSize, isActive: selectedTab == 3) {
                switchTab(3)
            }
            carPlayDockButton(icon: "rectangle.split.2x1.fill", tint: Color(red: 0.58, green: 0.42, blue: 1.0), size: btnSize, isActive: selectedTab == 5) {
                switchTab(5)
            }

            Spacer(minLength: 2)

            Button {
                switchTab(selectedTab == 0 ? 4 : 0)
            } label: {
                Image(systemName: selectedTab == 0 ? "slider.horizontal.3" : "square.grid.2x2.fill")
                    .font(.system(size: btnSize * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: btnSize, height: btnSize)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.28), lineWidth: 1)
                    )
            }
            .buttonStyle(CarPlayPressStyle(haptic: .medium, scale: 0.88))
            .padding(.bottom, 4)
        }
        .frame(maxHeight: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 5)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.38), .white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.2
                        )
                )
        )
        .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
    }

    private func switchTab(_ tab: Int) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            selectedTab = tab
        }
    }

    private func carPlayDockButton(icon: String, tint: Color, size: CGFloat, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isActive ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(.ultraThinMaterial))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(tint.opacity(isActive ? 0.25 : 0.42))
                    )
                    .matchedGeometryEffect(id: "dockActiveBg", in: dockNamespace, isSource: isActive)
                Image(systemName: icon)
                    .font(.system(size: size * 0.40, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(isActive ? Color.white.opacity(0.95) : Color.clear, lineWidth: 2)
            )
            .shadow(color: isActive ? tint.opacity(0.45) : .clear, radius: 6, y: 2)
        }
        .buttonStyle(CarPlayPressStyle(haptic: .light, scale: 0.86))
    }

    // MARK: - CarPlay Home Grid (4x2)

    private func carPlayHomeGrid(height: CGFloat) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        let speedText = "\(Int((obd.speedKmh ?? gps.speedKmh).rounded())) км/ч"
        let coolantText = obd.coolant.map { "\(Int($0))°C" } ?? "—"
        let voltText = (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—"
        let dtcSubtitle = obd.dtcCodes.isEmpty ? "Ошибок: 0" : "Ошибок: \(obd.dtcCodes.count)"
        let tileIconBox: CGFloat = min(54, max(38, height * 0.14))

        return VStack(spacing: 10) {
            LazyVGrid(columns: columns, spacing: 10) {
                carPlayTile(title: "HUD Спидометр", subtitle: "\(speedText) · \(obd.estimatedGear)", icon: "speedometer", color: carPlayOrange, iconBox: tileIconBox) {
                    showHUD = true
                }
                carPlayTile(title: "Split Экран", subtitle: "Карта + Музыка + OBD", icon: "rectangle.split.2x1.fill", color: Color(red: 0.52, green: 0.36, blue: 0.95), iconBox: tileIconBox) {
                    switchTab(5)
                }
                carPlayTile(title: "Навигация", subtitle: activeRoute != nil ? "Маршрут активен" : gps.statusText, icon: "map.fill", color: Color(red: 0.20, green: 0.72, blue: 0.45), iconBox: tileIconBox) {
                    switchTab(1)
                }
                carPlayTile(title: "Музыка", subtitle: media.provider == .yandexMusic ? "Яндекс Музыка" : media.title, icon: "waveform", color: Color(red: 0.96, green: 0.25, blue: 0.36), iconBox: tileIconBox) {
                    switchTab(2)
                }
                carPlayTile(title: "Диагностика", subtitle: "\(dtcSubtitle) · \(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFF"))", icon: "engine.combustion.fill", color: carPlayOrange, iconBox: tileIconBox) {
                    switchTab(3)
                }
                carPlayTile(title: "Бортсеть & АКБ", subtitle: "\(voltText) · \(obd.isVoltageAlert ? "Тревога!" : "Норма")", icon: "battery.100percent.bolt", color: Color(red: 0.95, green: 0.55, blue: 0.12), iconBox: tileIconBox) {
                    switchTab(3)
                }
                carPlayTile(title: "Разгон 0–100", subtitle: obd.zeroToHundredResult.map { String(format: "%.2f с", $0) } ?? (obd.zeroToHundredRunning ? "Замер…" : "Старт"), icon: "timer", color: Color(red: 0.45, green: 0.50, blue: 0.58), iconBox: tileIconBox) {
                    obd.toggleZeroToHundred()
                }
                carPlayTile(title: "Настройки ТО", subtitle: "ОЖ \(coolantText) · \(obd.odometerKm) км", icon: "wrench.and.screwdriver.fill", color: Color(red: 0.32, green: 0.36, blue: 0.42), iconBox: tileIconBox) {
                    switchTab(4)
                }
            }
            .frame(maxHeight: .infinity)

            // Нижняя строка (без переносов на 2 строки на iPhone 14)
            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) { obd.toggleDemoMode() }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(obd.isDemoMode ? carPlayOrange : .white.opacity(0.35))
                            .frame(width: 7, height: 7)
                        Text(obd.isDemoMode ? "DEMO ВКЛ" : "DEMO")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(CarPlayPressStyle(haptic: .medium))

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    ForEach(DriveProfile.allCases, id: \.self) { profile in
                        let active = obd.activeProfile == profile
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) { obd.setProfile(profile) }
                        } label: {
                            Text(profile.rawValue)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(active ? .white : .white.opacity(0.65))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(active ? carPlayOrange : Color.white.opacity(0.07)))
                        }
                        .buttonStyle(CarPlayPressStyle(haptic: .light))
                    }
                }

                Spacer(minLength: 4)

                Text("2114 · M73 · \(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFF"))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(obd.isConnected || obd.isDemoMode ? carPlayOrange : .white.opacity(0.55))
            }
            .padding(.horizontal, 4)
        }
    }

    private func carPlayTile(title: String, subtitle: String, icon: String, color: Color, iconBox: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: iconBox * 0.32, style: .continuous)
                        .fill(color.opacity(0.22))
                        .frame(width: iconBox, height: iconBox)
                    Image(systemName: icon)
                        .font(.system(size: iconBox * 0.44, weight: .semibold))
                        .foregroundStyle(color)
                }
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.white.opacity(0.11), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(CarPlayPressStyle(haptic: .medium, scale: 0.93))
    }

    // MARK: - CarPlay Split Dashboard (Карта + Мини-плеер + OBD)

    private var carPlaySplitDashboard: some View {
        HStack(spacing: 10) {
            // Левая часть: живая карта
            ZStack(alignment: .bottomLeading) {
                Map(position: $cameraPosition) {
                    UserAnnotation()
                    if let route = activeRoute {
                        MapPolyline(route.polyline)
                            .stroke(accent, lineWidth: 5)
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

                Button {
                    switchTab(1)
                } label: {
                    Label("Открыть карту", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.72), in: Capsule())
                }
                .buttonStyle(CarPlayPressStyle())
                .padding(10)
            }
            .frame(maxWidth: .infinity)

            // Правая колонка: OBD + Музыка
            VStack(spacing: 10) {
                // Мини-виджет телеметрии
                Button {
                    showHUD = true
                } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Int((obd.speedKmh ?? gps.speedKmh).rounded()))")
                                .font(.system(size: 38, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                            Text("км/ч · \(obd.estimatedGear)")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(carPlayOrange)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            Text("ОЖ \(obd.coolant.map { "\(Int($0))°C" } ?? "—")")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(obd.isOverheating ? .red : .white)
                            Text(obd.rpm.map { "\(Int($0)) RPM" } ?? "— RPM")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.75))
                            Text((obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "— V")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(obd.isVoltageAlert ? .red : .green)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(CarPlayPressStyle(haptic: .medium))

                // Мини-виджет музыки
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        if let art = media.artwork {
                            Image(uiImage: art)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color(red: 0.96, green: 0.25, blue: 0.36).opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(media.title)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(media.artist)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                        Spacer()
                    }

                    HStack(spacing: 24) {
                        Button { media.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(CarPlayPressStyle())

                        Button { media.togglePlayPause() } label: {
                            Image(systemName: media.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 38))
                                .foregroundStyle(accent)
                        }
                        .buttonStyle(CarPlayPressStyle(haptic: .medium))

                        Button { media.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(CarPlayPressStyle())
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                )
            }
            .frame(width: 260)
        }
    }

    // MARK: - Top Bar (Portrait)

    private var topBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("VAZ DRIVE · 2114 · M73")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Text(obd.isDemoMode ? "DEMO ON" : (obd.isConnected ? "OBD LIVE" : "OFFLINE"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(obd.isDemoMode || obd.isConnected ? accent : .secondary)
            }
            Spacer()
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { nightMode.toggle() }
            } label: {
                Image(systemName: nightMode ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(nightMode ? .yellow : accent)
                    .padding(9).flatCard(cornerRadius: 999)
            }.buttonStyle(.plain)

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { obd.toggleDemoMode() }
            } label: {
                HStack(spacing: 5) {
                    Circle().fill(obd.isDemoMode ? accent : .secondary.opacity(0.4)).frame(width: 7, height: 7)
                    Text("DEMO").font(.system(size: 10, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 11).padding(.vertical, 8).flatCard(cornerRadius: 999)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }

    // MARK: - Home (Portrait)

    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        Text(Date.now.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 40, weight: .regular, design: .rounded)).monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "car.side.fill").font(.system(size: 54)).foregroundStyle(.primary.opacity(0.75))
                }
                .padding(16).flatCard(cornerRadius: 22)

                HStack(spacing: 10) {
                    shortcut("Карты", icon: "map.fill") { selectedTab = 1 }
                    shortcut("Музыка", icon: "waveform") { selectedTab = 2 }
                    shortcut("Авто", icon: "waveform.path.ecg") { selectedTab = 3 }
                    shortcut("HUD", icon: "speedometer") { showHUD = true }
                }

                HStack(spacing: 6) {
                    ForEach(DriveProfile.allCases, id: \.self) { profile in
                        let active = obd.activeProfile == profile
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { obd.setProfile(profile) }
                        } label: {
                            Text(profile.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(Capsule().fill(active ? accent : Color.clear))
                                .foregroundStyle(active ? .white : .primary.opacity(0.72))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(4).flatCard(cornerRadius: 999)

                vehicleCard

                HStack(spacing: 10) {
                    infoCard("GPS скорость", value: "\(Int(gps.speedKmh)) км/ч", detail: gps.statusText, icon: "location.north.circle.fill")
                    infoCard("Расход / Запас", value: obd.instantFuelL100km.map { String(format: "%.1f л", $0) } ?? "—", detail: obd.estimatedRangeKm.map { "~\($0) км" } ?? "Бак 43 л", icon: "fuelpump.fill")
                }

                HStack(spacing: 10) {
                    Button { obd.toggleZeroToHundred() } label: {
                        infoCard("Разгон 0–100", value: obd.zeroToHundredResult.map { String(format: "%.2f с", $0) } ?? (obd.zeroToHundredRunning ? "Замер…" : "Старт"), detail: "Нажмите для замера", icon: "timer")
                    }.buttonStyle(.plain)
                    infoCard("Смесь STFT+LTFT", value: obd.stftPct != nil ? "OK" : "—", detail: obd.fuelTrimSummary, icon: "gauge.with.dots.needle.33percent")
                }

                Button { showSafety = true } label: {
                    Label("Безопасность за рулём", systemImage: "checkmark.shield")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                        .padding(.horizontal, 14).padding(.vertical, 8).flatCard(cornerRadius: 999)
                }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 24)
        }
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("СОСТОЯНИЕ АВТОМОБИЛЯ").font(.system(size: 10, weight: .bold)).tracking(0.8).foregroundStyle(.secondary)
                    Text(obd.isOverheating ? "Внимание: перегрев ОЖ!" : (obd.isConnected ? "Данные в реальном времени" : (obd.isDemoMode ? "Симуляция датчиков активна" : "Ожидание подключения OBD")))
                        .font(.system(size: 12)).foregroundStyle(obd.isOverheating ? .red : .secondary)
                }
                Spacer()
                Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "LIVE DEMO" : "IDLE"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(obd.isConnected || obd.isDemoMode ? accent : .secondary)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            HStack(spacing: 8) {
                ringMetric("ОЖ", value: obd.coolant.map { "\(Int($0))°C" } ?? "—", progress: ((obd.coolant ?? 0) - 40) / 80.0, icon: "thermometer.medium")
                ringMetric("Обороты", value: obd.rpm.map { "\(Int($0))" } ?? "—", progress: (obd.rpm ?? 0) / 7000.0, icon: "gauge.with.needle")
                ringMetric("Скорость", value: obd.speedKmh.map { "\(Int($0)) км/ч" } ?? "—", progress: (obd.speedKmh ?? 0) / 200.0, icon: "speedometer")
                ringMetric("Бортсеть", value: (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—", progress: ((obd.voltage ?? obd.adapterVoltage ?? 12) - 10) / 6.0, icon: "bolt.fill")
            }
            Divider()
            HStack(spacing: 8) {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
                Text(obd.statusText).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button {
                    if obd.isConnected {
                        obd.disconnect()
                    } else {
                        obd.startScan()
                        showDevicePicker = true
                    }
                } label: {
                    Text(obd.isConnected ? "ОТКЛ." : (obd.isScanning ? "ПОИСК…" : "НАЙТИ ELM"))
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(accent, in: Capsule()).foregroundStyle(.white)
                }.disabled(obd.isScanning)
            }
        }
        .padding(16).flatCard(cornerRadius: 24)
    }

    private func ringMetric(_ title: String, value: String, progress: Double, icon: String) -> some View {
        let clamped = min(max(progress, 0.08), 1.0)
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 5)
                Circle().trim(from: 0.14, to: 0.14 + 0.72 * clamped)
                    .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(90))
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(accent)
            }.frame(width: 50, height: 50)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
    }

    // MARK: - In-App Maps

    private var maps: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Поиск места или адреса…", text: $searchQuery)
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .onSubmit { performMapSearch(query: searchQuery) }
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                            searchResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .flatCard(cornerRadius: 14)

                Button {
                    performMapSearch(query: searchQuery)
                } label: {
                    if isSearchingMap {
                        ProgressView()
                            .frame(width: 40, height: 34)
                    } else {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 34)
                            .background(accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .buttonStyle(CarPlayPressStyle())
                .disabled(searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearchingMap)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    mapQuickButton("АЗС", icon: "fuelpump.fill", query: "АЗС")
                    mapQuickButton("Мойка", icon: "drop.fill", query: "Автомойка")
                    mapQuickButton("СТО", icon: "wrench.and.screwdriver.fill", query: "Автосервис")
                    mapQuickButton("Шиномонтаж", icon: "tirepressure", query: "Шиномонтаж")
                    mapQuickButton("Парковка", icon: "parkingsign.circle.fill", query: "Парковка")
                    Button {
                        openGoogleMaps(destination: selectedPlace)
                    } label: {
                        Label("Google", systemImage: "map.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.13, green: 0.48, blue: 0.95), in: Capsule())
                    }
                    .buttonStyle(CarPlayPressStyle())
                    if activeRoute != nil || !searchResults.isEmpty {
                        Button {
                            activeRoute = nil
                            selectedPlace = nil
                            searchResults = []
                            mapErrorText = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .flatCard(cornerRadius: 999)
                        }
                        .buttonStyle(CarPlayPressStyle())
                    }
                }
                .padding(.vertical, 1)
            }

            if let err = mapErrorText {
                Text(err)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ZStack(alignment: .bottom) {
                Map(position: $cameraPosition, selection: $selectedPlace) {
                    UserAnnotation()

                    ForEach(searchResults, id: \.self) { item in
                        Marker(item.name ?? "Место", coordinate: item.placemark.coordinate)
                            .tint(carPlayOrange)
                            .tag(item)
                    }

                    if let route = activeRoute {
                        MapPolyline(route.polyline)
                            .stroke(accent, lineWidth: 5)
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                    MapScaleView()
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                if let place = selectedPlace {
                    inAppRouteCard(for: place)
                        .padding(10)
                } else if let route = activeRoute {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Маршрут построен")
                                .font(.system(size: 12, weight: .bold))
                            Text(String(format: "%.1f км · ~%d мин", route.distance / 1000.0, max(1, Int(route.expectedTravelTime / 60.0))))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Закрыть") {
                            activeRoute = nil
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(carPlayOrange)
                    }
                    .padding(12)
                    .flatCard(cornerRadius: 16)
                    .padding(10)
                }
            }
            .padding(.bottom, 6)
        }
        .padding(.horizontal, 10)
    }

    private func inAppRouteCard(for place: MKMapItem) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name ?? "Выбранное место")
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                if let subtitle = place.placemark.title {
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Button {
                buildRoute(to: place)
            } label: {
                Label("Маршрут", systemImage: "car.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(CarPlayPressStyle())
        }
        .padding(12)
        .flatCard(cornerRadius: 16)
    }

    private func mapQuickButton(_ title: String, icon: String, query: String) -> some View {
        Button {
            searchQuery = query
            performMapSearch(query: query)
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .flatCard(cornerRadius: 999)
        }
        .buttonStyle(CarPlayPressStyle())
    }

    private func openGoogleMaps(destination: MKMapItem?) {
        if let dest = destination {
            let lat = dest.placemark.coordinate.latitude
            let lon = dest.placemark.coordinate.longitude
            if let url = URL(string: "comgooglemaps://?daddr=\(lat),\(lon)&directionsmode=driving"),
               UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
            if let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lon)&travelmode=driving") {
                UIApplication.shared.open(webURL)
            }
        } else {
            if let url = URL(string: "comgooglemaps://"), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
            if let webURL = URL(string: "https://www.google.com/maps") {
                UIApplication.shared.open(webURL)
            }
        }
    }

    private func openYandexAlice() {
        if let url = URL(string: "yandex://"), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
            return
        }
        if let webURL = URL(string: "https://ya.ru/") {
            UIApplication.shared.open(webURL)
        }
    }

    private func openYandexMaps(destination: MKMapItem?) {
        if let dest = destination {
            let lat = dest.placemark.coordinate.latitude
            let lon = dest.placemark.coordinate.longitude
            if let url = URL(string: "yandexmaps://maps.yandex.ru/?rtext=~\(lat),\(lon)&rtt=auto"),
               UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
            if let webURL = URL(string: "https://yandex.ru/maps/?rtext=~\(lat),\(lon)&rtt=auto") {
                UIApplication.shared.open(webURL)
            }
        } else {
            if let url = URL(string: "yandexmaps://"), UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                return
            }
            if let webURL = URL(string: "https://yandex.ru/maps/") {
                UIApplication.shared.open(webURL)
            }
        }
    }

    private func performMapSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isSearchingMap = true
        mapErrorText = nil
        activeRoute = nil

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        let center = gps.coordinate ?? CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183)
        request.region = MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12))

        MKLocalSearch(request: request).start { response, error in
            DispatchQueue.main.async {
                self.isSearchingMap = false
                if let error {
                    self.mapErrorText = "Не удалось найти: \(error.localizedDescription)"
                    return
                }
                let items = response?.mapItems ?? []
                self.searchResults = items
                if let first = items.first {
                    self.selectedPlace = first
                    self.cameraPosition = .region(
                        MKCoordinateRegion(
                            center: first.placemark.coordinate,
                            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                        )
                    )
                } else {
                    self.mapErrorText = "Ничего не найдено по запросу «\(trimmed)»"
                }
            }
        }
    }

    private func buildRoute(to destination: MKMapItem) {
        let request = MKDirections.Request()
        let startCoord = gps.coordinate ?? CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183)
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: startCoord))
        request.destination = destination
        request.transportType = .automobile

        mapErrorText = nil
        MKDirections(request: request).calculate { response, error in
            DispatchQueue.main.async {
                if let error {
                    self.mapErrorText = "Ошибка маршрута: \(error.localizedDescription)"
                    return
                }
                guard let route = response?.routes.first else {
                    self.mapErrorText = "Маршрут не найден"
                    return
                }
                self.activeRoute = route
                let rect = route.polyline.boundingMapRect
                self.cameraPosition = .rect(rect.insetBy(dx: -rect.size.width * 0.2, dy: -rect.size.height * 0.2))
            }
        }
    }

    // MARK: - Media (исправлена тёмная тема и вёрстка на iPhone 14 landscape)

    private func mediaView(isLandscape: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: isLandscape ? 12 : 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Медиасистема")
                            .font(.system(size: isLandscape ? 20 : 26, weight: .bold, design: .rounded))
                        Text(media.authStatusText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Источник", selection: $media.provider) {
                        ForEach(MediaPlayerManager.SourceProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: isLandscape ? 280 : 220)
                    .onChange(of: media.provider) { _, _ in media.syncNowPlaying() }
                }

                if isLandscape {
                    HStack(spacing: 24) {
                        fullArtworkCard(size: 168)
                        playerControlsColumn(isLandscape: true)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
                } else {
                    VStack(spacing: 18) {
                        fullArtworkCard(size: 240)
                        playerControlsColumn(isLandscape: false)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
                }
            }
            .padding(.horizontal, isLandscape ? 12 : 16)
            .padding(.bottom, isLandscape ? 12 : 28)
        }
    }

    private func fullArtworkCard(size: CGFloat) -> some View {
        ZStack {
            if let art = media.artwork {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: accent.opacity(media.isPlaying ? 0.45 : 0.15), radius: 22, y: 10)
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.98, green: 0.26, blue: 0.42), accent],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: media.provider == .yandexMusic ? "waveform.circle.fill" : "music.note")
                            .font(.system(size: size * 0.34, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                    )
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            }
        }
    }

    private func playerControlsColumn(isLandscape: Bool) -> some View {
        VStack(alignment: isLandscape ? .leading : .center, spacing: 14) {
            VStack(alignment: isLandscape ? .leading : .center, spacing: 4) {
                Text(media.title)
                    .font(.system(size: isLandscape ? 21 : 19, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(media.artist)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if media.provider == .systemMusic {
                VStack(spacing: 4) {
                    Slider(
                        value: Binding(
                            get: { media.currentTimeSec },
                            set: { media.seek(to: $0) }
                        ),
                        in: 0...max(1, media.durationSec)
                    )
                    .tint(accent)

                    HStack {
                        Text(formatTime(media.currentTimeSec))
                        Spacer()
                        Text(formatTime(media.durationSec))
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: isLandscape ? 32 : 28) {
                    Button { media.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 22))
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(CarPlayPressStyle())

                    Button { media.togglePlayPause() } label: {
                        Image(systemName: media.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 62))
                            .foregroundStyle(accent)
                            .scaleEffect(media.isPlaying ? 1.04 : 1.0)
                            .animation(.spring(response: 0.28, dampingFraction: 0.68), value: media.isPlaying)
                    }
                    .buttonStyle(CarPlayPressStyle(haptic: .medium))

                    Button { media.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 22))
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(CarPlayPressStyle())
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 12) {
                    Button { media.openYandexMusic() } label: {
                        Label("Моя волна", systemImage: "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(accent.gradient, in: Capsule())
                    }
                    .buttonStyle(CarPlayPressStyle(haptic: .medium))

                    Button { media.openYandexMusic(path: "chart") } label: {
                        Text("Чарты")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(CarPlayPressStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isLandscape ? .leading : .center)
    }

    private func formatTime(_ sec: Double) -> String {
        let s = max(0, Int(sec.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: - Diagnostics

    private var diagnostics: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    pageHeading("Диагностика", subtitle: "OBD-II · 15+ датчиков · Тест АКБ")
                    Button { showConsole = true } label: { Image(systemName: "terminal").padding(10).flatCard(cornerRadius: 12) }.buttonStyle(CarPlayPressStyle())
                }

                vehicleCard

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ТЕСТ ГЕНЕРАТОРА И АКБ").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        Spacer()
                        Button(obd.batteryTestRunning ? "Идёт замер…" : "Запустить тест") { obd.startBatteryTest() }
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(accent).disabled(obd.batteryTestRunning)
                    }
                    Text(obd.batteryTestResult).font(.system(size: 12, weight: .medium))
                }.padding(16).flatCard(cornerRadius: 22)

                if !obd.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ГРАФИКИ ОЖ И ОБОРОТОВ").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        Chart(obd.history) { s in LineMark(x: .value("t", s.time), y: .value("ОЖ", s.coolant)).foregroundStyle(.orange).interpolationMethod(.catmullRom) }.frame(height: 95)
                        Chart(obd.history) { s in
                            AreaMark(x: .value("t", s.time), y: .value("RPM", s.rpm)).foregroundStyle(accent.opacity(0.18))
                            LineMark(x: .value("t", s.time), y: .value("RPM", s.rpm)).foregroundStyle(accent).interpolationMethod(.catmullRom)
                        }.frame(height: 95)
                    }.padding(16).flatCard(cornerRadius: 22)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("ДАТЧИКИ ЭБУ").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    diagnosticRow("Температура ОЖ (0105)", obd.coolant.map { "\(Int($0)) °C" } ?? "—")
                    diagnosticRow("Обороты (010C)", obd.rpm.map { "\(Int($0)) об/мин" } ?? "—")
                    diagnosticRow("Скорость OBD (010D)", obd.speedKmh.map { "\(Int($0)) км/ч" } ?? "—")
                    diagnosticRow("Нагрузка двигателя (0104)", obd.engineLoadPct.map { String(format: "%.1f %%", $0) } ?? "—")
                    diagnosticRow("Дроссель TPS (0111)", obd.throttlePct.map { String(format: "%.1f %%", $0) } ?? "—")
                    diagnosticRow("Воздух IAT (010F)", obd.intakeTempC.map { "\(Int($0)) °C" } ?? "—")
                    diagnosticRow("Давление MAP (010B)", obd.mapKpa.map { "\(Int($0)) кПа" } ?? "—")
                    diagnosticRow("УОЗ (010E)", obd.timingAdvanceDeg.map { String(format: "%.1f°", $0) } ?? "—")
                    diagnosticRow("MAF (0110)", obd.mafGs.map { String(format: "%.2f г/с", $0) } ?? "—")
                    diagnosticRow("STFT (0106)", obd.stftPct.map { String(format: "%.1f %%", $0) } ?? "—")
                    diagnosticRow("LTFT (0107)", obd.ltftPct.map { String(format: "%.1f %%", $0) } ?? "—")
                    diagnosticRow("Топливо (012F)", obd.fuelLevelPct.map { "\(Int($0)) %" } ?? "—")
                    diagnosticRow("Время работы (011F)", obd.runTimeSec.map { "\($0 / 60)м \($0 % 60)с" } ?? "—")
                    diagnosticRow("Напряжение ЭБУ (0142)", obd.voltage.map { String(format: "%.2f V", $0) } ?? "—")
                    diagnosticRow("Напряжение адаптера (ATRV)", obd.adapterVoltage.map { String(format: "%.2f V", $0) } ?? "—")
                }.padding(16).flatCard(cornerRadius: 22)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ПОЕЗДКА И СТАТИСТИКА").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        Spacer()
                        Button("Сбросить") { obd.resetTripStats() }.font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
                    }
                    diagnosticRow("Пробег за поездку", String(format: "%.2f км", obd.tripDistanceKm))
                    diagnosticRow("Макс. скорость", "\(Int(obd.tripMaxSpeed)) км/ч")
                    diagnosticRow("Макс. обороты", "\(Int(obd.tripMaxRpm)) RPM")
                    diagnosticRow("Макс. ОЖ", "\(Int(obd.tripMaxCoolant)) °C")
                    diagnosticRow("Мин. напряжение", obd.tripMinVoltage < 90 ? String(format: "%.2f V", obd.tripMinVoltage) : "—")
                }.padding(16).flatCard(cornerRadius: 22)

                // 10 новых практичных авто-функций
                VStack(alignment: .leading, spacing: 12) {
                    Text("ИНСТРУМЕНТЫ ВОДИТЕЛЯ (10 ФУНКЦИЙ)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)

                    // 1. Парковочный маяк (Где моя машина)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("1. Где моя машина", systemImage: "parkingsign.circle.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(parkingLat != 0 ? String(format: "Сохранено: %.5f, %.5f", parkingLat, parkingLon) : "Точка не сохранена")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Запомнить") {
                            if let c = gps.coordinate {
                                parkingLat = c.latitude
                                parkingLon = c.longitude
                                parkingNote = Date.now.formatted(date: .omitted, time: .shortened)
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        if parkingLat != 0 {
                            Button("Найти") {
                                if let url = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(parkingLat),\(parkingLon)&travelmode=walking") {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                        }
                    }

                    Divider()

                    // 2. Калькулятор стоимости поездки
                    HStack(spacing: 8) {
                        Label("2. Стоимость поездки", systemImage: "rublesign.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        let dist = Double(costKmInput.replacingOccurrences(of: ",", with: ".")) ?? 100
                        let cons = obd.instantFuelL100km ?? 8.2
                        let cost = (dist / 100.0) * cons * fuelPriceRub
                        TextField("км", text: $costKmInput)
                            .keyboardType(.decimalPad)
                            .frame(width: 48)
                            .textFieldStyle(.roundedBorder)
                        Text(String(format: "%.0f ₽", cost))
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                    }

                    // 3. Цена бензина
                    HStack {
                        Label("3. Цена бензина", systemImage: "fuelpump.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Text(String(format: "%.1f ₽/л", fuelPriceRub))
                            .font(.system(size: 12, weight: .semibold))
                        Stepper("", value: $fuelPriceRub, in: 40...90, step: 0.5)
                            .labelsHidden()
                    }

                    Divider()

                    // 4. Журнал заправок (быстрое добавление)
                    HStack(spacing: 8) {
                        Label("4. Заправка (л)", systemImage: "drop.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        TextField("л", text: $refuelLitersInput)
                            .keyboardType(.decimalPad)
                            .frame(width: 48)
                            .textFieldStyle(.roundedBorder)
                        Button("Записать") {
                            let stamp = Date.now.formatted(date: .numeric, time: .shortened)
                            let liters = Double(refuelLitersInput.replacingOccurrences(of: ",", with: ".")) ?? 0
                            let sum = liters * fuelPriceRub
                            let entry = "\(stamp): \(refuelLitersInput) л (\(Int(sum)) ₽)"
                            refuelLogText = refuelLogText.isEmpty ? entry : entry + "\n" + refuelLogText
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                    }
                    if !refuelLogText.isEmpty {
                        Text(refuelLogText.split(separator: "\n").prefix(2).joined(separator: "\n"))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    // 5. Предупреждение о превышении скорости
                    HStack {
                        Label("5. Лимит скорости", systemImage: "speedometer")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        let cur = Int((obd.speedKmh ?? gps.speedKmh).rounded())
                        Text("\(Int(speedLimitKmh)) км/ч")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Double(cur) > speedLimitKmh ? .red : .primary)
                        Stepper("", value: $speedLimitKmh, in: 40...160, step: 10)
                            .labelsHidden()
                    }

                    // 6. Контроль давления в шинах (ручной чек-лист)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("6. Давление в шинах (бар)", systemImage: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 12, weight: .bold))
                        HStack(spacing: 8) {
                            TextField("ПЛ", text: $tireFL).textFieldStyle(.roundedBorder)
                            TextField("ПП", text: $tireFR).textFieldStyle(.roundedBorder)
                            TextField("ЗЛ", text: $tireRL).textFieldStyle(.roundedBorder)
                            TextField("ЗП", text: $tireRR).textFieldStyle(.roundedBorder)
                        }
                        .font(.system(size: 11, design: .monospaced))
                    }

                    Divider()

                    // 7. Таймер поездки
                    HStack {
                        Label("7. Таймер поездки", systemImage: "timer")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Button(tripTimerRunning ? "Стоп" : "Старт") {
                            if tripTimerRunning {
                                tripTimerRunning = false
                            } else {
                                tripStartDate = Date()
                                tripTimerRunning = true
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(tripTimerRunning ? .red : .green)
                    }

                    // 8. Фонарик (осмотр под капотом) + 9. SOS + 10. Чек-лист перед выездом
                    HStack(spacing: 8) {
                        Button {
                            flashlightOn.toggle()
                            toggleTorch(on: flashlightOn)
                        } label: {
                            Label("8. Фонарик", systemImage: flashlightOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(flashlightOn ? .orange : .gray)

                        Button {
                            if let url = URL(string: "tel://112") {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Label("9. SOS 112", systemImage: "phone.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)

                        Button {
                            UIPasteboard.general.string = "VAZ-2114 M73\nОЖ: \(obd.coolant.map { "\(Int($0))°C" } ?? "—")\nАКБ: \((obd.voltage ?? obd.adapterVoltage).map { String(format: "%.2fV", $0) } ?? "—")\nШины: \(tireFL)/\(tireFR)/\(tireRL)/\(tireRR)"
                        } label: {
                            Label("10. Отчёт", systemImage: "doc.on.doc.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(16)
                .flatCard(cornerRadius: 22)

                // 20 дополнительных функций (11–30)
                VStack(alignment: .leading, spacing: 12) {
                    Text("РАСШИРЕННЫЕ ФУНКЦИИ АВТО (11–30)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)

                    // 11. Ресурс масла
                    HStack {
                        Label("11. Остаток до замены масла", systemImage: "drop.triangle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        let leftOil = max(0, oilChangeIntervalKm - (obd.odometerKm - lastOilKm))
                        Text("\(leftOil) км")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(leftOil < 1000 ? .orange : .green)
                        Button("Сброс") { lastOilKm = obd.odometerKm }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                    }

                    // 12. Ресурс ремня ГРМ
                    HStack {
                        Label("12. Ремень ГРМ (40 000 км)", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        let leftBelt = max(0, 40000 - (obd.odometerKm - timingBeltLastKm))
                        Text("\(leftBelt) км")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(leftBelt < 5000 ? .red : .primary)
                        Button("Заменил") { timingBeltLastKm = obd.odometerKm }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                    }

                    // 13. Ресурс свечей зажигания
                    HStack {
                        Label("13. Свечи зажигания (20 000 км)", systemImage: "bolt.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        let leftPlugs = max(0, 20000 - (obd.odometerKm - sparkPlugsLastKm))
                        Text("\(leftPlugs) км")
                            .font(.system(size: 12, weight: .bold))
                        Button("Заменил") { sparkPlugsLastKm = obd.odometerKm }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                    }

                    Divider()

                    // 14. Учёт всех расходов на авто
                    HStack(spacing: 8) {
                        Label("14. Расходы (₽)", systemImage: "banknote.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Text(String(format: "%.0f ₽", expensesTotalRub))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accent)
                        TextField("₽", text: $expenseInputRub)
                            .keyboardType(.decimalPad)
                            .frame(width: 58)
                            .textFieldStyle(.roundedBorder)
                        Button("+") {
                            let val = Double(expenseInputRub.replacingOccurrences(of: ",", with: ".")) ?? 0
                            expensesTotalRub += max(0, val)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                    }

                    // 15. Счётчик моек
                    HStack {
                        Label("15. Счётчик моек", systemImage: "bubbles.and.sparkles.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        Text("\(washCount) раз")
                            .font(.system(size: 12, weight: .bold))
                        Button("+1 мойка") { washCount += 1 }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                    }

                    // 16. Зимний режим (индикатор прогрева)
                    Toggle(isOn: $winterMode) {
                        Label("16. Зимний режим (прогрев до \(Int(warmUpTargetC))°C)", systemImage: "snowflake")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .tint(.cyan)

                    if winterMode {
                        HStack {
                            Text("Порог готовности ОЖ: \(Int(warmUpTargetC))°C")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Slider(value: $warmUpTargetC, in: 40...85, step: 5)
                                .tint(.cyan)
                        }
                    }

                    Divider()

                    // 17. Калькулятор времени в пути
                    HStack(spacing: 6) {
                        Label("17. Время в пути", systemImage: "clock.fill")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        TextField("км", text: $routeDistInput)
                            .keyboardType(.decimalPad)
                            .frame(width: 48)
                            .textFieldStyle(.roundedBorder)
                        TextField("км/ч", text: $avgSpeedInput)
                            .keyboardType(.decimalPad)
                            .frame(width: 48)
                            .textFieldStyle(.roundedBorder)
                        let d = Double(routeDistInput.replacingOccurrences(of: ",", with: ".")) ?? 240
                        let s = max(1, Double(avgSpeedInput.replacingOccurrences(of: ",", with: ".")) ?? 75)
                        let h = d / s
                        Text(String(format: "%.1f ч", h))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accent)
                    }

                    // 18. Расширенная оценка здоровья АКБ
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("18. Здоровье АКБ", systemImage: "battery.100percent")
                                .font(.system(size: 12, weight: .bold))
                            Text(batteryHealthText)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Оценить") {
                            let v = obd.voltage ?? obd.adapterVoltage ?? 0
                            if v == 0 {
                                batteryHealthText = "Нет данных напряжения"
                            } else if v >= 13.8 {
                                batteryHealthText = String(format: "%.2fV — генератор в норме", v)
                            } else if v >= 12.4 {
                                batteryHealthText = String(format: "%.2fV — АКБ заряжен", v)
                            } else {
                                batteryHealthText = String(format: "%.2fV — низкий заряд!", v)
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                    }

                    // 19. Быстрая диагностика по оборотам/ОЖ
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("19. Экспресс-проверка ЭБУ", systemImage: "stethoscope")
                                .font(.system(size: 12, weight: .bold))
                            Text(checkEngineHint)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Проверить") {
                            let c = obd.coolant ?? 0
                            let r = obd.rpm ?? 0
                            if c > 100 {
                                checkEngineHint = "Риск перегрева! Проверьте вентилятор."
                            } else if r > 1200 && c > 75 {
                                checkEngineHint = "Повышенный ХХ — проверьте РХХ/подсос."
                            } else if !obd.dtcCodes.isEmpty {
                                checkEngineHint = "Есть ошибки DTC (\(obd.dtcCodes.count))."
                            } else {
                                checkEngineHint = "Показатели в пределах нормы."
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.bordered)
                    }

                    Divider()

                    // 20. VIN-номер (копирование в 1 тап)
                    HStack {
                        Label("20. VIN", systemImage: "barcode")
                            .font(.system(size: 12, weight: .bold))
                        TextField("VIN", text: $vinText)
                            .font(.system(size: 11, design: .monospaced))
                            .textFieldStyle(.roundedBorder)
                        Button("Копия") { UIPasteboard.general.string = vinText }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.bordered)
                    }

                    // 21. Дата окончания ОСАГО
                    HStack {
                        Label("21. ОСАГО до", systemImage: "shield.lefthalf.filled")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        TextField("ГГГГ-ММ-ДД", text: $insuranceDateText)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 110)
                            .textFieldStyle(.roundedBorder)
                    }

                    // 22. Плотность антифриза (заметка)
                    HStack {
                        Label("22. Антифриз", systemImage: "thermometer.snowflake")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        TextField("Статус", text: $antiFreezeCheck)
                            .font(.system(size: 11))
                            .frame(width: 130)
                            .textFieldStyle(.roundedBorder)
                    }

                    // 23. Тормозная жидкость
                    HStack {
                        Label("23. Тормозная жидкость", systemImage: "exclamationmark.brakesignal")
                            .font(.system(size: 12, weight: .bold))
                        Spacer()
                        TextField("Дата", text: $brakeFluidDate)
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 110)
                            .textFieldStyle(.roundedBorder)
                    }

                    Divider()

                    // 24–27. Чек-лист перед дальней дорогой
                    VStack(alignment: .leading, spacing: 6) {
                        Text("24–27. ЧЕК-ЛИСТ ПЕРЕД ВЫЕЗДОМ")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Toggle("Свет", isOn: $checklistLights).toggleStyle(.button).tint(.green)
                            Toggle("Масло", isOn: $checklistOil).toggleStyle(.button).tint(.green)
                            Toggle("Шины", isOn: $checklistTires).toggleStyle(.button).tint(.green)
                            Toggle("Омыватель", isOn: $checklistWasher).toggleStyle(.button).tint(.green)
                        }
                        .font(.system(size: 11, weight: .semibold))
                    }

                    // 28. Заметка водителя (код краски, размеры шин, запчасти)
                    VStack(alignment: .leading, spacing: 4) {
                        Label("28. Заметка по авто", systemImage: "note.text")
                            .font(.system(size: 12, weight: .bold))
                        TextField("Например: ремень Gates, масло 5W-40…", text: $carNoteText)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11))
                    }

                    // 29. Координаты для эвакуатора + 30. Кнопка экстренного копирования локации
                    HStack(spacing: 8) {
                        Button {
                            if let c = gps.coordinate {
                                let txt = String(format: "Моё авто: https://maps.google.com/?q=%.6f,%.6f", c.latitude, c.longitude)
                                UIPasteboard.general.string = txt
                                altitudeText = "Скопировано!"
                            } else {
                                altitudeText = "Нет GPS"
                            }
                        } label: {
                            Label("29. Координаты", systemImage: "location.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)

                        Button {
                            UIPasteboard.general.string = "VAZ-2114 M73 · VIN: \(vinText)\nОСАГО до: \(insuranceDateText)\nРасходы: \(Int(expensesTotalRub)) ₽\nМойки: \(washCount)\nЗаметка: \(carNoteText)"
                        } label: {
                            Label("30. Полный паспорт", systemImage: "person.text.rectangle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered)
                    }
                    if altitudeText != "—" {
                        Text(altitudeText)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .flatCard(cornerRadius: 22)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("КОДЫ ОШИБОК (DTC)").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        Spacer()
                        Button("Считать") { obd.readDTCs() }.font(.system(size: 11, weight: .semibold))
                        Button("Сбросить") { obd.clearDTCs() }.font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                    }
                    if obd.dtcCodes.isEmpty {
                        Text("Ошибок не обнаружено").font(.system(size: 12)).foregroundStyle(.secondary)
                    } else {
                        ForEach(obd.dtcCodes) { item in
                            HStack(alignment: .top) {
                                Text(item.code).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.orange)
                                Text(item.description).font(.system(size: 12))
                            }
                        }
                    }
                }.padding(16).flatCard(cornerRadius: 22)
            }.padding(.horizontal, 14).padding(.bottom, 24)
        }
    }

    // MARK: - Settings

    private var settings: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeading("Настройки и ТО", subtitle: "VAZ DRIVE · v1.7")
                VStack(spacing: 0) {
                    settingRow("Демо-режим", detail: obd.isDemoMode ? "Включён (эмуляция M73)" : "Выключен", icon: "sparkles") { obd.toggleDemoMode() }
                    Divider()
                    settingRow("Ночной антиблик", detail: nightMode ? "Тёмная тема включена" : "Светлая тема Apple", icon: nightMode ? "moon.fill" : "sun.max.fill") { nightMode.toggle() }
                    Divider()
                    settingRow("Консоль ELM327", detail: "Лог и ручные AT-команды", icon: "terminal") { showConsole = true }
                    Divider()
                    settingRow("Экспорт CSV лога", detail: "Скопировать телеметрию в буфер", icon: "doc.on.doc") { UIPasteboard.general.string = obd.exportCSV() }
                }.padding(.horizontal, 15).flatCard(cornerRadius: 22)

                VStack(alignment: .leading, spacing: 10) {
                    Text("ПОРОГИ ТРЕВОГ").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    HStack { Text("Перегрев ОЖ"); Spacer(); Text("\(Int(obd.overheatThreshold)) °C").monospacedDigit() }.font(.system(size: 12))
                    Slider(value: $obd.overheatThreshold, in: 90...108, step: 1).tint(accent)
                    Toggle("Автопереподключение BLE", isOn: $obd.autoReconnect).font(.system(size: 12)).tint(accent)
                }.padding(16).flatCard(cornerRadius: 22)

                VStack(alignment: .leading, spacing: 10) {
                    Text("ТРЕКЕР ТО (ОДОМЕТР \(obd.odometerKm) КМ)").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                    ForEach(obd.maintenanceItems) { item in
                        let left = max(0, item.intervalKm - (obd.odometerKm - item.lastDoneKm))
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.system(size: 13, weight: .semibold))
                                Text("Осталось ~\(left) км").font(.system(size: 11)).foregroundStyle(left < 1000 ? .orange : .secondary)
                            }
                            Spacer()
                            Button("Готово") { obd.markMaintenanceDone(item) }.font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
                        }
                    }
                }.padding(16).flatCard(cornerRadius: 22)
            }.padding(.horizontal, 14).padding(.bottom, 24)
        }
    }

    private var consoleSheet: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    TextField("Команда (например ATRV)", text: $customCommand).textFieldStyle(.roundedBorder)
                    Button("Отправить") { obd.sendRawCommand(customCommand) }.buttonStyle(.borderedProminent).tint(accent)
                }.padding(.horizontal)
                List(obd.consoleLogs.reversed(), id: \.self) { line in Text(line).font(.system(size: 11, design: .monospaced)) }
            }
            .navigationTitle("Консоль ELM327")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { showConsole = false } } }
        }
    }

    private func shortcut(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(accent)
                Text(title).font(.system(size: 11, weight: .semibold))
            }.frame(maxWidth: .infinity, minHeight: 74).flatCard(cornerRadius: 18)
        }.buttonStyle(.plain)
    }

    private func infoCard(_ title: String, value: String, detail: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
                Text(value).font(.system(size: 14, weight: .bold))
                Text(detail).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }.padding(13).flatCard(cornerRadius: 20)
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 26, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
        }
    }

    private func settingRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(accent).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.tertiary)
            }.padding(.vertical, 13)
        }.buttonStyle(.plain)
    }

    private func toggleTorch(on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        } catch {
            // ignore hardware lock error
        }
    }

}
