class AddVisualizationJobStartedAtToTracks < ActiveRecord::Migration[8.1]
  def change
    add_column :tracks, :visualization_job_started_at, :datetime
  end
end
