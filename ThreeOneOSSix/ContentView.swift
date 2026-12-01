import SwiftUI
import UIKit

private enum AIMCoreStartupPolicy {
    static func isSupported(_ version: OperatingSystemVersion) -> Bool {
        switch version.majorVersion {
        case 17:
            return true
        case 18:
            return version.minorVersion < 7 || (version.minorVersion == 7 && version.patchVersion <= 1)
        case 26:
            return (version.minorVersion == 6 && version.patchVersion >= 2) ||
                   (version.minorVersion == 7 && version.patchVersion <= 2)
        case 27:
            if version.minorVersion < 2 { return true }
            if version.minorVersion == 2 { return version.patchVersion <= 1 }
            return false
        default:
            return false
        }
    }
}

private struct LicenseResponse: Decodable {
    let success: Bool?
    let valid: Bool?
    let status: String?
    let expiresAt: String?
    let deviceLimit: Int?
    let linkedDevices: Int?

    enum CodingKeys: String, CodingKey {
        case success, valid, status
        case expiresAt = "expires_at"
        case deviceLimit = "device_limit"
        case linkedDevices = "linked_devices"
    }
}

private enum AIMCoreAuthError: LocalizedError {
    case invalidKey
    case expired
    case banned
    case deviceLimit
    case server(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidKey: return "Invalid license key."
        case .expired: return "This license has expired."
        case .banned: return "This license is banned."
        case .deviceLimit: return "This key is already linked to another device."
        case .server(let message): return message
        case .invalidResponse: return "The server returned an invalid response."
        }
    }
}

private enum AIMCoreAPI {
    static let verifyURL = URL(string: "https://shafaykeyauthadmin.lovable.app/api/public/v1/verify-license")!

    static func verify(key: String) async throws -> LicenseResponse {
        var request = URLRequest(url: verifyURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? ""
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "key": key.trimmingCharacters(in: .whitespacesAndNewlines),
            "device_id": deviceID,
            "product_identifier": "aimcore"
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIMCoreAuthError.invalidResponse
        }

        let decoded = try? JSONDecoder().decode(LicenseResponse.self, from: data)
        let status = decoded?.status?.lowercased() ?? ""

        if status == "device_limit_exceeded" || status == "device_limit_reached" {
            throw AIMCoreAuthError.deviceLimit
        }
        if status == "invalid" {
            throw AIMCoreAuthError.invalidKey
        }
        if status == "expired" {
            throw AIMCoreAuthError.expired
        }
        if status == "banned" {
            throw AIMCoreAuthError.banned
        }

        guard (200..<300).contains(http.statusCode), decoded?.success == true, decoded?.valid == true else {
            throw AIMCoreAuthError.server(decoded?.status ?? "License verification failed.")
        }

        return decoded!
    }
}

struct ContentView: View {
    @AppStorage("aimcore.licenseKey") private var licenseKey = ""
    @AppStorage("aimcore.expiresAt") private var expiresAt = ""
    @AppStorage("aimcore.activated") private var activated = false

    @State private var startupComplete = false
    @State private var verifyingSavedKey = true

    var body: some View {
        Group {
            if !startupComplete {
                AIMCoreStartupView {
                    startupComplete = true
                    Task { await verifySavedLicense() }
                }
            } else if verifyingSavedKey {
                AIMCoreLoadingView()
            } else if activated {
                AIMCoreHomeView(
                    expiresAt: expiresAt,
                    licenseKey: licenseKey,
                    onSignOut: {
                        activated = false
                        licenseKey = ""
                        expiresAt = ""
                    }
                )
            } else {
                AIMCoreKeyView { key in
                    await activate(key)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func verifySavedLicense() async {
        guard !licenseKey.isEmpty else {
            verifyingSavedKey = false
            return
        }

        do {
            let result = try await AIMCoreAPI.verify(key: licenseKey)
            expiresAt = result.expiresAt ?? expiresAt
            activated = true
        } catch {
            activated = false
        }
        verifyingSavedKey = false
    }

    @MainActor
    private func activate(_ key: String) async -> String? {
        do {
            let result = try await AIMCoreAPI.verify(key: key)
            licenseKey = key
            expiresAt = result.expiresAt ?? ""
            activated = true
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}

private struct AIMCoreStartupView: View {
    let onComplete: () -> Void
    @State private var unsupported = false

    var body: some View {
        ZStack {
            AIMCoreBackground()
            VStack(spacing: 18) {
                if unsupported {
                    Image(systemName: "xmark.octagon.fill")
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(.red)

                    Text("Unsupported iOS")
                        .font(.system(size: 28, weight: .bold, design: .rounded))

                    Text("This device is not supported by AIM CORE.")
                        .foregroundStyle(.white.opacity(0.72))
                        .multilineTextAlignment(.center)
                } else {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.15)

                    Text("Verifying your iOS")
                        .font(.headline)

                    Text("Verifying your device")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.68))
                }
            }
            .padding(30)
        }
        .task {
            let supported = AIMCoreStartupPolicy.isSupported(OperatingSystemVersion(
                majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                minorVersion: ProcessInfo.processInfo.operatingSystemVersion.minorVersion,
                patchVersion: ProcessInfo.processInfo.operatingSystemVersion.patchVersion
            ))

            try? await Task.sleep(for: .seconds(3))
            if supported {
                onComplete()
            } else {
                unsupported = true
            }
        }
    }
}

private struct AIMCoreLoadingView: View {
    var body: some View {
        ZStack {
            AIMCoreBackground()
            VStack(spacing: 16) {
                ProgressView().tint(.white)
                Text("Verifying your license")
                    .font(.headline)
                Text("Checking your key and device binding")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
            }
            .padding(30)
        }
    }
}

private struct AIMCoreKeyView: View {
    let onActivate: (String) async -> String?
    @State private var key = ""
    @State private var error = ""
    @State private var loading = false
    @State private var showLanguage = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            AIMCoreBackground()

            Button {
                showLanguage = true
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding(.top, 14)
            .padding(.trailing, 16)

            VStack(spacing: 20) {
                Spacer()

                Text("AIM CORE")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .tracking(2)

                Text("AIM")
                    .font(.system(size: 15, weight: .bold, design: .serif))
                    .tracking(6)
                    .foregroundStyle(.white.opacity(0.62))

                VStack(alignment: .leading, spacing: 9) {
                    Text("Enter Key")
                        .font(.subheadline.weight(.semibold))

                    TextField("AIMCORE-XXXXXXXXXXXXXXXX", text: $key)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .padding(15)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(.white.opacity(0.18), lineWidth: 0.8)
                        )
                }

                Button {
                    guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        error = "Please enter your license key."
                        return
                    }
                    loading = true
                    error = ""
                    Task {
                        let result = await onActivate(key)
                        await MainActor.run {
                            error = result ?? ""
                            loading = false
                        }
                    }
                } label: {
                    HStack {
                        if loading { ProgressView().tint(.white) }
                        Text("Activate")
                            .font(.headline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(.white.opacity(0.25), lineWidth: 0.9)
                    )
                }
                .disabled(loading)

                Text("No key, contact your seller")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.62))

                if !error.isEmpty {
                    Text(error)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                Spacer()
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: 520)
        }
        .sheet(isPresented: $showLanguage) {
            LanguagePlaceholderView()
                .presentationDetents([.medium])
        }
    }
}

