//
//  CategoriesView.swift
//  Centi
//
//  Created by Justin Goi on 13/1/2026.
//

import Charts
import SwiftData
import SwiftUI

struct CategoriesView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var categories: [Category]
    @Query private var transactions: [Transactions]
    @StateObject private var currencyManager = CurrencyManager.shared
    @State private var selectedTimeRange: TimeRange = .month
    @State private var currentDate = Date()
    @State private var selectedCurrency: String?

    enum TimeRange: String, CaseIterable {
        case day = "Day"
        case week = "Week"
        case month = "Month"
        case year = "Year"
        case all = "All"

        var component: Calendar.Component? {
            switch self {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            case .all: nil
            }
        }
    }

    struct CategoryData: Identifiable {
        var id: String { category?.id.uuidString ?? "history:\(name)" }
        let name: String
        let category: Category?
        let transactions: [Transactions]
        let netAmount: Double
        let chartAmount: Double

        var title: String { name.isEmpty ? String(localized: "Uncategorized") : name }
        var activeCategory: Category? { category?.archivedAt == nil ? category : nil }
        var color: Color { category.map { Color($0.color) } ?? .secondary }
    }

    var body: some View {
        let byCurrency = Dictionary(grouping: transactionsInPeriod, by: transactionCurrency)
        let currencies = byCurrency.keys.sorted()
        let currency = activeCurrency(from: currencies)
        let periodTransactions = byCurrency[currency, default: []]
        let categoryData = breakdown(for: periodTransactions)
        let chartData = categoryData.filter { $0.chartAmount > 0 && $0.chartAmount.isFinite }
        let income = periodTransactions.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
        let expenses = periodTransactions.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }

        NavigationStack {
            List {
                Section {
                    timeControls
                        .listRowSeparator(.hidden)

                    if currencies.count > 1 {
                        Picker("Currency", selection: Binding(
                            get: { currency },
                            set: { selectedCurrency = $0 }
                        )) {
                            ForEach(currencies, id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                    }

                    CategoryBreakdownChart(data: chartData, currency: currency)
                        .listRowSeparator(.hidden)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            summaryCard("Income", amount: income, currency: currency, color: .green)
                            summaryCard("Expenses", amount: expenses, currency: currency, color: .red)
                        }
                        VStack(spacing: 8) {
                            summaryCard("Income", amount: income, currency: currency, color: .green)
                            summaryCard("Expenses", amount: expenses, currency: currency, color: .red)
                        }
                    }
                }

                Section("Categories") {
                    ForEach(categoryData) { data in
                        NavigationLink {
                            CategoryDetailView(
                                name: data.title,
                                category: data.activeCategory,
                                transactions: data.transactions
                            )
                        } label: {
                            categoryRow(data, currency: currency)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Categories")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Today") { currentDate = Date() }
                        .disabled(calendar.isDateInToday(currentDate) || selectedTimeRange == .all)
                }
            }
        }
    }

    private var timeControls: some View {
        VStack(spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                timeRangePicker.pickerStyle(.menu)
            } else {
                timeRangePicker.pickerStyle(.segmented)
            }

            HStack {
                Button(action: { moveDate(by: -1) }) {
                    Label("Previous Period", systemImage: "chevron.backward")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(selectedTimeRange == .all)

                Text(formattedDateRange)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                Button(action: { moveDate(by: 1) }) {
                    Label("Next Period", systemImage: "chevron.forward")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(dateInterval.map { $0.end > Date() } ?? true)
            }
            .buttonStyle(.borderless)
        }
    }

    private var timeRangePicker: some View {
        Picker("Time Range", selection: $selectedTimeRange) {
            ForEach(TimeRange.allCases, id: \.self) { range in
                Text(range.rawValue).tag(range)
            }
        }
    }

    private func categoryRow(_ data: CategoryData, currency: String) -> some View {
        HStack {
            Label {
                Text(data.title)
                    .font(.headline)
            } icon: {
                Image(systemName: data.category?.icon ?? "tag")
                    .foregroundStyle(data.color)
                    .frame(width: 36, height: 36)
                    .background(data.color.opacity(0.1), in: .circle)
            }

            Spacer()

            VStack(alignment: .trailing) {
                Text(data.netAmount, format: .currency(code: currency))
                    .fontWeight(.semibold)
                    .foregroundStyle(data.netAmount < 0 ? Color.red : (data.netAmount > 0 ? .green : .primary))
                    .contentTransition(.numericText(value: data.netAmount))
                    .animation(.easeInOut, value: data.netAmount)

                Text(data.transactions.count == 1 ? "1 transaction" : "\(data.transactions.count) transactions")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func summaryCard(_ title: LocalizedStringKey, amount: Double, currency: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(amount, format: .currency(code: currency))
                .font(.headline)
                .foregroundStyle(color)
                .contentTransition(.numericText(value: amount))
                .animation(.easeInOut, value: amount)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 12))
    }

    private func transactionCurrency(_ transaction: Transactions) -> String {
        transaction.account?.currency ?? currencyManager.defaultCurrency
    }

    private func activeCurrency(from currencies: [String]) -> String {
        if let selectedCurrency, currencies.contains(selectedCurrency) { return selectedCurrency }
        let defaultCurrency = currencyManager.defaultCurrency
        if currencies.contains(defaultCurrency) { return defaultCurrency }
        return currencies.first ?? defaultCurrency
    }

    private var transactionsInPeriod: [Transactions] {
        guard let dateInterval else { return transactions }
        return transactions.filter { $0.date >= dateInterval.start && $0.date < dateInterval.end }
    }

    private func breakdown(for transactions: [Transactions]) -> [CategoryData] {
        let groupedTransactions = Dictionary(grouping: transactions, by: \.category)
        let catalog = Dictionary(categories.map { ($0.name, $0) }) { existing, incoming in
            existing.archivedAt == nil ? existing : incoming
        }
        let activeNames = categories.filter { $0.archivedAt == nil }.map(\.name)

        return Set(activeNames).union(groupedTransactions.keys).map { name in
            let entries = groupedTransactions[name, default: []]
            var netAmount = 0.0
            var chartAmount = 0.0
            for transaction in entries where transaction.amount.isFinite {
                chartAmount += abs(transaction.amount)
                switch transaction.type {
                case .income: netAmount += transaction.amount
                case .expense: netAmount -= transaction.amount
                case .transfer: break
                }
            }

            return CategoryData(
                name: name,
                category: catalog[name],
                transactions: entries,
                netAmount: netAmount,
                chartAmount: chartAmount
            )
        }.sorted {
            if abs($0.netAmount) != abs($1.netAmount) { return abs($0.netAmount) > abs($1.netAmount) }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    private var dateInterval: DateInterval? {
        guard let component = selectedTimeRange.component else { return nil }
        return calendar.dateInterval(of: component, for: currentDate)
    }

    private func moveDate(by step: Int) {
        guard let component = selectedTimeRange.component, let dateInterval else { return }
        currentDate = calendar.date(byAdding: component, value: step, to: dateInterval.start) ?? currentDate
    }

    private var formattedDateRange: String {
        switch selectedTimeRange {
        case .day:
            return calendar.isDateInToday(currentDate) ? String(localized: "Today") : currentDate.formatted(date: .abbreviated, time: .omitted)
        case .week:
            guard let dateInterval else { return "" }
            let lastDay = dateInterval.end.addingTimeInterval(-1)
            return (dateInterval.start..<lastDay).formatted(.interval.month(.abbreviated).day())
        case .month:
            return currentDate.formatted(.dateTime.month(.wide).year())
        case .year:
            return currentDate.formatted(.dateTime.year())
        case .all:
            return String(localized: "All Time")
        }
    }
}

private struct CategoryBreakdownChart: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let data: [CategoriesView.CategoryData]
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category Breakdown")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if data.isEmpty {
                Text("No category activity for this period.")
                    .foregroundStyle(.secondary)
            } else {
                Chart(data) { category in
                    SectorMark(angle: .value("Transaction Volume", category.chartAmount))
                        .foregroundStyle(by: .value("Category", category.title))
                        .accessibilityLabel(category.title)
                        .accessibilityValue(category.chartAmount.formatted(.currency(code: currency)))
                }
                .chartLegend(
                    position: horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize ? .trailing : .bottom,
                    alignment: .center
                )
                .frame(minHeight: 220)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Transaction volume by category")
            }
        }
        .padding(.vertical, 8)
    }
}
