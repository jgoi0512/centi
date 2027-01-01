//
//  TotalBalanceCard.swift
//  Centi
//
//  Created by Justin Goi on 4/9/2025.
//

import SwiftUI

struct TotalBalanceCard: View {
    let balance: Double
    let accounts: [Account]
    let selectedAccounts: Set<UUID>
    let selectAccounts: () -> Void
    @StateObject private var currencyManager = CurrencyManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Total Balance")
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            Text(currencyManager.formatAmount(balance))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
                .contentTransition(.numericText(value: balance))
                .animation(.easeInOut(duration: 0.8), value: balance)
            
            Button(action: selectAccounts) {
                HStack {
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(.blue)
                    
                    Text(accountFilterText)
                        .font(.caption)
                        .foregroundColor(.primary)
                    
                    Spacer()
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(25)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.5), Color.clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
        )
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 5)
    }
    
    private var accountFilterText: String {
        let matchingAccounts = accounts.filter { selectedAccounts.contains($0.id) }
        if matchingAccounts.isEmpty {
            return "All Accounts"
        } else if matchingAccounts.count == 1, let account = matchingAccounts.first {
            return account.name
        } else {
            return "\(matchingAccounts.count) Accounts"
        }
    }
}

#Preview {
    return TotalBalanceCard(
        balance: 0.1,
        accounts: [],
        selectedAccounts: []
    ) { }
}
