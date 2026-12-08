import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var exportURL: URL?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var statusMessage: String?
    @State private var exportData: Data?

    @State private var apiKeyDraft = ""
    @State private var hasStoredKey = false
    @State private var baseURL = ImportAPISettings.defaultBaseURL
    @State private var transcriptionModel = ImportAPISettings.defaultTranscriptionModel
    @State private var recipeModel = ImportAPISettings.defaultRecipeModel
    @State private var importSettingsMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(AppConstants.appName)
                        .font(LetsEatTheme.wordmarkFont)
                        .foregroundStyle(LetsEatTheme.primary)
                        .listRowBackground(Color.clear)
                    Text("Your recipes stay on this phone.")
                        .font(.subheadline)
                        .foregroundStyle(LetsEatTheme.muted)
                        .listRowBackground(Color.clear)
                }

                Section("Video import") {
                    Text("Paste an API key to transcribe a video file and turn that transcript into a recipe. The key stays in the iPhone keychain. LetsEat sends audio and text only to the address below, and only when you import. With no key, nothing is transcribed.")
                        .font(.footnote)
                        .foregroundStyle(LetsEatTheme.muted)
                    SecureField(hasStoredKey ? "Key is saved — type to replace it" : "API key", text: $apiKeyDraft)
                    TextField("Service address", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    TextField("Transcription model", text: $transcriptionModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Recipe model", text: $recipeModel)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Save import settings") { saveImportSettings() }
                    if hasStoredKey {
                        Button("Remove API key", role: .destructive) {
                            ImportAPISettings.apiKey = ""
                            apiKeyDraft = ""
                            hasStoredKey = false
                            importSettingsMessage = "The key was removed from this phone."
                        }
                    }
                    Text("The default service is OpenAI (whisper-1 for audio, gpt-4o-mini for the recipe). Another service works if it accepts the same two requests: /audio/transcriptions and /chat/completions.")
                        .font(.footnote)
                        .foregroundStyle(LetsEatTheme.muted)
                    if let importSettingsMessage {
                        Text(importSettingsMessage)
                            .font(.footnote)
                    }
                }

                Section("Backup") {
                    Button {
                        exportLibrary()
                    } label: {
                        Label("Export library zip", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Label("Import LetsEat zip", systemImage: "square.and.arrow.down")
                    }
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.footnote)
                    }
                }

            }
            .letsEatListScreen()
            .navigationTitle("You")
            .onAppear(perform: loadImportSettings)
            .fileExporter(
                isPresented: $showExporter,
                document: ZipDocument(data: exportData ?? Data()),
                contentType: .zip,
                defaultFilename: "lets-eat-export-\(dateStamp())"
            ) { result in
                switch result {
                case .success:
                    statusMessage = "Export saved."
                case .failure(let error):
                    statusMessage = error.localizedDescription
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.zip, .json],
                allowsMultipleSelection: false
            ) { result in
                importLibrary(result: result)
            }
        }
    }

    private func loadImportSettings() {
        hasStoredKey = ImportAPISettings.hasAPIKey
        baseURL = ImportAPISettings.baseURLString
        transcriptionModel = ImportAPISettings.transcriptionModel
        recipeModel = ImportAPISettings.recipeModel
    }

    private func saveImportSettings() {
        let typedKey = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typedKey.isEmpty {
            ImportAPISettings.apiKey = typedKey
            apiKeyDraft = ""
            hasStoredKey = true
        }
        ImportAPISettings.baseURLString = baseURL
        ImportAPISettings.transcriptionModel = transcriptionModel
        ImportAPISettings.recipeModel = recipeModel
        importSettingsMessage = hasStoredKey
            ? "Saved on this phone."
            : "Saved the service address. Add a key when you want transcription."
    }

    private func exportLibrary() {
        do {
            exportData = try LibraryBackup.exportZip(context: modelContext)
            showExporter = true
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func importLibrary(result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == "json" {
                // Wrap bare recipes.json into a zip-compatible import by synthesizing entries.
                let entries = [MinimalZip.Entry(path: "recipes.json", data: data)]
                let zip = MinimalZip.create(entries: entries)
                let count = try LibraryBackup.importZip(data: zip, context: modelContext)
                statusMessage = "Imported \(count) recipe\(count == 1 ? "" : "s")."
            } else {
                let count = try LibraryBackup.importZip(data: data, context: modelContext)
                statusMessage = "Imported \(count) recipe\(count == 1 ? "" : "s")."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func dateStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

struct ZipDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
