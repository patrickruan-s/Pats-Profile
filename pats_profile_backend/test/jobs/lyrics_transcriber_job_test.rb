require "test_helper"

class LyricsTranscriberJobTest < ActiveJob::TestCase
  setup do
    @track = tracks(:one)
    @track.audio.attach(io: StringIO.new("audio"), filename: "a.mp3", content_type: "audio/mpeg")
    @transcribed = 0
    calls = -> { @transcribed += 1 }
    @original = LyricsTranscriber.method(:transcribe)
    LyricsTranscriber.define_singleton_method(:transcribe) { |_audio| calls.call; "new words" }
  end

  teardown { LyricsTranscriber.define_singleton_method(:transcribe, @original) }

  test "transcribes a track without lyrics and hands over to the visualization job" do
    @track.update!(visualization_job_started_at: 10.minutes.ago)

    assert_enqueued_with(job: TrackVisualizationJob, args: [ @track ]) do
      LyricsTranscriberJob.perform_now(@track)
    end

    @track.reload
    assert_equal 1, @transcribed
    assert_equal "new words", @track.lyrics
    assert_operator @track.visualization_job_started_at, :>, 1.minute.ago
  end

  test "does nothing when lyrics already exist" do
    @track.update!(lyrics: "existing words")

    assert_no_enqueued_jobs { LyricsTranscriberJob.perform_now(@track) }

    assert_equal 0, @transcribed
    assert_equal "existing words", @track.reload.lyrics
  end

  test "does nothing when a stored empty transcription exists" do
    @track.update!(lyrics: "")

    assert_no_enqueued_jobs { LyricsTranscriberJob.perform_now(@track) }

    assert_equal 0, @transcribed
  end
end
