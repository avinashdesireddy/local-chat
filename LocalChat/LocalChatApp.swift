import SwiftUI

@main
struct LocalChatApp: App {
    @State private var vm = ChatViewModel()

    var body: some Scene {
        WindowGroup {
            ChatView(vm: vm)
        }
    }
}
