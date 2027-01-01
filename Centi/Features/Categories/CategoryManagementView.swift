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
    @State private var showingResetAlert = false
    @State private var showingChangeError = false

    private struct EditorPresentation: Identifiable {
        let id = UUID()
        let category: Category?
    }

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
                CategoryEditor(category: presentation.category) { name, type, icon in
                    try saveCategory(name: name, type: type, icon: icon, editing: presentation.category)
                }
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

    private func openEditor(_ category: Category? = nil) {
        editor = EditorPresentation(category: category)
    }

    private func saveCategory(
        name: String,
        type: Transactions.TransactionType,
        icon: String,
        editing categoryToEdit: Category?
    ) throws {
        do {
            let archivedMatch = categories.first {
                $0.archivedAt != nil && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
            if let category = categoryToEdit ?? archivedMatch {
                try category.rename(to: name, in: modelContext)
                category.icon = icon
                category.type = type
                category.archivedAt = nil
            } else {
                modelContext.insert(Category(name: name, icon: icon, type: type))
            }
            try modelContext.save()
        } catch {
            modelContext.rollback()
            throw error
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

private struct CategoryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Category> { $0.archivedAt == nil }) private var activeCategories: [Category]

    let category: Category?
    let save: (String, Transactions.TransactionType, String) throws -> Void

    @State private var name: String
    @State private var type: Transactions.TransactionType
    @State private var selectedIcon: String
    @State private var showingSaveError = false

    private let availableIcons = [
        "tag", "cart", "car", "house", "gamecontroller",
        "heart", "airplane", "book", "scissors", "bag", "fork.knife"
    ]

    init(category: Category?, save: @escaping (String, Transactions.TransactionType, String) throws -> Void) {
        self.category = category
        self.save = save
        _name = State(initialValue: category?.name ?? "")
        _type = State(initialValue: category?.type ?? .expense)
        _selectedIcon = State(initialValue: category?.icon ?? "tag")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Category Name", text: $name)
                    Picker("Type", selection: $type) {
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
                    if nameIsInUse {
                        Text("That category name is already in use.")
                    }
                }

                Section {
                    Label(name.isEmpty ? "Preview" : name, systemImage: selectedIcon)
                }
            }
            .navigationTitle(category == nil ? "Add Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(category == nil ? "Add" : "Save", action: saveDraft)
                        .disabled(trimmedName.isEmpty || nameIsInUse)
                }
            }
            .alert("Couldn’t Save Category", isPresented: $showingSaveError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Try again.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var nameIsInUse: Bool {
        guard trimmedName != category?.name else { return false }
        return activeCategories.contains {
            $0.id != category?.id && $0.name.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame
        }
    }

    private var editorIcons: [String] {
        availableIcons.contains(selectedIcon) ? availableIcons : [selectedIcon] + availableIcons
    }

    private func saveDraft() {
        guard !trimmedName.isEmpty, !nameIsInUse else { return }
        do {
            try save(trimmedName, type, selectedIcon)
            dismiss()
        } catch {
            showingSaveError = true
        }
    }
}
