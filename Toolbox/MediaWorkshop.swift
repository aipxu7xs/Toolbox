import SwiftUI

// ============================================================
// 视频与媒体工坊：五个标签，各自带完整流程
// 转 MP4 用的是 ConversionStore 那套任务队列
// ============================================================

enum MediaTab: String, CaseIterable, Identifiable {
    case mp4, audio, gif, ringtone, live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mp4:      return "转 MP4"
        case .audio:    return "提音频"
        case .gif:      return "转 GIF"
        case .ringtone: return "做铃声"
        case .live:     return "实况照片"
        }
    }
}

struct MediaWorkshopView: View {
    @State private var tab: MediaTab = .mp4

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                tabBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case .mp4:      VideoConvertToolView()
                        case .audio:    AudioExtractToolView()
                        case .gif:      GifToolView()
                        case .ringtone: RingtoneToolView()
                        case .live:     LivePhotoToolView()
                        }
                    }
                    .padding(.horizontal, Theme.pageMargin)
                    .padding(.top, 12)
                    .padding(.bottom, 40)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .navigationTitle("视频与媒体")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MediaTab.allCases) { item in
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { tab = item }
                    } label: {
                        Text(item.title)
                            .font(.footnote)
                            .fontWeight(tab == item ? .semibold : .regular)
                            .foregroundStyle(tab == item ? Theme.onAccent : Theme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(tab == item ? Theme.accent : Theme.surface1)
                            .overlay(
                                Capsule().stroke(tab == item ? Color.clear : Theme.cardStroke, lineWidth: 1)
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.vertical, 8)
        }
        .scrollClipDisabled()
    }
}
