//
//  CategoryManagementView.swift
//  Centi
//
//  Created by Justin Goi on 4/9/2025.
//

import SwiftUI
import SwiftData

struct CategoryManagementView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var categories: [Category]

    @State private var editor: EditorPresentation?
    @State private var categoryName = ""
    @State private var categoryType: Transactions.TransactionType = .expense
    @State private var selectedIcon = "tag"
    @State private var showingResetAlert = false
    @State private var showingChangeError = false
    @State private var showingEditorError = false

    private struct EditorPresentation: Identifiable {
        let id = UUID()
        let category: Category?
    }

    private let availableIcons = [
        "tag", "cart", "car", "house", "gamecontroller",
        "heart", "airplane", "book", "scissors", "bag", "fork.knife"
    ]

    var body: some View {
        let activeCategories = Category.ordered(categories.filter { $0.archivedAt == nil })

        NavigationStack {
            List {
                Section {
                    ForEach(activeCategories) { category in
                        categoryRow(category)
                    }
                    .onMove { source, destination in
                        moveCategories(activeCategories, from: source, to: destination)
                    }
                } footer: {
                    if activeCategories.count > 1 {
                        Text("Touch and hold a category, then drag it to change its order.")
                    }
                }

                Section {
                    Button {
                        openEditor()
                    } label: {
                        Label("Add Category", systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    Button("Reset Categories", role: .destructive) {
                        showingResetAlert = true
                    }
                }
            }
            .navigationTitle("Categories")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $editor) { presentation in
                categoryEditor(for: presentation.category)
            }
            .alert("Reset Categories", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Reset", role: .destructive, action: resetCategories)
            } message: {
                Text("This restores the original category list and order. Existing transactions keep their category names.")
            }
            .alert("Couldn’t Update Categories", isPresented: $showingChangeError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Try again.")
            }
        }
    }

    private func categoryRow(_ category: Category) -> some View {
        HStack {
            Label(category.name, systemImage: category.icon)
            Spacer()
            Text(category.type.rawValue)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                archive(category)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                openEditor(category)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
            .help("Edit")
        }
    }

    private func categoryEditor(for category: Category?) -> some View {
        let nameInUse = nameIsInUse(excluding: category)
        return NavigationStack {
            Form {
                Section {
                    TextField("Category Name", text: $categoryName)
                    Picker("Type", selection: $categoryType) {
                        Text("Expense").tag(Transactions.TransactionType.expense)
                        Text("Income").tag(Transactions.TransactionType.income)
                        Text("Transfer").tag(Transactions.TransactionType.transfer)
                    }
                    Picker("Icon", selection: $selectedIcon) {
                        ForEach(editorIcons, id: \.self) { icon in
                            Label(icon.capitalized, systemImage: icon)
                                .tag(icon)
                        }
                    }
                } header: {
                    Text("Category Details")
                } footer: {
                    if nameInUse {
                        Text("That category name is already in use.")
                    }
                }

                Section {
                    Label(categoryName.isEmpty ? "Preview" : categoryName, systemImage: selectedIcon)
                }
            }
            .navigationTitle(category == nil ? "Add Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { editor = nil }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(category == nil ? "Add" : "Save") { saveCategory(editing: category) }
                        .disabled(trimmedName.isEmpty || nameInUse)
                }
            }
            .alert("Couldn’t Save Category", isPresented: $showingEditorError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Try again.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedName: String {
        categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func nameIsInUse(excluding category: Category?) -> Bool {
        guard trimmedName != category?.name else { return false }
        return categories.contains {
            $0.archivedAt == nil && $0.id != category?.id &&
            $0.name.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame
        }
    }

    private var editorIcons: [String] {
        availableIcons.contains(selectedIcon) ? availableIcons : [selectedIcon] + availableIcons
    }

    private func openEditor(_ category: Category? = nil) {
        categoryName = category?.name ?? ""
        categoryType = category?.type ?? .expense
        selectedIcon = category?.icon ?? "tag"
        editor = EditorPresentation(category: category)
    }

    private func saveCategory(editing categoryToEdit: Category?) {
        let name = trimmedName
        guard !name.isEmpty, !nameIsInUse(excluding: categoryToEdit) else { return }

        do {
            let archivedMatch = categories.first {
                $0.archivedAt != nil && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
            if let category = categoryToEdit ?? archivedMatch {
                try category.rename(to: name, in: modelContext)
                category.icon = selectedIcon
                category.type = categoryType
                category.archivedAt = nil
            } else {
                modelContext.insert(Category(name: name, icon: selectedIcon, type: categoryType))
            }
            try modelContext.save()
            editor = nil
        } catch {
            modelContext.rollback()
            showingEditorError = true
        }
    }

    private func archive(_ category: Category) {
        updateCatalog {
            category.archivedAt = Date()
            category.manualSortOrder = nil
        }
    }

    private func moveCategories(_ categories: [Category], from source: IndexSet, to destination: Int) {
        var reordered = categories
        reordered.move(fromOffsets: source, toOffset: destination)
        guard reordered.map(\.id) != categories.map(\.id) else { return }

        updateCatalog {
            for (index, category) in reordered.enumerated() {
                category.manualSortOrder = index
            }
        }
    }

    private func resetCategories() {
        updateCatalog {
            Category.restoreDefaults(in: modelContext, categories: categories)
        }
    }

    private func updateCatalog(_ change: () -> Void) {
        change()
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            showingChangeError = true
        }
    }
}
