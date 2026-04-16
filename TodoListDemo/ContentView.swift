import SwiftUI

// MARK: - MODEL
// Model utama untuk satu item tugas.
// Codable dipakai agar objek bisa di-encode/decode ke JSON untuk persistence.
struct Task: Identifiable, Equatable, Codable {
    // ID unik agar SwiftUI bisa membedakan setiap task di List.
    var id: UUID = UUID()
    // Data inti task.
    var title: String
    var description: String
    var dueDate: Date
    var priority: String
    var isCompleted: Bool
}

// MARK: - MAIN VIEW
struct ContentView: View {

    /// Tasks disinkronkan ke Cloud Firestore (bukan UserDefaults).
    @StateObject private var taskStore = TaskStore()
    // Workflow presentasi modal tambah task.
    @State private var showAddTask = false
    // State filter list: All / Completed / Pending.
    @State private var filter: String = "All"
    // State tampilan tema gelap/terang.
    @State private var isDarkMode = false

    var body: some View {
        NavigationView {
            VStack {

                // MARK: - FILTER
                // Data flow filter:
                // perubahan `filter` -> computed `filteredTasks` -> List ter-render ulang.
                Picker("Filter", selection: $filter) {
                    Text("All").tag("All")
                    Text("Completed").tag("Completed")
                    Text("Pending").tag("Pending")
                }
                .pickerStyle(SegmentedPickerStyle())
                .padding()

                if let err = taskStore.lastWriteError {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.red)
                        .padding(.horizontal)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // MARK: - TASK LIST
                List {
                    ForEach(filteredTasks) { task in
                        NavigationLink(destination: TaskDetailView(task: taskStore.binding(for: task))) {
                            TaskRow(task: taskStore.binding(for: task))
                        }
                    }
                    // Swipe delete di list memanggil workflow hapus terpusat.
                    .onDelete(perform: deleteTask)
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle("My Tasks")

            // 🌗 + ➕ TOOLBAR
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {

                    // 🌗 DARK MODE ICON BUTTON
                    Button {
                        withAnimation {
                            // Toggle state tema -> seluruh view mengikuti preferredColorScheme.
                            isDarkMode.toggle()
                        }
                    } label: {
                        Image(systemName: isDarkMode ? "moon.fill" : "sun.max.fill")
                            .font(.title3)
                            .foregroundColor(isDarkMode ? .yellow : .orange)
                            .rotationEffect(.degrees(isDarkMode ? 180 : 0))
                            .animation(.easeInOut(duration: 0.3), value: isDarkMode)
                    }

                    // ➕ ADD TASK BUTTON
                    Button {
                        // Buka/tutup sheet AddTaskView.
                        showAddTask.toggle()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }

            // Sheet menerima Binding agar AddTaskView bisa menambah data langsung ke sumber utama.
            .sheet(isPresented: $showAddTask) {
                AddTaskView(taskStore: taskStore)
            }
        }
        // Workflow tema: state `isDarkMode` menjadi sumber truth untuk color scheme.
        .preferredColorScheme(isDarkMode ? .dark : .light)
    }

    // MARK: - FILTERED TASKS
    // Computed property ini adalah pusat alur data untuk tampilan list terfilter.
    var filteredTasks: [Task] {
        switch filter {
        case "Completed":
            return taskStore.tasks.filter { $0.isCompleted }
        case "Pending":
            return taskStore.tasks.filter { !$0.isCompleted }
        default:
            return taskStore.tasks
        }
    }

    // MARK: - DELETE TASK
    private func deleteTask(at offsets: IndexSet) {
        let tasksToDelete = offsets.map { filteredTasks[$0] }
        for task in tasksToDelete {
            taskStore.deleteTask(task)
        }
    }
}

/////////////////////////////////////////////////////

// MARK: - TASK ROW
struct TaskRow: View {

    // Binding membuat perubahan di row (mis. checkbox) langsung sinkron ke parent state.
    @Binding var task: Task

    var body: some View {
        HStack {
            // Indikator visual prioritas task.
            Circle()
                .fill(colorForPriority(task.priority))
                .frame(width: 12, height: 12)

            VStack(alignment: .leading, spacing: 6) {
                Text(task.title)
                    .font(.headline)
                    .strikethrough(task.isCompleted)

                Text(task.description)
                    .font(.subheadline)
                    .foregroundColor(.gray)

                Text(task.dueDate, style: .date)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                withAnimation {
                    // Toggle status selesai -> memicu update UI + auto save dari parent.
                    task.isCompleted.toggle()
                }
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(task.isCompleted ? .green : .gray)
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .padding(.vertical, 6)
    }

    // Mapping nilai prioritas ke warna agar konsisten di seluruh tampilan row.
    func colorForPriority(_ priority: String) -> Color {
        switch priority {
        case "High": return .red
        case "Medium": return .orange
        default: return .green
        }
    }
}

/////////////////////////////////////////////////////

// MARK: - ADD TASK VIEW
struct AddTaskView: View {

    // Dipakai untuk menutup sheet setelah save/cancel.
    @Environment(\.dismiss) var dismiss
    @ObservedObject var taskStore: TaskStore

    // State input form.
    @State private var title = ""
    @State private var description = ""
    @State private var dueDate = Date()
    @State private var priority = "Medium"
    @State private var isSaving = false

    // Sumber data opsi prioritas.
    let priorities = ["Low", "Medium", "High"]

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Task Info")) {
                    TextField("Title", text: $title)
                    TextField("Description", text: $description)
                }

                Section(header: Text("Details")) {
                    DatePicker("Due Date", selection: $dueDate)
                    Picker("Priority", selection: $priority) {
                        ForEach(priorities, id: \.self) { Text($0) }
                    }
                }
            }
            .navigationTitle("Add Task")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        isSaving = true
                        let newTask = Task(title: title, description: description, dueDate: dueDate, priority: priority, isCompleted: false)
                        taskStore.addTask(newTask) { error in
                            isSaving = false
                            if error == nil {
                                dismiss()
                            }
                        }
                    }
                    .disabled(title.isEmpty || isSaving)
                }

                ToolbarItem(placement: .cancellationAction) {
                    // Tutup tanpa mengubah data.
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/////////////////////////////////////////////////////

// MARK: - DETAIL VIEW
struct TaskDetailView: View {

    // Binding agar edit status completed di detail langsung mengubah data parent.
    @Binding var task: Task

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(task.title).font(.largeTitle).bold()
            Text(task.description).foregroundColor(.gray)

            HStack {
                Text("Due:")
                Spacer()
                Text(task.dueDate, style: .date)
            }

            HStack {
                Text("Priority:")
                Spacer()
                Text(task.priority).foregroundColor(colorForPriority(task.priority))
            }

            // Workflow detail: perubahan toggle langsung update ke state induk.
            Toggle("Completed", isOn: $task.isCompleted)
            Spacer()
        }
        .padding()
        .navigationTitle("Task Detail")
    }

    // Mapping prioritas ke warna untuk tampilan pada halaman detail.
    func colorForPriority(_ priority: String) -> Color {
        switch priority {
        case "High": return .red
        case "Medium": return .orange
        default: return .green
        }
    }
}
