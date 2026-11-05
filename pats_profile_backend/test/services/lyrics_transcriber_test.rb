require "test_helper"

class LyricsTranscriberTest < ActiveSupport::TestCase
  test "drops segments that are unlikely to be speech" do
    output = {
      "transcription" => "hello world thank you",
      "segments" => [
        { "text" => " hello world ", "no_speech_prob" => 0.1 },
        { "text" => " thank you ", "no_speech_prob" => 0.9 }
      ]
    }

    assert_equal "hello world", LyricsTranscriber.extract_lyrics(output)
  end

  test "falls back to the transcription when there are no segments" do
    assert_equal "hello", LyricsTranscriber.extract_lyrics("transcription" => " hello ")
  end

  test "keeps existing lyrics without transcribing" do
    track = tracks(:one)
    track.update!(lyrics: "corrected by hand")

    assert_equal "corrected by hand", LyricsTranscriber.lyrics_for(track)
  end

  test "keeps a stored empty result without transcribing" do
    track = tracks(:one)
    track.update!(lyrics: "")

    assert_equal "", LyricsTranscriber.lyrics_for(track)
  end

  test "returns no lyrics for a track without audio" do
    assert_equal "", LyricsTranscriber.lyrics_for(tracks(:two))
    assert_nil tracks(:two).reload.lyrics
  end
end
