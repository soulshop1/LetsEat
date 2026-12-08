import SwiftUI
import UniformTypeIdentifiers

struct AddRecipeSheet: View {
    @Environment(\.dismiss) private var dismiss

    var presetFolderName: String? = nil

    @State private var urlText = ""
    @State private var plainText = ""
    @State private var isLoading = false
    @StateObject private var importHUD = ImportHUD()
    @State private var errorMessage: String?
    @State private var draft: ImportDraft?
    @State private var showVideoPicker = false

    var body: some View {
        List {
            Section {
                Text("Add a recipe")
                    .font(.title2.bold())
                    .foregroundStyle(.black)
                    .listRowBackground(Color.clear)
                Text("Paste a recipe link, including YouTube, Instagram, TikTok, and other posts. LetsEat reads the page or captions, and transcribes a video when a real file is available and an API key is saved in Settings.")
                    .font(.footnote)
                    .foregroundStyle(LetsEatTheme.muted)
                    .listRowBackground(Color.clear)
            }

            Section("From a link") {
                TextField("https://…", text: $urlText)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                Button {
                    Task { await importURL() }
                } label: {
                    if isLoading {
                        HStack {
                            ProgressView()
                            Text(importHUD.message)
                        }
                    } else {
                        Label("Import link", systemImage: "link")
                    }
                }
                .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            }

            Section("From a saved video") {
                Button {
                    showVideoPicker = true
                } label: {
                    Label("Choose a video to transcribe", systemImage: "video")
                }
                .disabled(isLoading)
                Text("Use this when a site won’t hand the phone the video. Transcription needs an API key in Settings → Video import. Without a key, LetsEat will not pretend it heard the video.")
                    .font(.footnote)
                    .foregroundStyle(LetsEatTheme.muted)
            }

            Section("From text") {
                TextField("Paste ingredients or a full recipe", text: $plainText, axis: .vertical)
                    .frame(minHeight: 100)
                Button {
                    var next = ImportDraft.fromPlainText(plainText)
                    assignFolder(&next)
                    draft = next
                } label: {
                    Label("Review pasted text", systemImage: "doc.plaintext")
                }
                .disabled(plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section("Manual") {
                Button {
                    var next = ImportDraft(title: "")
                    assignFolder(&next)
                    draft = next
                } label: {
                    Label("Blank recipe", systemImage: "square.and.pencil")
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
        }
        .letsEatListScreen()
        .navigationTitle("Add")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .navigationDestination(item: $draft) { value in
            ImportReviewView(draft: value) {
                draft = nil
                dismiss()
            }
        }
        .fileImporter(
            isPresented: $showVideoPicker,
            allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie],
            allowsMultipleSelection: false
        ) { result in
            Task { await importVideo(result) }
        }
    }

    private func importURL() async {
        isLoading = true
        let hud = importHUD
        hud.show("Opening the link…")
        errorMessage = nil
        defer { isLoading = false }
        do {
            var next = try await URLRecipeImporter.importDraft(from: urlText) { hud.update($0) }
            assignFolder(&next)
            draft = next
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importVideo(_ result: Result<[URL], Error>) async {
        isLoading = true
        let hud = importHUD
        hud.show("Transcribing the video…")
        errorMessage = nil
        defer { isLoading = false }
        do {
            guard let url = try result.get().first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            var next = await VideoRecipeImporter.importLocalVideo(fileURL: dest, sourceURL: "", progress: { hud.update($0) })
            try? FileManager.default.removeItem(at: dest)
            assignFolder(&next)
            draft = next
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func assignFolder(_ draft: inout ImportDraft) {
        if let presetFolderName, draft.folderName == nil || draft.folderName?.isEmpty == true {
            draft.folderName = presetFolderName
        }
    }
}
