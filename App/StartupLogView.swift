//
//  StartupLogView.swift
//  LokeyT9
//
//  显示键盘扩展的启动日志。
//
//  用途：键盘在真机上切不出来时，靠这个页面判断扩展执行到哪一步：
//    · 完全没有日志       → 扩展根本没有被加载（签名/权限问题）
//    · 停在 viewDidLoad    → 启动路径上某步卡死或崩溃
//    · 跑到 viewDidLoad.end → 启动成功，问题在布局或显示
//

import SwiftUI

struct StartupLogView: View {
    @State private var text: String = ""

    var body: some View {
        ScrollView {
            Text(text.isEmpty ? "加载中…" : text)
                .font(.system(.caption, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding()
        }
        .navigationTitle("启动日志")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    KLog.reset()
                    reload()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .onAppear { reload() }
    }

    private func reload() {
        text = KLog.read()
    }
}

#Preview {
    NavigationStack { StartupLogView() }
}
