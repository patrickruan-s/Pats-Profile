namespace :tracks do
  desc "Clear cached moods and visualizer images so they regenerate; keeps lyrics"
  task reset_moods: :environment do
    Track.find_each do |track|
      track.visualization_image.purge if track.visualization_image.attached?
      track.update!(mood_data: nil, visualization_job_started_at: nil)
    end
    puts "Reset moods for #{Track.count} track(s)."
  end
end
