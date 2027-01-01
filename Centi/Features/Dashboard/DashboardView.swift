//
//  DashboardView.swift
//  Centi
//
//  Created by Justin Goi on 3/9/2025.
//

import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var accounts: [Account]
    @Query(sort: \Transactions.date, order: .reverse, animation: .default) private var transactions: [Transactions]
    @Query(filter: #Predicate<Category> { $0.archivedAt == nil }) private var categories: [Category]
    
    @State private var showingAddTransaction = false
    @State private var showingAccountPicker = false
    @State private var showingFilter = false
    @State private var selectedAccounts: Set<UUID> = []
    @State private var selectedCategories: Set<UUID> = []
    @State private var selectedTypes: Set<Transactions.TransactionType> = []
    @State private var selectedTransaction: Transactions?
    @State private var transactionToDelete: Transactions?
    @State private var showingDeleteAlert = false
    
    private var accountFilter: Set<UUID> {
        selectedAccounts.intersection(accounts.map(\.id))
    }

    private var categoryFilter: Set<String> {
        Set(categories.filter { selectedCategories.contains($0.id) }.map(\.name))
    }

    private var totalBalance: Double {
        let accountIDs = accountFilter
        return accounts.filter { accountIDs.isEmpty || accountIDs.contains($0.id) }
            .reduce(0) { $0 + $1.balance }
    }
    
    private var filteredTransactions: [Transactions] {
        let accountIDs = accountFilter
        let categoryNames = categoryFilter
        return transactions.filter { transaction in
            let accountMatch = accountIDs.isEmpty || transaction.involvesAccount(in: accountIDs)
            let categoryMatch = categoryNames.isEmpty || categoryNames.contains(transaction.category)
            let typeMatch = selectedTypes.isEmpty || selectedTypes.contains(transaction.type)
            
            return accountMatch && categoryMatch && typeMatch
        }
    }
    
    private var hasActiveFilters: Bool {
        !categoryFilter.isEmpty || !selectedTypes.isEmpty
    }
    
    private func dateLabel(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            return formatter.string(from: date)
        }
    }
    
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let showsSidebar = horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
                HStack(alignment: .top, spacing: 0) {
                    if showsSidebar {
                        ScrollView {
                            balanceCard
                                .padding()
                        }
                        .frame(width: min(geometry.size.width * 0.4, 320))
                    }

                    transactionList(showBalance: !showsSidebar)
                }
            }
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showingAddTransaction = true
                    }) {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showingAddTransaction) {
                AddTransactionView()
            }
            .sheet(isPresented: $showingAccountPicker) {
                AccountPickerView(accounts: accounts, selectedAccounts: $selectedAccounts)
            }
            .sheet(isPresented: $showingFilter) {
                TransactionFilterView(
                    selectedCategories: $selectedCategories,
                    selectedTypes: $selectedTypes
                )
            }
            .sheet(item: $selectedTransaction) { transaction in
                TransactionDetailView(transaction: transaction)
            }
            .alert("Delete Transaction", isPresented: $showingDeleteAlert) {
                Button("Cancel", role: .cancel) {
                    transactionToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let transaction = transactionToDelete {
                        deleteTransaction(transaction)
                    }
                    transactionToDelete = nil
                }
            } message: {
                Text("Are you sure you want to delete this transaction? This action cannot be undone.")
            }
        }
    }
    
    private var balanceCard: some View {
        TotalBalanceCard(
            balance: totalBalance,
            accounts: accounts,
            selectedAccounts: selectedAccounts
        ) {
            showingAccountPicker = true
        }
    }

    private func transactionList(showBalance: Bool) -> some View {
        let recent = filteredTransactions.prefix(100)
        let groups = Dictionary(grouping: recent) { Calendar.current.startOfDay(for: $0.date) }

        return List {
            if showBalance {
                balanceCard
                    .listRowSeparator(.hidden)
            }

            if transactions.isEmpty {
                EmptyTransactionView()
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
            } else {
                HStack {
                    Text("Recent Transactions")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        showingFilter = true
                    } label: {
                        Label("Filter Transactions", systemImage: hasActiveFilters
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                            .labelStyle(.iconOnly)
                            .font(.title2)
                    }
                    .buttonStyle(.borderless)
                    .tint(hasActiveFilters ? .blue : .secondary)
                }
                .listRowSeparator(.hidden)

                if recent.isEmpty {
                    ContentUnavailableView("No Matching Transactions", systemImage: "line.3.horizontal.decrease.circle")
                        .listRowSeparator(.hidden)
                }

                ForEach(groups.keys.sorted(by: >), id: \.self) { date in
                    Section {
                        ForEach(groups[date, default: []]) { transaction in
                            TransactionRow(transaction: transaction)
                                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedTransaction = transaction
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        transactionToDelete = transaction
                                        showingDeleteAlert = true
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        Text(dateLabel(for: date))
                            .font(.subheadline.weight(.semibold))
                            .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.inset)
    }

    private func deleteTransaction(_ transaction: Transactions) {
        withAnimation(.easeInOut(duration: 0.3)) {
            // Update account balances before deleting the transaction
            if let account = transaction.account {
                switch transaction.type {
                case .income:
                    account.balance -= transaction.amount
                case .expense:
                    account.balance += transaction.amount
                case .transfer:
                    account.balance += transaction.amount
                    if let toAccount = transaction.toAccount {
                        toAccount.balance -= transaction.amount
                        toAccount.modifiedAt = Date()
                    }
                }
                account.modifiedAt = Date()
            }
            
            modelContext.delete(transaction)
            
            do {
                try modelContext.save()
            } catch {
                print("Error deleting transaction: \(error)")
            }
        }
    }
}

#Preview {
    DashboardView()
}
