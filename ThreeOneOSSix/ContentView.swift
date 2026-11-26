import SwiftUI
import UIKit
import CryptoKit

struct ContentView: View {
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var repositoryStore: PackageRepositoryStore
    @AppStorage("robo.activated") private var activated = false
    @AppStorage("robo.maskedKey") private var maskedKey = ""
    @AppStorage("robo.expiresAt") private var expiresAtString = ""
    @State private var selectedTab = 0

    var body: some View {
        Group {
            if activated {
                mainTabs
            } else {
                KeyActivationView {
                    activated = true
                }
            }
        }
        .tint(RoboTheme.red)
        .preferredColorScheme(nil)
    }

    private var mainTabs: some View {
        TabView(selection: $selectedTab) {
            FunctionsView()
                .tabItem { Label("Functions", systemImage: "square.grid.2x2.fill") }
                .tag(0)

            AccountView(
                maskedKey: maskedKey,
                expiresAtString: expiresAtString,
                onSignOut: {
                    activated = false
                    maskedKey = ""
                    expiresAtString = ""
                }
            )
            .tabItem { Label("Account", systemImage: "person.crop.circle") }
            .tag(1)

            LogsBackgroundView()
                .tabItem { Label("Logs", systemImage: "text.alignleft") }
                .tag(2)
        }
    }
}

// MARK: - Theme

private enum RoboTheme {
    static let red = Color(red: 0.95, green: 0.04, blue: 0.10)
    static let green = Color.green
}

private struct StarField: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 0.05)) { timeline in
                Canvas { context, size in
                    let seed = Int(timeline.date.timeIntervalSince1970 * 10) % 240
                    let count = 52
                    for index in 0..<count {
                        let xSeed = CGFloat((index * 47 + seed * 3) % 997) / 997
                        let baseY = CGFloat((index * 83) % 1200) / 1200
                        let speed = CGFloat((index % 5) + 1) / 5
                        let y = ((baseY + (reduceMotion ? 0 : phaseOffset(index: index, speed: speed)))
                            .truncatingRemainder(dividingBy: 1)) * size.height
                        let point = CGPoint(x: xSeed * size.width, y: y)
                        let radius: CGFloat = index % 7 == 0 ? 1.5 : 0.8
                        let rect = CGRect(x: point.x, y: point.y, width: radius, height: radius)
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color((colorScheme == .dark ? Color.white : Color.black).opacity(0.38))
                        )
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { phase = true }
        .accessibilityHidden(true)
    }

    private func phaseOffset(index: Int, speed: CGFloat) -> CGFloat {
        phase ? CGFloat(index % 13) * 0.003 * speed : 0
    }
}

private struct TransparentBanner<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.clear)
            content()
        }
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.primary.opacity(0.07), lineWidth: 0.6)
        )
    }
}

// MARK: - Functions

