module RequestHelpers
  def sign_in(user)
    post session_path, params: { email_address: user.email_address, password: "password123" }
  end

  def page
    Nokogiri::HTML5(response.body)
  end
end

RSpec.configure { |config| config.include RequestHelpers, type: :request }
