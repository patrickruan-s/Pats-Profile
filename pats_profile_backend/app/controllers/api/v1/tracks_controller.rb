module Api
  module V1
    class TracksController < ApplicationController
      def index
        tracks = Track.with_attached_audio.all
        render json: tracks.map { |track|
          {
            id: track.id,
            title: track.title,
            artist: track.artist,
            audio_url: track.audio.attached? ? url_for(track.audio) : nil
          }
        }
      end

      def mood
        track = Track.find(params[:id])

        if track.mood_data.blank?
          mood = MoodAnalyzer.analyze(track.title, track.artist)
          track.update!(mood_data: mood.to_json)
        else
          mood = JSON.parse(track.mood_data)
        end

        render json: mood
      rescue ActiveRecord::RecordNotFound
        render json: { error: "Track not found" }, status: :not_found
      rescue StandardError
        render json: { error: "Failed to analyze mood" }, status: :unprocessable_entity
      end
    end
  end
end
