import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

enum SupportLinks {
    static let githubSponsors = URL(string: "https://github.com/sponsors/Artlands")!
    static let githubRepo = URL(string: "https://github.com/Artlands/Typeitdown")!
    static let kofi = URL(string: "https://ko-fi.com/artlands")!
}

struct SupportView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            // Header
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.pink.opacity(0.14))
                        .frame(width: 52, height: 52)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.pink)
                }

                Text("Support Typeitdown")
                    .font(.system(size: 18, weight: .bold))

                Text("Typeitdown is free and open source. If it makes your writing more enjoyable, consider sponsoring development on GitHub.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Primary CTA: GitHub Sponsors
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
                .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.86, green: 0.24, blue: 0.49))
            .controlSize(.large)

            // Scannable QR Code for quick mobile sponsoring
            if let qrImage = generateQRCode(for: SupportLinks.githubSponsors.absoluteString) {
                VStack(spacing: 6) {
                    Image(nsImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 118, height: 118)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
                        )

                    Text("Or scan to open github.com/sponsors/Artlands")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
            }

            Divider().opacity(0.6)

            // Secondary links + Close
            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(SupportLinks.githubRepo)
                } label: {
                    Label("Star on GitHub", systemImage: "star")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    NSWorkspace.shared.open(SupportLinks.kofi)
                } label: {
                    Label("Ko-fi", systemImage: "cup.and.saucer")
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
