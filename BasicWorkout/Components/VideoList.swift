import SwiftUI

struct VideoList: View {
    let videos: [Video]
    @State private var playing: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Videos")
                .font(.headline)

            if let playingId = playing {
                YouTubePlayer(id: playingId)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .id(playingId)
            }

            VStack(spacing: 8) {
                ForEach(videos) { video in
                    let isActive = playing == video.youtubeId
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            playing = isActive ? nil : video.youtubeId
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "play.rectangle.fill")
                                .font(.title2)
                                .foregroundStyle(isActive ? AppColors.accent : .secondary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(video.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(2)
                                Text(video.channel.trimmingCharacters(in: .whitespaces))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()
                        }
                        .padding(12)
                        .background(
                            isActive ? AppColors.accent.opacity(0.12) : AppColors.cardBackground,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("Videos play from YouTube’s privacy-enhanced player and only load when you tap one.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
