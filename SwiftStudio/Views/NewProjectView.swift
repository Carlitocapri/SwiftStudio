//
//  NewProjectView.swift
//  SwiftStudio
//

import SwiftUI

struct NewProjectView: View {
    @EnvironmentObject private var store: StudioStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var templateID = StudioTemplate.hello.id

    private var selectedTemplate: StudioTemplate {
        StudioTemplate.all.first { $0.id == templateID } ?? StudioTemplate.hello
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    nameSection
                    templateSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(StudioTheme.background.ignoresSafeArea())
            .navigationTitle("New Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(StudioTheme.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.createProject(name: name, template: selectedTemplate)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(StudioTheme.accent)
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Project name")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StudioTheme.textSecondary)

            TextField("MyFirstApp", text: $name)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(StudioTheme.textPrimary)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Leave it empty to use the template name.")
                .font(.system(size: 11))
                .foregroundStyle(StudioTheme.textTertiary)
        }
    }

    private var templateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Templates")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(StudioTheme.textSecondary)

            VStack(spacing: 10) {
                ForEach(StudioTemplate.all) { template in
                    templateRow(template)
                }
            }
        }
    }

    private func templateRow(_ template: StudioTemplate) -> some View {
        let isSelected = template.id == templateID
        return Button {
            templateID = template.id
        } label: {
            HStack(spacing: 14) {
                Image(systemName: template.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isSelected ? StudioTheme.accent : StudioTheme.textSecondary)
                    .frame(width: 40, height: 40)
                    .background(
                        (isSelected ? StudioTheme.accent.opacity(0.16) : StudioTheme.surfaceStrong),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text(template.tagline)
                        .font(.system(size: 12))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? StudioTheme.accent : StudioTheme.textTertiary)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? StudioTheme.accent.opacity(0.10) : StudioTheme.surface)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? StudioTheme.accent.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}
