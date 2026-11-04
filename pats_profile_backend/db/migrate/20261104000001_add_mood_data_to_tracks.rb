class AddMoodDataToTracks < ActiveRecord::Migration[8.1]
  def change
    add_column :tracks, :mood_data, :text
  end
end
