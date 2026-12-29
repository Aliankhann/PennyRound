class Portfolio < ApplicationRecord
  belongs_to :user
  has_many :sweeps, dependent: :restrict_with_exception
  has_many :holdings, dependent: :restrict_with_exception

  validates :name, presence: true
  validates :currency, inclusion: { in: [ "CAD" ] }
  validates :user_id, uniqueness: true
end
