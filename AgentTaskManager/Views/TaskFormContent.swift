import SwiftUI
import AppKit

struct TaskFormContent: View {
    @Bindable var viewModel: CreateEditTaskViewModel

    var body: some View {
        Form {
            Section("Task") {
                TextField("Name", text: $viewModel.name)
                FileBrowseField("Task File (.md)", path: $viewModel.taskFilePath, isDirectory: false)
                FileBrowseField("Working Directory", path: $viewModel.workingDirectory, isDirectory: true)
            }

            Section("Output") {
                FileBrowseField("Stdout Log", path: $viewModel.stdoutPath, isDirectory: false)
                FileBrowseField("Stderr Log", path: $viewModel.stderrPath, isDirectory: false)
            }

            Section("Schedule") {
                Picker("Type", selection: $viewModel.scheduleType) {
                    ForEach(CreateEditTaskViewModel.ScheduleType.allCases, id: \.self) {
                        Text($0.rawValue).tag($0)
                    }
                }
                .pickerStyle(.segmented)

                switch viewModel.scheduleType {
                case .interval:
                    HStack {
                        TextField("", value: $viewModel.intervalValue, format: .number)
                            .frame(width: 60)
                            .textFieldStyle(.roundedBorder)
                        Picker("", selection: $viewModel.intervalUnit) {
                            ForEach(CreateEditTaskViewModel.IntervalUnit.allCases, id: \.self) {
                                Text($0.rawValue).tag($0)
                            }
                        }
                        .frame(width: 100)
                        Spacer()
                    }

                case .calendar:
                    Picker("Repeat", selection: $viewModel.calendarGranularity) {
                        ForEach(CreateEditTaskViewModel.CalendarGranularity.allCases, id: \.self) {
                            Text($0.rawValue).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)

                    ForEach($viewModel.calendarEntries) { $entry in
                        CalendarEntryRow(
                            entry: $entry,
                            granularity: viewModel.calendarGranularity,
                            canRemove: viewModel.calendarEntries.count > 1
                        ) {
                            if let idx = viewModel.calendarEntries.firstIndex(where: { $0.id == entry.id }) {
                                viewModel.removeCalendarEntry(at: idx)
                            }
                        }
                    }

                    Button {
                        viewModel.addCalendarEntry()
                    } label: {
                        Label("Add Time", systemImage: "plus.circle")
                    }

                default:
                    EmptyView()
                }
            }

            Section("Advanced") {
                TextField("Claude Binary Path", text: $viewModel.claudeBinaryPath)
                Toggle("Enable on Save", isOn: $viewModel.isEnabled)
            }
        }
        .formStyle(.grouped)
    }
}

private struct FileBrowseField: View {
    let label: String
    @Binding var path: String
    let isDirectory: Bool

    init(_ label: String, path: Binding<String>, isDirectory: Bool) {
        self.label = label
        self._path = path
        self.isDirectory = isDirectory
    }

    var body: some View {
        HStack {
            TextField(label, text: $path)
            Button("Browse") {
                let panel = NSOpenPanel()
                panel.canChooseFiles = !isDirectory
                panel.canChooseDirectories = isDirectory
                panel.allowsMultipleSelection = false
                if panel.runModal() == .OK, let url = panel.url {
                    path = url.path
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}

private struct CalendarEntryRow: View {
    @Binding var entry: CreateEditTaskViewModel.CalendarEntry
    let granularity: CreateEditTaskViewModel.CalendarGranularity
    let canRemove: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack {
            DatePicker("", selection: $entry.time, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .frame(width: 90)

            if granularity == .weekly {
                Picker("", selection: $entry.weekday) {
                    Text("Sun").tag(0)
                    Text("Mon").tag(1)
                    Text("Tue").tag(2)
                    Text("Wed").tag(3)
                    Text("Thu").tag(4)
                    Text("Fri").tag(5)
                    Text("Sat").tag(6)
                }
                .frame(width: 80)
            }

            if granularity == .monthly {
                Stepper("Day \(entry.day)", value: $entry.day, in: 1...31)
                    .frame(maxWidth: 160)
            }

            Spacer()

            if canRemove {
                Button(role: .destructive) { onRemove() } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
