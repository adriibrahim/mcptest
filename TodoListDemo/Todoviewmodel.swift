import Foundation
import FirebaseFirestore


final class ToDoViewModel: ObservableObject {
    @Published var items: [ToDoItem] = []
    @Published var isLoading = false
    @Published var showError = false
    @Published var errorMessage = ""

    private let db = Firestore.firestore()
    private lazy var todosRef = db.collection("todos")
    private var listener: ListenerRegistration?

    init() {
        fetchTodos()
    }

    deinit {
        listener?.remove()
    }

    var doneCount: Int {
        items.filter { $0.isDone }.count
    }

    func fetchTodos() {
        isLoading = true
        listener?.remove()
        listener = todosRef
            .order(by: "createdAt", descending: false)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                self.isLoading = false

                if let error = error {
                    self.presentError(error)
                    return
                }

                guard let documents = snapshot?.documents else {
                    self.items = []
                    return
                }

                self.items = documents.compactMap { document in
                    try? document.data(as: ToDoItem.self)
                }
            }
    }

    func add(_ item: ToDoItem) {
        do {
            _ = try todosRef.addDocument(from: item)
        } catch {
            presentError(error)
        }
    }

    func update(_ item: ToDoItem) {
        guard let id = item.id else {
            presentMessage("Task id is missing, cannot update.")
            return
        }

        do {
            try todosRef.document(id).setData(from: item, merge: true)
        } catch {
            presentError(error)
        }
    }

    func delete(id: String) {
        todosRef.document(id).delete { [weak self] error in
            guard let self = self, let error = error else { return }
            self.presentError(error)
        }
    }

    func toggleDone(item: ToDoItem) {
        guard let id = item.id else {
            presentMessage("Task id is missing, cannot toggle status.")
            return
        }

        todosRef.document(id).updateData(["isDone": !item.isDone]) { [weak self] error in
            guard let self = self, let error = error else { return }
            self.presentError(error)
        }
    }

    private func presentError(_ error: Error) {
        presentMessage(error.localizedDescription)
    }

    private func presentMessage(_ message: String) {
        errorMessage = message
        showError = true
    }
}
