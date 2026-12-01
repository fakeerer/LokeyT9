//
//  ContentView.swift
//  LokeyT9
//
//  宿主 App 主界面：设置页 + 键盘启用引导
//

import SwiftUI

struct ContentView: View {
    @State private var showOnboarding = false

    var body: some View {
        NavigationStack {
            SettingsView()
                .navigationTitle("LokeyT9 九键")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showOnboarding = true
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                    }
                }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView()
        }
        .onAppear {
            // 首次启动自动引导
            if !UserDefaults.standard.bool(forKey: "didShowOnboarding") {
                showOnboarding = true
                UserDefaults.standard.set(true, forKey: "didShowOnboarding")
            }
        }
    }
}

// MARK: - 启用引导

struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss

    private let steps: [(String, String)] = [
        ("1", "打开「设置」→「通用」→「键盘」→「键盘」"),
        ("2", "点「添加新键盘」→ 选择「LokeyT9」"),
        ("3", "点进「LokeyT9」→ 打开「允许完全访问」"),
        ("4", "在输入时点左下角地球键切换键盘"),
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(steps, id: \.0) { step in
                        HStack(alignment: .top, spacing: 12) {
                            Text(step.0)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.accentColor))
                            Text(step.1)
                                .font(.body)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("启用键盘")
                } footer: {
                    Text("「允许完全访问」用于本机 App Group 同步设置与用户词库，本键盘不联网。")
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("打开系统设置", systemImage: "gear")
                    }
                }
            }
            .navigationTitle("如何启用")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
