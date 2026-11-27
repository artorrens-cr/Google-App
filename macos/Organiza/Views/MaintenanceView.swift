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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("Trabajos de mantenimiento")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        Text("\(store.sortedMaintenanceJobs.filter { $0.status != .completed }.count) activos")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }

                    Spacer()

                    HStack(spacing: 2) {
                        filterButton(title: "Todos", status: nil)
                        ForEach(MaintenanceStatus.allCases) { status in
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
                            Text("Registrar trabajo")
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

                if filteredJobs.isEmpty {
                    VStack(spacing: 8) {
                        Text("Sin trabajos de mantenimiento registrados")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        Text("Programa trabajos preventivos, correctivos o inspecciones.")
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)

                        Button {
                            showingAddSheet = true
                        } label: {
                            Text("Registrar primer trabajo")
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
                        // Table Header
                        HStack(spacing: 12) {
                            Text("Trabajo").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Equipo / Área").frame(width: 130, alignment: .leading)
                            Text("Tipo").frame(width: 90, alignment: .leading)
                            Text("Responsable").frame(width: 120, alignment: .leading)
                            Text("Fecha").frame(width: 95, alignment: .leading)
                            Text("Estado").frame(width: 125, alignment: .leading)
                            Text("Acción").frame(width: 44, alignment: .trailing)
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(OrganizaTheme.canvasBg.opacity(0.6))

                        Rectangle()
                            .fill(OrganizaTheme.border)
                            .frame(height: 1)

                        ForEach(Array(filteredJobs.enumerated()), id: \.element.id) { index, job in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(job.title)
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                    if !job.notes.isEmpty {
                                        Text(job.notes)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(job.assetName.isEmpty ? "Sin especificar" : job.assetName)
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.85))
                                    .frame(width: 130, alignment: .leading)

                                Text(job.type.rawValue)
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.85))
                                    .frame(width: 90, alignment: .leading)

                                Text(job.assignee.isEmpty ? "Sin asignar" : job.assignee)
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.85))
                                    .frame(width: 120, alignment: .leading)

                                Text(job.scheduledDate)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .frame(width: 95, alignment: .leading)

                                Menu {
                                    ForEach(MaintenanceStatus.allCases) { status in
                                        Button(status.rawValue) {
                                            store.updateMaintenanceStatus(job.id, status: status)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(job.status.rawValue)
                                            .font(.system(size: 11.5, weight: .medium))
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.system(size: 9))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                    }
                                    .padding(.horizontal, 9)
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
                                .frame(width: 125, alignment: .leading)

                                Button {
                                    store.deleteMaintenanceJob(job.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                        .frame(width: 28, height: 28)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .frame(width: 44, alignment: .trailing)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)

                            if index < filteredJobs.count - 1 {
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
            .frame(maxWidth: 1080)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .background(OrganizaTheme.canvasBg)
        .sheet(isPresented: $showingAddSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Registrar trabajo de mantenimiento")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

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
                    .buttonStyle(.bordered)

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
                    .tint(OrganizaTheme.primaryBlue)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 480)
            .background(OrganizaTheme.surfaceBg)
        }
    }

    private func filterButton(title: String, status: MaintenanceStatus?) -> some View {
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

    private func resetForm() {
        newTitle = ""
        newAsset = ""
        newType = .preventive
        newAssignee = ""
        newDate = Date()
        newNotes = ""
    }
}
