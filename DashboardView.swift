import SwiftUI
import MapKit
import Charts

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @EnvironmentObject private var media: MediaPlayerManager
    @EnvironmentObject private var gps: GPSLocationManager
    @AppStorage("vazdrive.nightMode") private var nightMode = false

    @State private var selectedTab = 0
    @State private var showSafety = false
    @State private var showHUD = false
    @State private var showConsole = false
    @State private var customCommand = "ATRV"

    // Внутренний поиск и маршруты на карте
    @State private var searchQuery = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var selectedPlace: MKMapItem?
    @State private var activeRoute: MKRoute?
    @State private var isSearchingMap = false
    @State private var mapErrorText: String?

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
                    carPlayLandscapeRoot
                        .preferredColorScheme(.dark)
                } else {
                    portraitTabRoot
                        .preferredColorScheme(nightMode ? .dark : .light)
                }
            }
        }
        .tint(accent)
        .onAppear { gps.requestAndStart() }
        .fullScreenCover(isPresented: $showHUD) {
            HUDClusterView().environmentObject(obd).environmentObject(gps)
        }
        .sheet(isPresented: $showConsole) { consoleSheet }
        .alert("Безопасность", isPresented: $showSafety) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text("Используйте приложение только на стоянке. Не отвлекайтесь от дороги во время движения.")
        }
    }

    // MARK: - Portrait Root (прежний интерфейс)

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
                mediaView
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

    private var carPlayLandscapeRoot: some View {
        let bg = Color(red: 0.04, green: 0.045, blue: 0.055)
        return ZStack {
            bg.ignoresSafeArea()

            HStack(spacing: 12) {
                // Левый вертикальный Dock в стиле Apple CarPlay
                carPlayDock
                    .frame(width: 72)

                // Основная рабочая область
                Group {
                    switch selectedTab {
                    case 0:
                        carPlayHomeGrid
                    case 1:
                        maps
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    case 2:
                        mediaView
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    case 3:
                        diagnostics
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    default:
                        settings
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
    }

    private var carPlayDock: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text(Date.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                HStack(spacing: 3) {
                    Circle()
                        .fill(obd.isConnected ? Color.green : (obd.isDemoMode ? carPlayOrange : Color.gray))
                        .frame(width: 6, height: 6)
                    Text(obd.isConnected ? "OBD" : (obd.isDemoMode ? "DEMO" : "OFF"))
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(.top, 6)

            Spacer(minLength: 4)

            carPlayDockButton(icon: "gauge.with.needle.fill", tint: carPlayOrange, isActive: false) {
                showHUD = true
            }
            carPlayDockButton(icon: "map.fill", tint: Color(red: 0.20, green: 0.72, blue: 0.45), isActive: selectedTab == 1) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selectedTab = 1 }
            }
            carPlayDockButton(icon: "music.note", tint: Color(red: 0.96, green: 0.25, blue: 0.36), isActive: selectedTab == 2) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selectedTab = 2 }
            }
            carPlayDockButton(icon: "waveform.path.ecg", tint: accent, isActive: selectedTab == 3) {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { selectedTab = 3 }
            }

            Spacer(minLength: 4)

            // Кнопка возврата на сетку CarPlay
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    selectedTab = (selectedTab == 0) ? 4 : 0
                }
            } label: {
                Image(systemName: selectedTab == 0 ? "slider.horizontal.3" : "square.grid.2x2.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(selectedTab == 0 ? 0.12 : 0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 6)
        }
        .frame(maxHeight: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }

    private func carPlayDockButton(icon: String, tint: Color, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isActive ? tint : tint.opacity(0.82))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(isActive ? Color.white.opacity(0.9) : Color.clear, lineWidth: 2)
                )
        }
        .buttonStyle(.plain)
    }

    private var carPlayHomeGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
        let speedText = "\(Int((obd.speedKmh ?? gps.speedKmh).rounded())) км/ч"
        let coolantText = obd.coolant.map { "\(Int($0))°C" } ?? "—"
        let voltText = (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—"
        let dtcSubtitle = obd.dtcCodes.isEmpty ? "Ошибок: 0" : "Ошибок: \(obd.dtcCodes.count)"

        return VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                carPlayTile(title: "HUD Спидометр", subtitle: "\(speedText) · \(obd.estimatedGear)", icon: "speedometer", color: carPlayOrange) {
                    showHUD = true
                }
                carPlayTile(title: "Навигация", subtitle: activeRoute != nil ? "Маршрут активен" : gps.statusText, icon: "map.fill", color: Color(red: 0.20, green: 0.72, blue: 0.45)) {
                    selectedTab = 1
                }
                carPlayTile(title: "Музыка", subtitle: media.provider == .yandexMusic ? "Яндекс Музыка" : media.title, icon: "waveform", color: Color(red: 0.96, green: 0.25, blue: 0.36)) {
                    selectedTab = 2
                }
                carPlayTile(title: "Диагностика", subtitle: "\(dtcSubtitle) · \(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFF"))", icon: "engine.combustion.fill", color: carPlayOrange) {
                    selectedTab = 3
                }
                carPlayTile(title: "Бортсеть & АКБ", subtitle: "\(voltText) · \(obd.isVoltageAlert ? "Тревога!" : "Норма")", icon: "battery.100percent.bolt", color: Color(red: 0.95, green: 0.55, blue: 0.12)) {
                    selectedTab = 3
                }
                carPlayTile(title: "Разгон 0–100", subtitle: obd.zeroToHundredResult.map { String(format: "%.2f с", $0) } ?? (obd.zeroToHundredRunning ? "Замер…" : "Старт"), icon: "timer", color: Color(red: 0.45, green: 0.50, blue: 0.58)) {
                    obd.toggleZeroToHundred()
                }
                carPlayTile(title: "Телеметрия M73", subtitle: "ОЖ \(coolantText) · TPS \(obd.throttlePct.map { "\(Int($0))%" } ?? "—")", icon: "thermometer.medium", color: accent) {
                    selectedTab = 3
                }
                carPlayTile(title: "Настройки ТО", subtitle: "\(obd.odometerKm) км", icon: "wrench.and.screwdriver.fill", color: Color(red: 0.32, green: 0.36, blue: 0.42)) {
                    selectedTab = 4
                }
            }
            .frame(maxHeight: .infinity)

            // Нижняя строка быстрого управления в стиле CarPlay
            HStack(spacing: 10) {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { obd.toggleDemoMode() }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(obd.isDemoMode ? carPlayOrange : .white.opacity(0.35))
                            .frame(width: 8, height: 8)
                        Text(obd.isDemoMode ? "DEMO M73 ВКЛ" : "ВКЛЮЧИТЬ DEMO")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                ForEach(DriveProfile.allCases, id: \.self) { profile in
                    let active = obd.activeProfile == profile
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { obd.setProfile(profile) }
                    } label: {
                        Text(profile.rawValue)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(active ? .white : .white.opacity(0.65))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(active ? carPlayOrange : Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text("ВАЗ 2114 · M73 · \(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFFLINE"))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(obd.isConnected || obd.isDemoMode ? carPlayOrange : .white.opacity(0.55))
            }
            .padding(.horizontal, 4)
        }
    }

    private func carPlayTile(title: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(color.opacity(0.22))
                        .frame(width: 58, height: 58)
                    Image(systemName: icon)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(color)
                }
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.11), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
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
                    obd.isConnected ? obd.disconnect() : obd.startScan()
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

    // MARK: - In-App Maps (поиск, метки и маршруты полностью внутри приложения)

    private var maps: some View {
        VStack(spacing: 10) {
            // Строка поиска внутри приложения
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
                .padding(.vertical, 9)
                .flatCard(cornerRadius: 14)

                Button {
                    performMapSearch(query: searchQuery)
                } label: {
                    if isSearchingMap {
                        ProgressView()
                            .frame(width: 40, height: 36)
                    } else {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 36)
                            .background(accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .buttonStyle(.plain)
                .disabled(searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearchingMap)
            }

            // Быстрый поиск по категориям прямо внутри карты
            HStack(spacing: 8) {
                mapQuickButton("АЗС", icon: "fuelpump.fill", query: "АЗС")
                mapQuickButton("Мойка", icon: "drop.fill", query: "Автомойка")
                mapQuickButton("СТО", icon: "wrench.and.screwdriver.fill", query: "Автосервис")
                if activeRoute != nil || !searchResults.isEmpty {
                    Button {
                        activeRoute = nil
                        selectedPlace = nil
                        searchResults = []
                        mapErrorText = nil
                    } label: {
                        Label("Сброс", systemImage: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .flatCard(cornerRadius: 14)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let err = mapErrorText {
                Text(err)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Карта с метками и маршрутом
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
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Нижняя карточка выбранной точки или активного маршрута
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
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 14)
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
            .buttonStyle(.plain)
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
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .flatCard(cornerRadius: 14)
        }
        .buttonStyle(.plain)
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

    // MARK: - Media

    private var mediaView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeading("Медиасистема", subtitle: media.authStatusText)
                Picker("Источник", selection: $media.provider) {
                    ForEach(MediaPlayerManager.SourceProvider.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .pickerStyle(.segmented)
                .onChange(of: media.provider) { _, _ in media.syncNowPlaying() }

                VStack(spacing: 16) {
                    if let art = media.artwork {
                        Image(uiImage: art).resizable().aspectRatio(contentMode: .fill).frame(width: 112, height: 112).clipShape(RoundedRectangle(cornerRadius: 20))
                    } else {
                        Image(systemName: media.provider == .yandexMusic ? "waveform.circle.fill" : "music.note").font(.system(size: 62)).foregroundStyle(accent)
                    }
                    VStack(spacing: 4) {
                        Text(media.title).font(.system(size: 17, weight: .bold))
                        Text(media.artist).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if media.provider == .yandexMusic {
                        HStack(spacing: 10) {
                            Button { media.openYandexMusic() } label: {
                                Label("Моя волна", systemImage: "play.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 16).padding(.vertical, 11).background(accent, in: Capsule())
                            }
                            Button { media.openYandexMusic(path: "chart") } label: {
                                Text("Чарты").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 16).padding(.vertical, 11).flatCard(cornerRadius: 999)
                            }
                        }
                    } else {
                        HStack(spacing: 24) {
                            Button { media.previousTrack() } label: { Image(systemName: "backward.fill").font(.system(size: 20)) }
                            Button { media.togglePlayPause() } label: { Image(systemName: media.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 52)).foregroundStyle(accent) }
                            Button { media.nextTrack() } label: { Image(systemName: "forward.fill").font(.system(size: 20)) }
                        }.buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity).padding(24).flatCard(cornerRadius: 24)
            }.padding(.horizontal, 16).padding(.bottom, 24)
        }
    }

    // MARK: - Diagnostics

    private var diagnostics: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    pageHeading("Диагностика", subtitle: "OBD-II · 15+ датчиков · Тест АКБ")
                    Button { showConsole = true } label: { Image(systemName: "terminal").padding(10).flatCard(cornerRadius: 12) }.buttonStyle(.plain)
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
            }.padding(.horizontal, 16).padding(.bottom, 24)
        }
    }

    // MARK: - Settings

    private var settings: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeading("Настройки и ТО", subtitle: "VAZ DRIVE · v1.6")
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
            }.padding(.horizontal, 16).padding(.bottom, 24)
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
}
