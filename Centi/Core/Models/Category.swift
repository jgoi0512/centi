//
//  Category.swift
//  Centi
//
//  Created by Justin Goi on 4/9/2025.
//

import SwiftUI
import SwiftData

@Model
final class Category {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "tag"
    var color: String = "appBlue"
    var isDefault: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    var typeName: String?
    var manualSortOrder: Int?
    // Keep the name and appearance for existing transactions after removal from the catalog.
    var archivedAt: Date?
    
    init(name: String, icon: String = "tag", color: String = "appBlue", isDefault: Bool = false, type: Transactions.TransactionType = .expense) {
        self.name = name
        self.icon = icon
        self.color = color
        self.isDefault = isDefault
        self.typeName = type.rawValue
    }

    var type: Transactions.TransactionType {
        get { typeName.flatMap(Transactions.TransactionType.init(rawValue:)) ?? .expense }
        set { typeName = newValue.rawValue }
    }

    func rename(to newName: String, in context: ModelContext) throws {
        let oldName = name
        guard newName != oldName else { return }

        let otherCategoryUsesName = FetchDescriptor<Category>(predicate: #Predicate {
            $0.name == oldName && $0.archivedAt == nil
        })
        if try context.fetch(otherCategoryUsesName).allSatisfy({ $0.id == id }) {
            let matchingTransactions = FetchDescriptor<Transactions>(predicate: #Predicate {
                $0.category == oldName
            })
            for transaction in try context.fetch(matchingTransactions) {
                transaction.category = newName
            }
        }
        name = newName
    }

    private var typeOrder: Int {
        switch type {
        case .expense: 0
        case .income: 1
        case .transfer: 2
        }
    }

    static func ordered(_ categories: [Category]) -> [Category] {
        categories.sorted { lhs, rhs in
            let lhsOrder = lhs.manualSortOrder ?? Int.max
            let rhsOrder = rhs.manualSortOrder ?? Int.max
            if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
            if lhs.typeOrder != rhs.typeOrder { return lhs.typeOrder < rhs.typeOrder }
            let nameOrder = lhs.name.localizedStandardCompare(rhs.name)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return lhs.createdAt < rhs.createdAt
        }
    }

    @MainActor
    static func prepareCatalog(in context: ModelContext) throws {
        let categories = try context.fetch(FetchDescriptor<Category>())
        if categories.isEmpty {
            restoreDefaults(in: context, categories: [])
        } else {
            let legacyCategories = categories.filter { $0.typeName == nil }
            guard !legacyCategories.isEmpty else { return }

            let transactionTypes = Dictionary(grouping: try context.fetch(FetchDescriptor<Transactions>()), by: \.category)
                .mapValues { Set($0.map(\.type)) }
            for category in legacyCategories {
                let types = transactionTypes[category.name] ?? []
                category.type = types.count == 1 ? (types.first ?? .expense) : .expense
            }

            // The previous default was insertion order. Preserve a detectable saved rearrangement.
            if legacyCategories.count == categories.count {
                let creationOrder = categories.sorted { $0.createdAt < $1.createdAt }
                let previousOrder = creationOrder.sorted { $0.sortOrder < $1.sortOrder }
                if previousOrder.map(\.id) != creationOrder.map(\.id) {
                    for (index, category) in previousOrder.enumerated() {
                        category.manualSortOrder = index
                    }
                }
            }
        }
        try context.save()
    }

    @MainActor
    static func restoreDefaults(in context: ModelContext, categories: [Category]) {
        let defaults = [
            ("Food & Dining", "fork.knife", "appOrange"),
            ("Shopping", "bag", "appPurple"),
            ("Transportation", "car", "appBlue"),
            ("Bills & Utilities", "house", "appRed"),
            ("Entertainment", "gamecontroller", "appGreen"),
            ("Health & Fitness", "heart", "appPink"),
            ("Travel", "airplane", "appIndigo"),
            ("Education", "book", "appYellow"),
            ("Personal Care", "scissors", "appTeal"),
            ("Other", "tag", "appGray")
        ]

        let now = Date()
        for category in categories where category.archivedAt == nil {
            category.archivedAt = now
        }

        for (name, icon, color) in defaults {
            if let category = categories.first(where: { $0.name == name }) {
                category.icon = icon
                category.color = color
                category.type = .expense
                category.isDefault = true
                category.manualSortOrder = nil
                category.archivedAt = nil
            } else {
                context.insert(Category(name: name, icon: icon, color: color, isDefault: true))
            }
        }
    }
}