private struct AIMCoreHomeView: View {
    let expiresAt: String
    let licenseKey: String
    let onSignOut: () -> Void

    @State private var now = Date()

    var body: some View {
        ZStack {
            AIMCoreBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    HStack {
                        Text("AIM CORE")
                            .font(.title2.weight(.heavy))
                        Spacer()
                        Circle()
                            .fill(.green)
                            .frame(width: 9, height: 9)
                        Text("SAFE")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.green)
                    }

                    GlassPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("CORE")
                                .font(.caption.weight(.bold))
                                .tracking(1.4)

                            Text("Core package")
                                .font(.title3.weight(.semibold))

                            Text("Online core management is ready for the server package configuration.")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.68))

                            Text("No local binary or game modification is performed by this screen.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.48))
                        }
                    }

                    GlassPanel {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("LICENSE")
                                .font(.caption.weight(.bold))
                                .tracking(1.4)

                            Text(mask(licenseKey))
                                .font(.system(.body, design: .monospaced))

                            Text(timeRemaining(until: parsedDate ?? now))
                                .font(.system(.headline, design: .monospaced))

                            if let date = parsedDate {
                                Text("Expires: (date.formatted(date: .long, time: .shortened))")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                        }
                    }

                    Button("Sign Out", action: onSignOut)
                        .foregroundStyle(.red)
                        .font(.headline.weight(.semibold))
                        .padding(.vertical, 10)
                }
                .padding(18)
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                now = Date()
            }
        }
    }

    private var parsedDate: Date? {
        ISO8601DateFormatter().date(from: expiresAt)
    }

    private func mask(_ value: String) -> String {
        let parts = value.split(separator: "-").map(String.init)
        guard parts.count > 1 else { return value }
        return parts.enumerated().map { index, part in
            index == 0 || index == parts.count - 1
                ? part
                : String(repeating: "•", count: part.count)
        }.joined(separator: "-")
    }

    private func timeRemaining(until date: Date) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        return "(days) DAYS · (hours) HOURS · (minutes) MIN · (secs) SEC"
    }
}

private struct GlassPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.16), lineWidth: 0.8)
            )
    }
}

private struct LanguagePlaceholderView: View {
    var body: some View {
        NavigationStack {
            List {
                Text("English")
                Text("中文")
                Text("日本語")
                Text("한국어")
            }
            .navigationTitle("Language")
        }
    }
}

private struct AIMCoreBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.18, green: 0.04, blue: 0.28)
                .ignoresSafeArea()

            TimelineView(.animation(minimumInterval: 0.08)) { timeline in
                Canvas { context, size in
                    let tick = Int(timeline.date.timeIntervalSince1970 * 8)
                    for index in 0..<28 {
                        let x = CGFloat((index * 97) % 1000) / 1000 * size.width
                        let base = CGFloat((index * 151) % 1000) / 1000
                        let drift = CGFloat((tick + index * 13) % 1200) / 1200
                        let y = (base + drift * 0.12).truncatingRemainder(dividingBy: 1) * size.height
                        let radius: CGFloat = index % 6 == 0 ? 1.4 : 0.7
                        let rect = CGRect(x: x, y: y, width: radius, height: radius)
                        context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.62)))
                    }
                }
            }
            .ignoresSafeArea()
        }
    }
}
