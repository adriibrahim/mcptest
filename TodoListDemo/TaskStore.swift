import Foundation
import SwiftUI
import FirebaseCore
import FirebaseFirestore

/// Firestore path: top-level `tasks/{taskUUID}` (no Auth).
///
/// **Firestore rules** (paste exactly, then Publish):
/// ```
/// rules_version = '2';
/// service cloud.firestore {
///   match /databases/{database}/documents {
///     match /tasks/{taskId} {
///       allow read, write: if true;
///     }
///   }
/// }
/// ```
///
/// **App Check:** If Firestore requests fail with permission / UNAUTHENTICATED in DEBUG, register the
/// debug token from the Xcode console (Firebase App Check), or disable enforcement for Firestore.
final class TaskStore: ObservableObject {
    @Published private(set) var tasks: [Task] = []
    @Published var lastWriteError: String?

    private let db: Firestore
    private var tasksListener: ListenerRegistration?
    private static let localStorageKey = "savedTasks"

    private var tasksCollection: CollectionReference {
        db.collection("tasks")
    }

    init() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        db = Firestore.firestore()
        tasks = Self.loadLocalTasks()
        attachTasksListener()
    }

    deinit {
        tasksListener?.remove()
    }

    private static func loadLocalTasks() -> [Task] {
        guard let data = UserDefaults.standard.data(forKey: localStorageKey) else { return [] }
        return (try? JSONDecoder().decode([Task].self, from: data)) ?? []
    }

    private func persistLocal(_ list: [Task]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        UserDefaults.standard.set(data, forKey: Self.localStorageKey)
    }

    private static func describeFirestoreError(_ error: Error) -> String {
        let err = error as NSError
        let underlying = err.userInfo[NSUnderlyingErrorKey] as? NSError
        let extra = underlying.map { " (\($0.localizedDescription))" } ?? ""
        return "\(error.localizedDescription)\(extra) [\(err.domain) \(err.code)]"
    }

    private func applySnapshotDocuments(_ documents: [QueryDocumentSnapshot]) {
        let serverTasks: [Task] = documents
            .compactMap { TaskStore.task(from: $0) }
            .sorted { $0.dueDate < $1.dueDate }

        let serverIds = Set(serverTasks.map(\.id))
        var merged = serverTasks
        for t in tasks where !serverIds.contains(t.id) {
            merged.append(t)
        }
        merged.sort { $0.dueDate < $1.dueDate }
        tasks = merged
        persistLocal(merged)
    }

    private func attachTasksListener() {
        tasksListener?.remove()
        tasksListener = tasksCollection.addSnapshotListener { [weak self] snapshot, error in
            guard let self else { return }
            if let error {
                let msg = Self.describeFirestoreError(error)
                print("Firestore listen error: \(msg)")
                DispatchQueue.main.async {
                    self.lastWriteError =
                        "Cloud sync error: \(msg). Tasks below are saved on this device. Check rules, network, and App Check (see TaskStore header)."
                }
                return
            }
            guard let documents = snapshot?.documents else { return }
            DispatchQueue.main.async {
                self.applySnapshotDocuments(documents)
                self.lastWriteError = nil
            }
        }
    }

    private static func task(from doc: QueryDocumentSnapshot) -> Task? {
        let d = doc.data()
        guard let title = d["title"] as? String,
              let description = d["description"] as? String,
              let priority = d["priority"] as? String,
              let isCompleted = d["isCompleted"] as? Bool else {
            return nil
        }
        let dueDate: Date
        if let ts = d["dueDate"] as? Timestamp {
            dueDate = ts.dateValue()
        } else {
            dueDate = Date()
        }
        let id = UUID(uuidString: doc.documentID) ?? UUID()
        return Task(id: id, title: title, description: description, dueDate: dueDate, priority: priority, isCompleted: isCompleted)
    }

    private static func firestoreData(for task: Task) -> [String: Any] {
        [
            "title": task.title,
            "description": task.description,
            "dueDate": Timestamp(date: task.dueDate),
            "priority": task.priority,
            "isCompleted": task.isCompleted
        ]
    }

    func addTask(_ task: Task, completion: ((Error?) -> Void)? = nil) {
        if !tasks.contains(where: { $0.id == task.id }) {
            tasks = (tasks + [task]).sorted { $0.dueDate < $1.dueDate }
            persistLocal(tasks)
        }

        tasksCollection.document(task.id.uuidString).setData(Self.firestoreData(for: task)) { [weak self] err in
            DispatchQueue.main.async {
                if let err {
                    let msg = Self.describeFirestoreError(err)
                    print("addTask error: \(msg)")
                    self?.lastWriteError =
                        "Cloud save error: \(msg). Task is kept on this device. Verify Firestore rules + App Check."
                } else {
                    self?.lastWriteError = nil
                }
                completion?(err)
            }
        }
    }

    func updateTask(_ task: Task) {
        if let idx = tasks.firstIndex(where: { $0.id == task.id }) {
            var copy = tasks
            copy[idx] = task
            tasks = copy.sorted { $0.dueDate < $1.dueDate }
            persistLocal(tasks)
        }

        tasksCollection.document(task.id.uuidString).setData(Self.firestoreData(for: task), merge: true) { [weak self] err in
            DispatchQueue.main.async {
                if let err {
                    self?.lastWriteError = "Cloud update error: \(Self.describeFirestoreError(err))"
                }
            }
        }
    }

    func deleteTask(_ task: Task) {
        tasks = tasks.filter { $0.id != task.id }
        persistLocal(tasks)

        tasksCollection.document(task.id.uuidString).delete { [weak self] err in
            DispatchQueue.main.async {
                if let err {
                    self?.lastWriteError = "Cloud delete error: \(Self.describeFirestoreError(err))"
                }
            }
        }
    }

    func binding(for task: Task) -> Binding<Task> {
        Binding(
            get: {
                self.tasks.first(where: { $0.id == task.id }) ?? task
            },
            set: { self.updateTask($0) }
        )
    }
}
