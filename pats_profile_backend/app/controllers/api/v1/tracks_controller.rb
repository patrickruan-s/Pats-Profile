module Api
  module V1
    class TracksController < ApplicationController
      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "Track not found" }, status: :not_found
      end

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
        pending = track.visualization_pending?
        track.enqueue_visualization_job if pending
        mood = track.mood_data.present? ? JSON.parse(track.mood_data) : MoodAnalyzer::DEFAULT_MOOD
        image_url = track.visualization_image.attached? ? url_for(track.visualization_image) : nil
        render json: mood.merge("image_url" => image_url, "pending" => pending)
      end

      def refresh_image
        Track.find(params[:id]).enqueue_image_refresh
        head :accepted
      end
    end
  end
end
