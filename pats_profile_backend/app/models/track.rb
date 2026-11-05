class Track < ApplicationRecord
  VISUALIZATION_JOB_RETRY_AFTER = 15.minutes

  has_one_attached :audio
  has_one_attached :visualization_image

  def lyrics_pending?
    lyrics.nil? && audio.attached?
  end

  # True until mood_data reflects the track's lyrics. Moods saved before lyrics
  # were available don't have the "lyrics_analyzed" marker.
  def mood_stale?
    return true if mood_data.blank? || lyrics_pending?

    lyrics.present? && !JSON.parse(mood_data)["lyrics_analyzed"]
  end

  def visualization_pending?
    visualization_job_started_at.present? || mood_stale? || !visualization_image.attached?
  end

  # At most one job runs per track at a time, and transcription only runs when
  # the track has no lyrics.
  def enqueue_visualization_job
    return unless claim_visualization_job

    (lyrics_pending? ? LyricsTranscriberJob : TrackVisualizationJob).perform_later(self)
  end

  # Paints a new image from the saved mood. Does nothing if a job is already
  # running. A track still waiting on lyrics goes through the normal pipeline.
  def enqueue_image_refresh
    return unless claim_visualization_job

    if lyrics_pending?
      LyricsTranscriberJob.perform_later(self)
    else
      TrackVisualizationJob.perform_later(self, regenerate_image: true)
    end
  end

  # Atomically claims the right to enqueue the job. The timestamp is cleared on
  # success and left in place on failure, so polling can neither start duplicate
  # jobs nor retry a failing (paid) job until the cooldown has passed.
  def claim_visualization_job
    self.class
      .where(id: id)
      .where("visualization_job_started_at IS NULL OR visualization_job_started_at < ?", VISUALIZATION_JOB_RETRY_AFTER.ago)
      .update_all(visualization_job_started_at: Time.current) == 1
  end
end
