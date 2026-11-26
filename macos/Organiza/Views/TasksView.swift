import SwiftUI

struct TasksView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var searchText = ""
    @State private var filterStatus: TaskStatus? = nil
    @State private var showingAddSheet = false

    @State private var newTitle = ""
    @State private var newDetails = ""
    @State private var newPriority: TaskPriority = .medium
    @State private var hasDueDate = false
    @State private var newDueDate = Date()

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private var filteredTasks: [TaskItem] {
        store.sortedTasks.filter { task in
            let matchesSearch = searchText.isEmpty ||
                task.title.localizedCaseInsensitiveContains(searchText) ||
                task.details.localizedCaseInsensitiveContains(searchText)
            let matchesStatus = filterStatus == nil || task.status == filterStatus
            return matchesSearch && matchesStatus
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tareas")
                        .font(.title2.weight(.semibold))
                    Text("\(store.sortedTasks.filter { $0.status != .completed }.count) pendientes")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Picker("Estado", selection: $filterStatus) {
                    Text("Todas").tag(TaskStatus?.none)
                    ForEach(TaskStatus.allCases) { status in
                        Text(status.rawValue).tag(TaskStatus?.some(status))
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 340)

                Button {
                    showingAddSheet = true
                } label: {
                    Label("Nueva tarea", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(20)

            Divider()

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Buscar tareas...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            if filteredTasks.isEmpty {
                ContentUnavailableView(
                    "Sin tareas registradas",
                    systemImage: "checklist",
                    description: Text("Agrega una tarea con el botón Nueva tarea.")
                )
            } else {
                List {
                    ForEach(filteredTasks) { task in
                        HStack(alignment: .top, spacing: 12) {
                            Button {
                                store.toggleTaskCompletion(task.id)
                            } label: {
                                Image(systemName: task.status == .completed ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(task.status == .completed ? .green : .secondary)
                            }
                            .buttonStyle(.borderless)
                            .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(task.title)
                                    .font(.headline)
                                    .strikethrough(task.status == .completed)
                                    .foregroundStyle(task.status == .completed ? .secondary : .primary)

                                if !task.details.isEmpty {
                                    Text(task.details)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }

                                HStack(spacing: 8) {
                                    Text("Prioridad: \(task.priority.rawValue)")
                                    Text("·")
                                    Text(task.status.rawValue)
                                    if !task.dueDate.isEmpty {
                                        Text("·")
                                        Text("Vence: \(task.dueDate)")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Menu {
                                ForEach(TaskStatus.allCases) { st in
                                    Button(st.rawValue) {
                                        store.updateTaskStatus(task.id, status: st)
                                    }
                                }
                                Divider()
                                Button("Eliminar", role: .destructive) {
                                    store.deleteTask(task.id)
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .menuStyle(.borderlessButton)
                            .frame(width: 28)
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nueva tarea")
                    .font(.title3.weight(.semibold))

                TextField("Título de la tarea", text: $newTitle)
                    .textFieldStyle(.roundedBorder)

                TextField("Descripción o detalles", text: $newDetails, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Picker("Prioridad", selection: $newPriority) {
                        ForEach(TaskPriority.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .frame(width: 200)

                    Spacer()
                }

                Toggle("Asignar fecha límite", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Fecha límite", selection: $newDueDate, displayedComponents: .date)
                }

                HStack {
                    Spacer()
                    Button("Cancelar") {
                        resetForm()
                        showingAddSheet = false
                    }
                    Button("Guardar tarea") {
                        let dateStr = hasDueDate ? Self.dateFormatter.string(from: newDueDate) : ""
                        store.addTask(
                            title: newTitle,
                            details: newDetails,
                            priority: newPriority,
                            dueDate: dateStr
                        )
                        resetForm()
                        showingAddSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 440)
        }
    }

    private func resetForm() {
        newTitle = ""
        newDetails = ""
        newPriority = .medium
        hasDueDate = false
        newDueDate = Date()
    }
}
