import SwiftUI

/// Sheet allowing the player to choose any of the 5 castles and forts, highlighting
/// each structure's chain mechanics and educational engineering focus.
struct LevelPickerSheet: View {
    @ObservedObject var controller: SiegeSceneController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(LevelDefinition.allLevels) { level in
                    let isCurrent = level.id == controller.currentLevel.id
                    Button {
                        controller.loadLevel(level)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(level.id). \(level.name)")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(level.difficulty)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(difficultyColor(level.difficulty).opacity(0.18), in: Capsule())
                                    .foregroundStyle(difficultyColor(level.difficulty))
                                if isCurrent {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }

                            Text(level.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Label("\(level.blocks.count) blocks", systemImage: "square.stack.3d.up")
                                Label("\(level.chains.count) chains", systemImage: "link")
                                Label(level.engineeringConcept, systemImage: "graduationcap")
                            }
                            .font(.caption2)
                            .foregroundStyle(.blue)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Select Castle or Fort")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func difficultyColor(_ diff: String) -> Color {
        switch diff {
        case "Beginner": return .green
        case "Intermediate": return .orange
        case "Hard": return .red
        default: return .purple
        }
    }
}
