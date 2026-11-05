# Transcribes a track that has no lyrics yet, then hands over to TrackVisualizationJob.
class LyricsTranscriberJob < ApplicationJob
  queue_as :default

  def perform(track)
    return unless track.lyrics_pending?

    LyricsTranscriber.lyrics_for(track)

    # Keep the claim for the next job and give it a full window before it can be retried.
    track.update!(visualization_job_started_at: Time.current)
    TrackVisualizationJob.perform_later(track)
  end
end