private struct FunctionsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var repositoryStore: PackageRepositoryStore
    @State private var selectedProject: PatchProject?

    var body: some View {
        NavigationStack {
            ZStack {
                background
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        bannerPlaceholder
                        Text("SELECT APP")
                            .font(.caption.weight(.bold))
                            .tracking(1.4)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        appList
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                }
            }
            .navigationTitle("Functions")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedProject) { project in
                PatchDetailView(project: project)
            }
        }
    }

    private var background: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            StarField().ignoresSafeArea()
        }
    }

    private var bannerPlaceholder: some View {
        TransparentBanner {
            Color.clear
                .frame(height: 190)
                .overlay(alignment: .center) {
                    EmptyView()
                }
        }
        .frame(height: 190)
        .accessibilityLabel("Banner video area")
    }

    private var appList: some View {
        VStack(spacing: 12) {
            // Online catalog-backed apps are represented by repository games when available.
            // Local patch projects remain available without inventing an API response.
            let projects = patchStore.items.compactMap(\.project)
            if projects.isEmpty {
                TransparentBanner {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("No apps available")
                            .font(.headline)
                        Text("Online app information will appear here when the catalog is available.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                }
            } else {
                ForEach(groupedApps(from: projects), id: \.id) { app in
                    Button {
                        selectedProject = app.project
                    } label: {
                        HStack(spacing: 14) {
                            AppIconView(bundleID: app.bundleID)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(app.name)
                                    .font(.headline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(app.description)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                    }
                    .buttonStyle(.plain)
                    .background(Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(.primary.opacity(0.07), lineWidth: 0.6)
                    )
                }
            }
        }
    }

    private struct PatchDetailView: View {
    let project: PatchProject
    @State private var isOn = false
    @State private var isBusy = false
    @State private var errorMessage: String?
    @State private var showRestoreAnyway = false
    @State private var changedPaths: [String] = []

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            StarField().ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    TransparentBanner {
                        Color.clear.frame(height: 150)
                    }
                    .frame(height: 150)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("ONLINE PATCHES")
                            .font(.caption.weight(.bold))
                            .tracking(1.3)
                            .foregroundStyle(.secondary)
                        Text(project.name)
                            .font(.title3.weight(.bold))
                        Text("Patches automatically restore when switched OFF.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(project.rules) { rule in
                        TransparentBanner {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(project.name)
                                        .font(.headline.weight(.semibold))
                                    Text(rule.relativePath)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Toggle("", isOn: $isOn)
                                    .labelsHidden()
                                    .tint(RoboTheme.red)
                                    .disabled(isBusy)
                            }
                            .padding(16)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(RoboTheme.red)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isOn = DevicePatchService.latestReceipt(projectID: project.id) != nil }
        .onChange(of: isOn) { value in
            value ? apply() : restore()
        }
        .alert("Restore Anyway", isPresented: $showRestoreAnyway) {
            Button("Restore Anyway", role: .destructive) { restore(allowChangedTargets: true) }
            Button("Cancel", role: .cancel) { isOn = true }
        } message: {
            Text(changedPaths.isEmpty ? "The target changed after patching." : changedPaths.prefix(5).joined(separator: "\n"))
        }
    }

    private func apply() {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        Task {
            do {
                _ = try DevicePatchService.apply(project: project)
                await MainActor.run { isBusy = false }
                log("patch: applied \(project.name)")
            } catch {
                await MainActor.run {
                    isBusy = false
                    isOn = false
                    errorMessage = error.localizedDescription
                }
                log("patch: apply failed \(project.name): \(error)")
            }
        }
    }

    private func restore(allowChangedTargets: Bool = false) {
        guard !isBusy, let receipt = DevicePatchService.latestReceipt(projectID: project.id) else { return }
        isBusy = true
        errorMessage = nil
        Task {
            do {
                if !allowChangedTargets {
                    let inspection = try DevicePatchService.inspectRestore(receipt: receipt)
                    if !inspection.changedTargets.isEmpty {
                        await MainActor.run {
                            changedPaths = inspection.changedTargets.map(\.displayPath)
                            isBusy = false
                            showRestoreAnyway = true
                        }
                        return
                    }
                }
                try DevicePatchService.restore(receipt: receipt, allowChangedTargets: allowChangedTargets)
                await MainActor.run { isBusy = false; isOn = false }
                log("patch: restored \(project.name)")
            } catch {
                await MainActor.run {
                    isBusy = false
                    isOn = true
                    errorMessage = error.localizedDescription
                }
                log("patch: restore failed \(project.name): \(error)")
            }
        }
    }
}

private struct AppItem: Identifiable {
        let id: String
        let name: String
        let description: String
        let bundleID: String
        let project: PatchProject
    }

    private func groupedApps(from projects: [PatchProject]) -> [AppItem] {
        var result: [AppItem] = []
        var seen = Set<String>()
        for project in projects {
            for bundle in project.allBundleIdentifiers where seen.insert(bundle).inserted {
                result.append(AppItem(
                    id: bundle,
                    name: appName(for: bundle),
                    description: project.name,
                    bundleID: bundle,
                    project: project
                ))
            }
        }
        return result
    }

    private func appName(for bundle: String) -> String {
        switch bundle {
        case "com.dts.freefireth": return "Free Fire"
        case "com.dts.freefiremax": return "Free Fire MAX"
        case "com.dts.freefireindia": return "Free Fire India"
        case "com.tencent.ig": return "PUBG Mobile"
        case "com.pubg.imobile": return "PUBG Mobile India"
        default: return bundle
        }
    }
}

private struct AppIconView: View {
    let bundleID: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.primary.opacity(0.07))
            Image(systemName: "app.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(RoboTheme.red)
        }
        .frame(width: 58, height: 58)
    }
}

// MARK: - Account

