require "test_helper"

class Api::V1::TracksControllerMoodTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @track = tracks(:one)
    @track.audio.attach(io: StringIO.new("audio"), filename: "a.mp3", content_type: "audio/mpeg")
  end

  def attach_image(track)
    track.visualization_image.attach(io: StringIO.new("png"), filename: "v.png", content_type: "image/png")
  end

  test "returns the default mood and enqueues transcription when there are no lyrics" do
    assert_enqueued_with(job: LyricsTranscriberJob, args: [ @track ]) do
      get mood_api_v1_track_url(@track)
    end

    assert_response :success
    body = response.parsed_body
    assert body["pending"]
    assert_nil body["image_url"]
    assert_equal MoodAnalyzer::DEFAULT_MOOD["palette"], body["palette"]
    assert_nil body["theme"]
  end

  test "does not enqueue anything while a job is already running" do
    get mood_api_v1_track_url(@track)

    assert_no_enqueued_jobs { get mood_api_v1_track_url(@track) }
    assert response.parsed_body["pending"]
  end

  test "concurrent claims only succeed once" do
    other_copy = Track.find(@track.id)

    assert @track.claim_visualization_job
    assert_not other_copy.claim_visualization_job
  end

  test "never enqueues transcription when lyrics exist" do
    @track.update!(lyrics: "words")

    assert_no_enqueued_jobs(only: LyricsTranscriberJob) do
      assert_enqueued_with(job: TrackVisualizationJob, args: [ @track ]) do
        get mood_api_v1_track_url(@track)
      end
    end
  end

  test "never enqueues transcription when a stored empty transcription exists" do
    @track.update!(lyrics: "")

    assert_no_enqueued_jobs(only: LyricsTranscriberJob) { get mood_api_v1_track_url(@track) }
  end

  test "retries only after the cooldown when a job left its timestamp behind" do
    @track.update!(visualization_job_started_at: (Track::VISUALIZATION_JOB_RETRY_AFTER - 1.minute).ago)
    assert_no_enqueued_jobs { get mood_api_v1_track_url(@track) }

    @track.update!(visualization_job_started_at: (Track::VISUALIZATION_JOB_RETRY_AFTER + 1.minute).ago)
    assert_enqueued_jobs(1, only: LyricsTranscriberJob) { get mood_api_v1_track_url(@track) }
  end

  test "shows an existing mood while a job runs" do
    @track.update!(mood_data: { theme: "dreamy" }.to_json)

    get mood_api_v1_track_url(@track)

    assert_equal "dreamy", response.parsed_body["theme"]
    assert response.parsed_body["pending"]
  end

  test "returns the finished mood without enqueueing" do
    @track.update!(mood_data: { theme: "dreamy", lyrics_analyzed: true }.to_json, lyrics: "words")
    attach_image(@track)

    assert_no_enqueued_jobs { get mood_api_v1_track_url(@track) }

    body = response.parsed_body
    assert_not body["pending"]
    assert_equal "dreamy", body["theme"]
    assert body["image_url"].present?
  end

  test "rebuilds a mood that predates the lyrics without transcribing again" do
    @track.update!(mood_data: { theme: "dreamy" }.to_json, lyrics: "words")
    attach_image(@track)

    assert_no_enqueued_jobs(only: LyricsTranscriberJob) do
      assert_enqueued_jobs(1, only: TrackVisualizationJob) { get mood_api_v1_track_url(@track) }
    end

    assert response.parsed_body["pending"]
    assert_equal "dreamy", response.parsed_body["theme"]
  end

  test "does not re-analyze a track with no lyrics that already has a mood" do
    @track.update!(mood_data: { theme: "dreamy" }.to_json, lyrics: "")
    attach_image(@track)

    assert_no_enqueued_jobs { get mood_api_v1_track_url(@track) }
    assert_not response.parsed_body["pending"]
  end

  test "refresh enqueues a new image from the saved mood without transcribing" do
    @track.update!(mood_data: { theme: "dreamy", lyrics_analyzed: true }.to_json, lyrics: "words")
    attach_image(@track)

    assert_no_enqueued_jobs(only: LyricsTranscriberJob) do
      assert_enqueued_with(job: TrackVisualizationJob, args: [ @track, { regenerate_image: true } ]) do
        post refresh_image_api_v1_track_url(@track)
      end
    end
    assert_response :accepted

    get mood_api_v1_track_url(@track)
    assert response.parsed_body["pending"]
    assert response.parsed_body["image_url"].present?
  end

  test "refresh does not start a second job while one is running" do
    @track.update!(mood_data: { lyrics_analyzed: true }.to_json, lyrics: "words", visualization_job_started_at: 1.minute.ago)

    assert_no_enqueued_jobs { post refresh_image_api_v1_track_url(@track) }
    assert_response :accepted
  end

  test "refresh of a track without lyrics transcribes first" do
    assert_enqueued_with(job: LyricsTranscriberJob, args: [ @track ]) do
      post refresh_image_api_v1_track_url(@track)
    end
  end

  test "refresh returns 404 for an unknown track" do
    post refresh_image_api_v1_track_url(id: 0)
    assert_response :not_found
  end

  test "returns 404 for an unknown track" do
    get mood_api_v1_track_url(id: 0)
    assert_response :not_found
  end
end
