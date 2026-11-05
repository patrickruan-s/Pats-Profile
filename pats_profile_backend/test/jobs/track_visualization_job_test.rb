require "test_helper"

class TrackVisualizationJobTest < ActiveJob::TestCase
  MOOD = { "theme" => "dreamy", "energy" => 0.2 }.freeze

  setup do
    @track = tracks(:one)
    @track.update!(visualization_job_started_at: Time.current)
    @analyzed = []
    @generated = 0
  end

  # Replaces the external-service calls for the duration of the block.
  def with_stubbed_services(image_error: nil)
    analyzed = @analyzed
    job_test = self
    originals = { analyze: MoodAnalyzer.method(:analyze), generate: ImageGenerator.method(:generate) }
    MoodAnalyzer.define_singleton_method(:analyze) { |title, artist, lyrics| analyzed << lyrics; MOOD }
    ImageGenerator.define_singleton_method(:generate) do |_mood|
      raise image_error if image_error
      job_test.instance_variable_set(:@generated, job_test.instance_variable_get(:@generated) + 1)
      "png"
    end
    yield
  ensure
    MoodAnalyzer.define_singleton_method(:analyze, originals[:analyze])
    ImageGenerator.define_singleton_method(:generate, originals[:generate])
  end

  test "builds the mood from the lyrics, attaches an image and clears the claim" do
    @track.update!(lyrics: "stored words")

    with_stubbed_services { TrackVisualizationJob.perform_now(@track) }

    @track.reload
    assert_equal [ "stored words" ], @analyzed
    assert_equal MOOD.merge("lyrics_analyzed" => true), JSON.parse(@track.mood_data)
    assert @track.visualization_image.attached?
    assert_nil @track.visualization_job_started_at
    assert_not @track.visualization_pending?
  end

  test "only generates the image when the mood is already current" do
    @track.update!(lyrics: "words", mood_data: MOOD.merge("lyrics_analyzed" => true).to_json)

    with_stubbed_services { TrackVisualizationJob.perform_now(@track) }

    assert_empty @analyzed
    assert_equal 1, @generated
  end

  test "regenerating replaces the image but keeps the mood and lyrics" do
    mood_data = MOOD.merge("lyrics_analyzed" => true).to_json
    @track.update!(lyrics: "words", mood_data: mood_data)
    @track.visualization_image.attach(io: StringIO.new("old"), filename: "old.png", content_type: "image/png")
    old_blob_id = @track.visualization_image.blob.id

    with_stubbed_services { TrackVisualizationJob.perform_now(@track, regenerate_image: true) }

    @track.reload
    assert_empty @analyzed
    assert_equal 1, @generated
    assert_not_equal old_blob_id, @track.visualization_image.blob.id
    assert_equal mood_data, @track.mood_data
    assert_equal "words", @track.lyrics
    assert_nil @track.visualization_job_started_at
  end

  test "a failed regeneration keeps the existing image" do
    @track.update!(lyrics: "words", mood_data: MOOD.merge("lyrics_analyzed" => true).to_json)
    @track.visualization_image.attach(io: StringIO.new("old"), filename: "old.png", content_type: "image/png")
    old_blob_id = @track.visualization_image.blob.id

    with_stubbed_services(image_error: RuntimeError.new("boom")) do
      assert_raises(RuntimeError) { TrackVisualizationJob.perform_now(@track, regenerate_image: true) }
    end

    assert_equal old_blob_id, @track.reload.visualization_image.blob.id
  end

  test "replaces a mood that predates the lyrics, along with its image" do
    @track.update!(lyrics: "stored words", mood_data: { "description" => "From the title." }.to_json)
    @track.visualization_image.attach(io: StringIO.new("old"), filename: "old.png", content_type: "image/png")

    with_stubbed_services { TrackVisualizationJob.perform_now(@track) }

    @track.reload
    assert_equal [ "stored words" ], @analyzed
    assert_equal "dreamy", JSON.parse(@track.mood_data)["theme"]
    assert_nil JSON.parse(@track.mood_data)["description"]
    assert_equal 1, @generated
    assert_not @track.mood_stale?
  end

  test "marks a mood from an empty transcription as not lyrics-based" do
    @track.update!(lyrics: "")

    with_stubbed_services { TrackVisualizationJob.perform_now(@track) }

    assert_equal false, JSON.parse(@track.reload.mood_data)["lyrics_analyzed"]
    assert_not @track.mood_stale?
  end

  test "keeps the claim when a step fails so polling cannot retry immediately" do
    @track.update!(lyrics: "words")

    with_stubbed_services(image_error: RuntimeError.new("boom")) do
      assert_raises(RuntimeError) { TrackVisualizationJob.perform_now(@track) }
    end

    assert @track.reload.visualization_job_started_at.present?
    assert_not @track.claim_visualization_job
  end
end
