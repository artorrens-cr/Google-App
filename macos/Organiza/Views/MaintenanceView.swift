import SwiftUI

struct MaintenanceView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var filterStatus: MaintenanceStatus? = nil
    @State private var showingAddSheet = false

    @State private var newTitle = ""
    @State private var newAsset = ""
    @State private var newType: MaintenanceType = .preventive
    @State private var newAssignee = ""
    @State private var newDate = Date()
    @State private var newNotes = ""

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    private var filteredJobs: [MaintenanceJob] {
        store.sortedMaintenanceJobs.filter { job in
            filterStatus == nil || job.status == filterStatus
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Trabajos de mantenimiento")
                        .font(.title2.weight(.semibold))
                    Text("\(store.sortedMaintenanceJobs.filter { $0.status != .completed }.count) activos")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Picker("Estado", selection: $filterStatus) {
                    Text("Todos").tag(MaintenanceStatus?.none)
                    ForEach(MaintenanceStatus.allCases) { st in
                        Text(st.rawValue).tag(MaintenanceStatus?.some(st))
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 400)

                Button {
                    showingAddSheet = true
                } label: {
                    Label("Registrar trabajo", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(20)

            Divider()

            if filteredJobs.isEmpty {
                ContentUnavailableView(
                    "Sin trabajos de mantenimiento",
                    systemImage: "wrench.and.screwdriver",
                    description: Text("Programa mantenimientos preventivos, correctivos o inspecciones.")
                )
            } else {
                List {
                    ForEach(filteredJobs) { job in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: icon(for: job.status))
                                .font(.title3)
                                .foregroundStyle(color(for: job.status))
                                .padding(.top, 2)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(job.title)
                                    .font(.headline)

                                HStack(spacing: 8) {
                                    Text("Equipo: \(job.assetName.isEmpty ? "Sin especificar" : job.assetName)")
                                    Text("·")
                                    Text(job.type.rawValue)
                                    Text("·")
                                    Text("Responsable: \(job.assignee.isEmpty ? "Sin asignar" : job.assignee)")
                                    Text("·")
                                    Text("Fecha: \(job.scheduledDate)")
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)

                                if !job.notes.isEmpty {
                                    Text(job.notes)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 2)
                                }
                            }

                            Spacer()

                            Menu {
                                ForEach(MaintenanceStatus.allCases) { status in
                                    Button(status.rawValue) {
                                        store.updateMaintenanceStatus(job.id, status: status)
                                    }
                                }
                                Divider()
                                Button("Eliminar", role: .destructive) {
                                    store.deleteMaintenanceJob(job.id)
                                }
                            } label: {
                                Text(job.status.rawValue)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(color(for: job.status).opacity(0.14))
                                    .foregroundStyle(color(for: job.status))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .menuStyle(.borderlessButton)
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Registrar trabajo de mantenimiento")
                    .font(.title3.weight(.semibold))

                TextField("Título del trabajo", text: $newTitle)
                    .textFieldStyle(.roundedBorder)

                TextField("Equipo, área o activo (ej. Servidor / HVAC-01)", text: $newAsset)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 12) {
                    Picker("Tipo", selection: $newType) {
                        ForEach(MaintenanceType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .frame(width: 210)

                    DatePicker("Fecha programada", selection: $newDate, displayedComponents: .date)
                }

                TextField("Técnico o responsable", text: $newAssignee)
                    .textFieldStyle(.roundedBorder)

                TextField("Notas técnicas o checklist", text: $newNotes, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Spacer()
                    Button("Cancelar") {
                        resetForm()
                        showingAddSheet = false
                    }
                    Button("Guardar") {
                        store.addMaintenanceJob(
                            title: newTitle,
                            assetName: newAsset,
                            type: newType,
                            assignee: newAssignee,
                            scheduledDate: Self.dateFormatter.string(from: newDate),
                            notes: newNotes
                        )
                        resetForm()
                        showingAddSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 480)
        }
    }

    private func resetForm() {
        newTitle = ""
        newAsset = ""
        newType = .preventive
        newAssignee = ""
        newDate = Date()
        newNotes = ""
    }

    private func icon(for status: MaintenanceStatus) -> String {
        switch status {
        case .scheduled: return "calendar.badge.clock"
        case .active: return "gearshape.2.fill"
        case .completed: return "checkmark.seal.fill"
        case .deferred: return "pause.circle"
        }
    }

    private func color(for status: MaintenanceStatus) -> Color {
        switch status {
        case .scheduled: return .blue
        case .active: return .orange
        case .completed: return .green
        case .deferred: return .secondary
        }
    }
}
