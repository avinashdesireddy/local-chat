import SwiftUI

struct ChatView: View {
    @Bindable var vm: ChatViewModel
    @State private var input = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if vm.isLoading {
                    VStack(spacing: 12) {
                        Spacer()
                        ProgressView(value: vm.downloadProgress)
                            .padding(.horizontal, 40)
                        Text("Loading \(vm.selected.name)… \(Int(vm.downloadProgress * 100))%")
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                    }
                } else if !vm.isReady {
                    VStack(spacing: 16) {
                        Spacer()
                        Text("Run a Hugging Face model on this iPhone")
                            .font(.headline)
                        Picker("Model", selection: $vm.selected) {
                            ForEach(ModelChoice.all) { Text($0.name).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Button("Download & start") { Task { await vm.loadModel() } }
                            .buttonStyle(.borderedProminent)
                        if let e = vm.error { Text(e).font(.footnote).foregroundStyle(.red).padding() }
                        Spacer()
                    }
                } else {
                    messageList
                    if let e = vm.error {
                        Text(e).font(.footnote).foregroundStyle(.red).padding(.horizontal)
                    }
                    inputBar
                }
            }
            .navigationTitle("LocalChat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if vm.isReady {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Models") { vm.isReady = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await vm.newChat() } } label: { Image(systemName: "square.and.pencil") }
                    }
                }
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(vm.messages) { m in
                        bubble(m).id(m.id)
                    }
                }
                .padding()
            }
            .onChange(of: vm.messages.last?.text) {
                if let id = vm.messages.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
    }

    private func bubble(_ m: Message) -> some View {
        HStack {
            if m.role == .user { Spacer(minLength: 40) }
            Text(m.text.isEmpty ? "…" : m.text)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(m.role == .user ? Color.accentColor : Color(.secondarySystemBackground))
                .foregroundStyle(m.role == .user ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .textSelection(.enabled)
            if m.role == .assistant { Spacer(minLength: 40) }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Message", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 20))
            Button {
                if vm.isGenerating {
                    vm.stop()
                } else {
                    let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    input = ""
                    vm.send(t)
                }
            } label: {
                Image(systemName: vm.isGenerating ? "stop.circle.fill" : "arrow.up.circle.fill")
                    .font(.system(size: 34))
            }
        }
        .padding()
    }
}
