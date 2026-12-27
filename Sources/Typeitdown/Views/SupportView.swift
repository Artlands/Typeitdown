#if !APP_STORE
import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

enum SupportLinks {
    static let githubSponsors = URL(string: "https://github.com/sponsors/Artlands")!
    static let paypal = URL(string: "https://paypal.me/lijie0416")!
    static let githubRepo = URL(string: "https://github.com/Artlands/Typeitdown")!
}

private enum SupportQRTarget: String, CaseIterable, Identifiable {
    case github = "GitHub Sponsors"
    case paypal = "PayPal"

    var id: String { rawValue }

    var urlString: String {
        switch self {
        case .github: return SupportLinks.githubSponsors.absoluteString
        case .paypal: return SupportLinks.paypal.absoluteString
        }
    }

    var shortLabel: String {
        switch self {
        case .github: return "github.com/sponsors/Artlands"
        case .paypal: return "paypal.me/lijie0416"
        }
    }
}

struct SupportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var qrTarget: SupportQRTarget = .github

    var body: some View {
        VStack(spacing: 15) {
            // Header
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.pink.opacity(0.14))
                        .frame(width: 50, height: 50)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.pink)
                }

                Text("Support Typeitdown")
                    .font(.system(size: 18, weight: .bold))

                Text("Typeitdown is free and open source. If it makes your writing more enjoyable, consider supporting development.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Primary & Secondary 1-click support buttons
            VStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(SupportLinks.githubSponsors)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Sponsor on GitHub")
                            .font(.system(size: 13.5, weight: .semibold))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.85)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.86, green: 0.24, blue: 0.49))
                .controlSize(.large)

                Button {
                    NSWorkspace.shared.open(SupportLinks.paypal)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "creditcard.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Donate via PayPal")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .opacity(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.0, green: 0.44, blue: 0.73))
                .controlSize(.regular)
            }

            // Scannable QR Code (toggleable between GitHub Sponsors & PayPal)
            VStack(spacing: 8) {
                Picker("", selection: $qrTarget) {
                    ForEach(SupportQRTarget.allCases) { target in
                        Text(target.rawValue).tag(target)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 230)

                if let qrImage = generateQRCode(for: qrTarget.urlString) {
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 112, height: 112)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                        )
                }

                Text("Scan to open \(qrTarget.shortLabel)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            Divider().opacity(0.6)

            // Footer links + Close
            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(SupportLinks.githubRepo)
                } label: {
                    Label("Star on GitHub", systemImage: "star")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .controlSize(.small)
            }
        }
        .padding(22)
        .frame(width: 376)
    }

    private func generateQRCode(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }
}
#endif
