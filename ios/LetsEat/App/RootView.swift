import SwiftUI
import SwiftData
import UIKit

/// Boots the home shell and drains any Share Extension pending import.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var pendingDraft: ImportDraft?
    @State private var pendingPackage: SharedPackage?
    @State private var didSeed = false
    @StateObject private var importHUD = ImportHUD()
    @State private var openError: String?

    var body: some View {
        MainTabView()
            .sheet(item: $pendingDraft) { draft in
                NavigationStack {
                    ImportReviewView(draft: draft) {
                        pendingDraft = nil
                    }
                }
            }
            .sheet(item: $pendingPackage) { package in
                NavigationStack {
                    SharedPackageReviewView(package: package) {
                        pendingPackage = nil
                    }
                }
            }
            .overlay {
                if importHUD.isVisible {
                    ZStack {
                        Color.white.opacity(0.92)
                        VStack(spacing: 14) {
                            ProgressView()
                            Text(importHUD.message)
                                .font(.headline)
                                .foregroundStyle(.black)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                        }
                    }
                    .ignoresSafeArea()
                }
            }
            .alert("Couldn’t open that share", isPresented: Binding(
                get: { openError != nil },
                set: { if !$0 { openError = nil } }
            )) {
                Button("OK", role: .cancel) { openError = nil }
            } message: {
                Text(openError ?? "")
            }
            .task {
                seedIfNeeded()
                ShareInbox.cleanupOldMedia()
                consumeShareExtensionImport()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                consumeShareExtensionImport()
            }
            .onOpenURL { url in
                openShared(url)
            }
    }

    private func seedIfNeeded() {
        guard !didSeed else { return }
        didSeed = true
        SampleData.seedIfEmpty(context: modelContext)
    }

    private func consumeShareExtensionImport() {
        guard !importHUD.isVisible else { return }
        guard let draft = ShareInbox.consumePendingDraft() else { return }
        if draft.needsExtraction {
            let hud = importHUD
            hud.show()
            Task {
                let finished = await PendingImportResolver.resolve(draft) { hud.update($0) }
                hud.hide()
                pendingDraft = finished
            }
        } else {
            pendingDraft = draft
        }
    }

    private func openShared(_ url: URL) {
        let looksLikeLetsEat = url.scheme?.lowercased() == "letseat" || url.pathExtension.lowercased() == "letseat"
        guard looksLikeLetsEat else { return }
        guard let package = RecipeShare.read(url) else {
            openError = "That LetsEat file could not be read."
            return
        }
        if package.recipes.isEmpty {
            openError = "That share didn’t include a recipe."
            return
        }
        if package.recipes.count == 1, package.kind != "folder" {
            pendingDraft = package.recipes[0].asDraft(folderName: package.folderName)
        } else if package.recipes.count == 1, package.folderName == nil {
            pendingDraft = package.recipes[0].asDraft(folderName: nil)
        } else {
            pendingPackage = package
        }
    }
}

extension SharedPackage: Identifiable {
    var id: String {
        "\(kind)-\(folderName ?? "")-\(recipes.map(\.title).joined(separator: "|"))"
    }
}
