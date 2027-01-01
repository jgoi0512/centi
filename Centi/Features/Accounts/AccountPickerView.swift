//
//  AccountPickerView.swift
//  Centi
//
//  Created by Justin Goi on 6/9/2025.
//

import SwiftUI

struct AccountPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let accounts: [Account]
    @Binding var selectedAccounts: Set<UUID>
    
    @State private var tempSelectedAccounts: Set<UUID>
    
    init(accounts: [Account], selectedAccounts: Binding<Set<UUID>>) {
        self.accounts = accounts
        self._selectedAccounts = selectedAccounts
        self._tempSelectedAccounts = State(initialValue: selectedAccounts.wrappedValue.intersection(accounts.map(\.id)))
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Select Accounts") {
                    HStack {
                        Button(tempSelectedAccounts.isEmpty ? "Select All" : "Clear Selection") {
                            if tempSelectedAccounts.isEmpty {
                                tempSelectedAccounts = Set(accounts.map(\.id))
                            } else {
                                tempSelectedAccounts.removeAll()
                            }
                        }
                        .font(.caption)
                        .foregroundColor(.blue)
                        Spacer()
                    }
                    
                    ForEach(accounts, id: \.id) { account in
                        HStack {
                            Image(systemName: tempSelectedAccounts.contains(account.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(tempSelectedAccounts.contains(account.id) ? .blue : .gray)
                            
                            Image(systemName: account.icon)
                                .foregroundColor(Color(account.color))
                            
                            Text(account.name)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.1)) {
                                if tempSelectedAccounts.contains(account.id) {
                                    tempSelectedAccounts.remove(account.id)
                                } else {
                                    tempSelectedAccounts.insert(account.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filter by Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        selectedAccounts = tempSelectedAccounts
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}