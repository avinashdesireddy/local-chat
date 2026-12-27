import Foundation
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Observation
import Tokenizers

struct Message: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    var text: String
}

/// Hugging Face models (MLX 4-bit builds) that fit on a recent iPhone.
struct ModelChoice: Identifiable, Hashable {
    let name: String
    let repo: String
    var id: String { repo }

    static let all = [
        ModelChoice(name: "Llama 3.2 1B (~0.7 GB)", repo: "mlx-community/Llama-3.2-1B-Instruct-4bit"),
        ModelChoice(name: "Qwen 2.5 1.5B (~1 GB)", repo: "mlx-community/Qwen2.5-1.5B-Instruct-4bit"),
        ModelChoice(name: "Llama 3.2 3B (~1.8 GB)", repo: "mlx-community/Llama-3.2-3B-Instruct-4bit"),
    ]
}

@Observable
@MainActor
final class ChatViewModel {
    var messages: [Message] = []
    var selected = ModelChoice.all[0]
    var isLoading = false
    var isGenerating = false
    var downloadProgress: Double = 0
    var isReady = false
    var error: String?

    private var container: ModelContainer?
    private var session: ChatSession?
    private var generationTask: Task<Void, Never>?
    private var isResetting = false

    func loadModel() async {
        guard !isLoading, !isResetting else { return }
        isLoading = true
        isReady = false
        error = nil
        downloadProgress = 0
        defer { isLoading = false }

        // Release the previous model before loading another one.
        await cancelGeneration()
        session = nil
        container = nil
        messages = []
        Memory.clearCache()

        do {
            let loaded = try await #huggingFaceLoadModelContainer(
                configuration: ModelConfiguration(id: selected.repo)
            ) { [weak self] progress in
                Task { @MainActor in self?.downloadProgress = progress.fractionCompleted }
            }
            container = loaded
            session = makeSession(loaded)
            isReady = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    func send(_ text: String) {
        guard let session, isReady, !isGenerating, !isResetting else { return }
        error = nil
        messages.append(Message(role: .user, text: text))
        let reply = Message(role: .assistant, text: "")
        messages.append(reply)
        isGenerating = true
        generationTask = Task {
            do {
                for try await chunk in session.streamResponse(to: text) {
                    if Task.isCancelled { break }
                    if let index = messages.firstIndex(where: { $0.id == reply.id }) {
                        messages[index].text += chunk
                    }
                }
            } catch {
                if !(error is CancellationError) && !Task.isCancelled {
                    self.error = error.localizedDescription
                }
            }
            isGenerating = false
        }
    }

    func stop() { generationTask?.cancel() }

    func newChat() async {
        guard !isLoading, !isResetting else { return }
        isResetting = true
        defer { isResetting = false }
        await cancelGeneration()
        session = container.map { makeSession($0) }
        messages = []
        error = nil
    }

    private func cancelGeneration() async {
        let task = generationTask
        task?.cancel()
        await task?.value
        generationTask = nil
    }

    private func makeSession(_ container: ModelContainer) -> ChatSession {
        ChatSession(
            container,
            instructions: "You are a helpful assistant. Answer concisely.",
            generateParameters: GenerateParameters(maxTokens: 1024, temperature: 0.6)
        )
    }
}
