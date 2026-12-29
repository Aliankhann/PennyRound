Rails.application.routes.draw do
  root "dashboards#show"

  resource :session, only: %i[new create destroy]
  resource :registration, only: %i[new create]
  resources :transactions, only: %i[index new create] do
    post :refund, on: :member
  end
  resource :portfolio, only: :show
  resource :weekly_close, only: :create
  resource :estimate, only: :show
  resource :settings, only: %i[show update]

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check
end
