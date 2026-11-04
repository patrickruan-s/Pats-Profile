class Track < ApplicationRecord
  has_one_attached :audio
  has_one_attached :visualization_image
end
