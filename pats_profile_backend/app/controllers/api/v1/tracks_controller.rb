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

        unless track.visualization_image.attached?
          image_data = ImageGenerator.generate(mood)
          track.visualization_image.attach(
            io: StringIO.new(image_data),
            filename: "visualization_#{track.id}.png",
            content_type: "image/png"
          )
        end

        image_url = track.visualization_image.attached? ? url_for(track.visualization_image) : nil
        render json: mood.merge("image_url" => image_url)
      rescue ActiveRecord::RecordNotFound
        render json: { error: "Track not found" }, status: :not_found
      rescue StandardError => e
        Rails.logger.error "Mood/image generation failed: #{e.message}"
        mood_data = track.mood_data.present? ? JSON.parse(track.mood_data) : {}
        render json: mood_data.merge("image_url" => nil, "error" => e.message)
      end
    end
  end
end
