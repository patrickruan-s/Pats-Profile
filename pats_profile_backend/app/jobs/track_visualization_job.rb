# Builds the mood from the track's lyrics, then the image that depends on the mood.
class TrackVisualizationJob < ApplicationJob
  queue_as :default

  def perform(track, regenerate_image: false)
    refresh_mood = track.mood_stale?

    if refresh_mood
      lyrics = track.lyrics.to_s
      mood = MoodAnalyzer.analyze(track.title, track.artist, lyrics)
      track.update!(mood_data: mood.merge("lyrics_analyzed" => lyrics.present?).to_json)
    end

    attach_image(track) if refresh_mood || regenerate_image || !track.visualization_image.attached?

    track.update!(visualization_job_started_at: nil)
  end

  private

  def attach_image(track)
    image_data = ImageGenerator.generate(JSON.parse(track.mood_data))
    track.visualization_image.attach(
      io: StringIO.new(image_data),
      filename: "visualization_#{track.id}.png",
      content_type: "image/png"
    )
  end
end
