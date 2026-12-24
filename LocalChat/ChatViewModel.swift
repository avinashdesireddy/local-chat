import Foundation
import HuggingFace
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

    private var session: ChatSession?
    private var generationTask: Task<Void, Never>?

    func loadModel() async {
        isLoading = true
        isReady = false
        error = nil
        downloadProgress = 0
        messages = []
        defer { isLoading = false }
        do {
            let container = try await #huggingFaceLoadModelContainer(
                configuration: ModelConfiguration(id: selected.repo)
            ) { [weak self] progress in
                Task { @MainActor in self?.downloadProgress = progress.fractionCompleted }
            }
            session = ChatSession(
                container,
                instructions: "You are a helpful assistant. Answer concisely.",
                generateParameters: GenerateParameters(maxTokens: 1024, temperature: 0.6)
            )
            isReady = true
        } catch {
            self.error = error.localizedDescription
        }
    }

    func send(_ text: String) {
        guard let session, !isGenerating else { return }
        messages.append(Message(role: .user, text: text))
        messages.append(Message(role: .assistant, text: ""))
        let index = messages.count - 1
        isGenerating = true
        generationTask = Task {
            do {
                for try await chunk in session.streamResponse(to: text) {
                    messages[index].text += chunk
                }
            } catch {
                if !(error is CancellationError) { self.error = error.localizedDescription }
            }
            isGenerating = false
        }
    }

    func stop() { generationTask?.cancel() }

    func newChat() async {
        stop()
        await session?.clear()
        messages = []
    }
}