private struct AccountView: View {
    let maskedKey: String
    let expiresAtString: String
    let onSignOut: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var remaining: Int = 0
    @State private var timer: Timer?

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemBackground).ignoresSafeArea()
                StarField().ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        statusBanner
                        brandBanner
                        licenseBanner
                        Button(role: .destructive, action: onSignOut) {
                            Text("Sign Out")
                                .font(.headline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.bordered)
                        .tint(RoboTheme.red)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { updateTimer(); startTimer() }
            .onDisappear { timer?.invalidate() }
        }
    }

    private var statusBanner: some View {
        TransparentBanner {
            VStack(alignment: .leading, spacing: 13) {
                statusRow(title: "iOS Protected", value: "Verified", good: true)
                statusRow(title: "Key", value: maskedKey.isEmpty ? "—" : maskedKey, good: true)
                statusRow(title: "Supported", value: "Yes", good: true)
                statusRow(title: "Latest iOS", value: AppInfo.osVersion, good: true)
            }
            .padding(18)
        }
    }

    private func statusRow(title: String, value: String, good: Bool) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(good ? .primary : RoboTheme.red)
        }
    }

    private var brandBanner: some View {
        TransparentBanner {
            HStack(spacing: 10) {
                Text("ROBO iOS")
                    .font(.title3.weight(.bold))
                Text("SUPER BUILD")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(RoboTheme.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoboTheme.green.opacity(0.10), in: Capsule())
                    .overlay(Capsule().stroke(RoboTheme.green.opacity(0.65), lineWidth: 0.8))
                Spacer()
            }
            .padding(18)
        }
    }

    private var licenseBanner: some View {
        TransparentBanner {
            VStack(spacing: 8) {
                Text("LICENSE LIFETIME")
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                Text(formattedRemaining)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("ROBO iOS")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        }
    }

    private var formattedRemaining: String {
        guard remaining > 0 else { return "EXPIRED" }
        let days = remaining / 86400
        let hours = (remaining % 86400) / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        return String(format: "%dd %02dh %02dm %02ds", days, hours, minutes, seconds)
    }

    private func updateTimer() {
        guard let date = ISO8601DateFormatter().date(from: expiresAtString) else {
            remaining = 0
            return
        }
        remaining = max(0, Int(date.timeIntervalSinceNow))
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            updateTimer()
        }
    }
}

// MARK: - Logs

private struct LogsBackgroundView: View {
    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            StarField().ignoresSafeArea()
            LogView()
        }
    }
}

// MARK: - Activation

