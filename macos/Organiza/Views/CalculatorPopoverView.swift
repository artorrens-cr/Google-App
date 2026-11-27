import SwiftUI
import AppKit

struct CalculatorPopoverView: View {
    @State private var display = "0"
    @State private var accumulator: Double? = nil
    @State private var pendingOp: String? = nil
    @State private var shouldResetDisplay = false

    private let rows: [[String]] = [
        ["AC", "±", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "-"],
        ["1", "2", "3", "+"],
        ["0", ".", "⌫", "="]
    ]

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Calculadora")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(display, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Copiar resultado")
            }

            HStack {
                Spacer()
                Text(display)
                    .font(.system(size: 30, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(OrganizaTheme.canvasBg))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OrganizaTheme.border, lineWidth: 1))

            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            handleKey(key)
                        } label: {
                            Text(key)
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(buttonColor(for: key))
                                )
                                .foregroundStyle(.white)
                                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 256)
        .background(OrganizaTheme.surfaceBg)
    }

    private func buttonColor(for key: String) -> Color {
        if ["÷", "×", "-", "+", "="].contains(key) {
            return pendingOp == key
                ? Color(red: 1.000, green: 0.725, blue: 0.250)
                : Color(red: 1.000, green: 0.624, blue: 0.039)
        }
        if ["AC", "±", "%", "⌫"].contains(key) {
            return Color.white.opacity(0.16)
        }
        return Color.white.opacity(0.09)
    }

    private func handleKey(_ key: String) {
        switch key {
        case "AC":
            display = "0"
            accumulator = nil
            pendingOp = nil
            shouldResetDisplay = false
        case "±":
            if let val = Double(display), val != 0 {
                display = formatNumber(-val)
            }
        case "%":
            if let val = Double(display) {
                display = formatNumber(val / 100.0)
            }
        case "⌫":
            if shouldResetDisplay { return }
            if display.count > 1 {
                display.removeLast()
            } else {
                display = "0"
            }
        case ".":
            if shouldResetDisplay {
                display = "0."
                shouldResetDisplay = false
            } else if !display.contains(".") {
                display += "."
            }
        case "+", "-", "×", "÷":
            applyPending()
            accumulator = Double(display)
            pendingOp = key
            shouldResetDisplay = true
        case "=":
            applyPending()
            pendingOp = nil
            shouldResetDisplay = true
        default:
            if shouldResetDisplay || display == "0" {
                display = key
                shouldResetDisplay = false
            } else if display.count < 14 {
                display += key
            }
        }
    }

    private func applyPending() {
        guard let op = pendingOp, let lhs = accumulator, let rhs = Double(display) else { return }
        let result: Double
        switch op {
        case "+": result = lhs + rhs
        case "-": result = lhs - rhs
        case "×": result = lhs * rhs
        case "÷": result = rhs == 0 ? 0 : lhs / rhs
        default: result = rhs
        }
        accumulator = result
        display = formatNumber(result)
    }

    private func formatNumber(_ value: Double) -> String {
        if value.rounded() == value, abs(value) < 1e12 {
            return String(Int64(value))
        }
        return String(format: "%.6g", value)
    }
}
