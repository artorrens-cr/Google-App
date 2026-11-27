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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header Row matching Web Preview
                HStack(spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Tareas")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        Text("\(store.sortedTasks.filter { $0.status != .completed }.count) pendientes")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }

                    Spacer()

                    // Inline Search Box
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        TextField("Buscar tareas...", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .frame(width: 18, height: 18)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(width: 210)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OrganizaTheme.surfaceBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )

                    HStack(spacing: 2) {
                        filterButton(title: "Todas", status: nil)
                        ForEach(TaskStatus.allCases) { status in
                            filterButton(title: status.rawValue, status: status)
                        }
                    }
                    .padding(3)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(OrganizaTheme.surfaceBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )

                    Button {
                        showingAddSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Nueva tarea")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(OrganizaTheme.primaryBlue)
                        )
                        .foregroundStyle(.white)
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                // Task List Container Card
                if filteredTasks.isEmpty {
                    VStack(spacing: 8) {
                        Text("No hay tareas en esta vista")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        Text("Crea una nueva tarea o cambia el filtro de estado.")
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)

                        Button {
                            showingAddSheet = true
                        } label: {
                            Text("Crear primera tarea")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(OrganizaTheme.primaryBlue)
                                )
                                .foregroundStyle(.white)
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(OrganizaTheme.surfaceBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredTasks.enumerated()), id: \.element.id) { index, task in
                            taskRow(task)
                            if index < filteredTasks.count - 1 {
                                Rectangle()
                                    .fill(OrganizaTheme.border)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(OrganizaTheme.surfaceBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )
                }
            }
            .frame(maxWidth: 980)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(OrganizaTheme.canvasBg)
        .sheet(isPresented: $showingAddSheet) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nueva tarea")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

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
                    .frame(width: 210)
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
                    .buttonStyle(.bordered)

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
                    .tint(OrganizaTheme.primaryBlue)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 440)
            .background(OrganizaTheme.surfaceBg)
        }
    }

    private func filterButton(title: String, status: TaskStatus?) -> some View {
        let isActive = filterStatus == status
        return Button {
            filterStatus = status
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isActive ? OrganizaTheme.elevatedBg : Color.clear)
                )
                .foregroundStyle(isActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
    }

    private func taskRow(_ task: TaskItem) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Button {
                store.toggleTaskCompletion(task.id)
            } label: {
                Image(systemName: task.status == .completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(task.status == .completed ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(task.title)
                    .font(.system(size: 14, weight: .medium))
                    .strikethrough(task.status == .completed)
                    .foregroundStyle(task.status == .completed ? OrganizaTheme.textSecondary : OrganizaTheme.textPrimary)

                if !task.details.isEmpty {
                    Text(task.details)
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    Text("Prioridad \(task.priority.rawValue)")
                        .foregroundStyle(priorityColor(task.priority))
                        .fontWeight(task.priority == .high || task.priority == .urgent ? .medium : .regular)
                    Text("·")
                    Text(task.status.rawValue)
                    if !task.dueDate.isEmpty {
                        Text("·")
                        Text("Vence \(task.dueDate)")
                    }
                }
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(OrganizaTheme.textSecondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Menu {
                    ForEach(TaskStatus.allCases) { st in
                        Button(st.rawValue) {
                            store.updateTaskStatus(task.id, status: st)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(task.status.rawValue)
                            .font(.system(size: 11.5))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(OrganizaTheme.elevatedBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(OrganizaTheme.borderStrong.opacity(0.45), lineWidth: 1)
                    )
                    .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    store.deleteTask(task.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Eliminar tarea")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 15)
    }

    private func priorityColor(_ priority: TaskPriority) -> Color {
        switch priority {
        case .urgent:
            return Color(red: 0.973, green: 0.443, blue: 0.443) // red-400
        case .high:
            return Color(red: 0.984, green: 0.749, blue: 0.141) // amber-400
        default:
            return OrganizaTheme.textSecondary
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
