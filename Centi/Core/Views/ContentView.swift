//
//  ContentView.swift
//  Centi
//
//  Created by Justin Goi on 30/7/2025.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Dashboard", systemImage: "house.fill") {
                DashboardView()
            }

            Tab("Categories", systemImage: "chart.pie.fill") {
                CategoriesView()
            }

            Tab("Accounts", systemImage: "creditcard.fill") {
                AccountsView()
            }

            Tab("Settings", systemImage: "gear") {
                SettingsView()
            }
        }
    }
}

#Preview {
    ContentView()
}