private struct KeyActivationView: View {
    let onActivated: () -> Void
    @State private var key = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showNotice = false
    @State private var noticeMessage = ""
    @State private var noticeURL: URL?
    @AppStorage("robo.maskedKey") private var maskedKey = ""
    @AppStorage("robo.expiresAt") private var expiresAtString = ""

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            StarField().ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    Spacer(minLength: 48)
                    Text("ROBO iOS")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("SUPER BUILD")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(RoboTheme.green)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoboTheme.green.opacity(0.10), in: Capsule())
                        .overlay(Capsule().stroke(RoboTheme.green.opacity(0.65), lineWidth: 0.8))

                    TransparentBanner {
                        VStack(spacing: 14) {
                            Text("Activate")
                                .font(.title2.weight(.bold))
                            TextField("License Key", text: $key)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .padding(14)
                                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

                            Button {
                                activate()
                            } label: {
                                Group {
                                    if isLoading {
                                        ProgressView().tint(.white)
                                    } else {
                                        Text("Activate")
                                    }
                                }
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(RoboTheme.red, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .disabled(isLoading || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(18)
                    }

                    Text("ROBO iOS information")
                        .font(.headline)
                    Text("This is no key? Contact your seller.\nThis is a project of Robo Mods.")
                        .multilineTextAlignment(.center)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(RoboTheme.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 16)
            }
        }
        .task { await loadNotice() }
        .alert("ROBO iOS", isPresented: $showNotice) {
            if let noticeURL {
                Button("Join Telegram") { UIApplication.shared.open(noticeURL) }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(noticeMessage)
        }
    }

    private func activate() {
        isLoading = true
        errorMessage = nil
        Task {
            do {
                let result = try await RoboAPI.activate(key: key)
                await MainActor.run {
                    maskedKey = result.maskedKey
                    expiresAtString = result.expiresAt
                    isLoading = false
                    onActivated()
                }
            } catch {
                await MainActor.run {
                    isLoading = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func loadNotice() async {
        guard let notice = try? await RoboAPI.notice(), notice.enabled else { return }
        await MainActor.run {
            noticeMessage = notice.message
            noticeURL = URL(string: notice.url)
            showNotice = true
        }
    }
}

// MARK: - API

private enum RoboAPI {
    static let baseURL = URL(string: "https://shafaydashexternal.lovable.app")!

    struct Notice: Decodable {
        let enabled: Bool
        let message: String
        let url: String
    }

    struct ActivationStart: Decodable {
        let activationID: String
        let pollToken: String
        let challengeID: String
        let challenge: String
        enum CodingKeys: String, CodingKey {
            case activationID = "activation_id"
            case pollToken = "poll_token"
            case challengeID = "challenge_id"
            case challenge
        }
    }

    struct Profile: Decodable {
        let maskedKey: String
        let expiresAt: String
        enum CodingKeys: String, CodingKey {
            case maskedKey = "masked_key"
            case expiresAt = "expires_at"
        }
    }

    struct ActivationStatus: Decodable {
        let status: String
        let credentials: Credentials?
        struct Credentials: Decodable {
            let profile: Profile
        }
    }

    struct ActivationResult {
        let maskedKey: String
        let expiresAt: String
    }

    static func notice() async throws -> Notice {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1/robo/notice"))
        request.httpMethod = "GET"
        request.setValue("ROBO", forHTTPHeaderField: "x-vita-product")
        return try await send(request)
    }

    static func activate(key: String) async throws -> ActivationResult {
        let privateKey = P256.Signing.PrivateKey()
        let publicKey = privateKey.publicKey.x963Representation.base64EncodedString()
        let installationID = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let appBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"

        let startBody: [String: Any] = [
            "license_key": key.trimmingCharacters(in: .whitespacesAndNewlines),
            "installation_id": installationID,
            "device_hwid": installationID,
            "public_key": publicKey,
            "app_version": appVersion,
            "app_build": appBuild,
            "system_version": UIDevice.current.systemVersion,
            "system_build": ProcessInfo.processInfo.operatingSystemVersionString,
            "device_model": UIDevice.current.model
        ]
        var startRequest = URLRequest(url: baseURL.appendingPathComponent("api/v1/activation/start"))
        startRequest.httpMethod = "POST"
        startRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        startRequest.setValue("ROBO", forHTTPHeaderField: "x-vita-product")
        startRequest.httpBody = try JSONSerialization.data(withJSONObject: startBody)

        let start: ActivationStart
        do {
            start = try await send(startRequest)
        } catch {
            throw RoboAPIError.server(error.localizedDescription)
        }

        guard let challengeData = Data(base64Encoded: start.challenge) else {
            throw RoboAPIError.invalidChallenge
        }
        let signature = try privateKey.signature(for: challengeData).derRepresentation.base64EncodedString()
        let statusBody: [String: Any] = [
            "activation_id": start.activationID,
            "poll_token": start.pollToken,
            "challenge_id": start.challengeID,
            "installation_id": installationID,
            "proof_signature": signature
        ]
        var statusRequest = URLRequest(url: baseURL.appendingPathComponent("api/v1/activation/status"))
        statusRequest.httpMethod = "POST"
        statusRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        statusRequest.setValue("ROBO", forHTTPHeaderField: "x-vita-product")
        statusRequest.httpBody = try JSONSerialization.data(withJSONObject: statusBody)
        let status: ActivationStatus = try await send(statusRequest)
        guard status.status == "active", let profile = status.credentials?.profile else {
            throw RoboAPIError.server("License activation was not completed.")
        }
        return ActivationResult(maskedKey: profile.maskedKey, expiresAt: profile.expiresAt)
    }

    private static func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RoboAPIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = object["error"] as? String {
                throw RoboAPIError.server(error)
            }
            throw RoboAPIError.server("HTTP \(http.statusCode)")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RoboAPIError.invalidResponse
        }
    }
}

private enum RoboAPIError: LocalizedError {
    case invalidResponse
    case invalidChallenge
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "The server returned an invalid response."
        case .invalidChallenge: return "The activation server returned an invalid challenge."
        case .server(let message): return message
        }
    }
}
