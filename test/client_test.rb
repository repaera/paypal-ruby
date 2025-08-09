# frozen_string_literal: true

require "test_helper"

class ClientTest < Test::Unit::TestCase
  include TestHelpers

  def setup
    Paypal.reset!
    setup_paypal_configuration
    @client = Paypal.client
  end

  def teardown
    WebMock.reset!
  end

  test "client raises error without client_id" do
    Paypal.configure { |config| config.client_id = nil }

    assert_raise(Paypal::ConfigurationError) do
      Paypal::Client.new(Paypal.configuration)
    end
  end

  test "client raises error without client_secret" do
    Paypal.configure { |config| config.client_secret = nil }

    assert_raise(Paypal::ConfigurationError) do
      Paypal::Client.new(Paypal.configuration)
    end
  end

  test "get_access_token retrieves and caches token" do
    stub_paypal_auth

    token = @client.get_access_token
    assert_equal "test_access_token", token

    # Should not make another request
    token2 = @client.get_access_token
    assert_equal token, token2
  end

  test "get_access_token handles authentication error" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/oauth2/token")
      .to_return(status: 401, body: { error: "invalid_client" }.to_json)

    assert_raise(Paypal::APIError) do
      @client.get_access_token
    end
  end

  test "make_request includes proper headers" do
    stub_paypal_auth

    stub_request(:get, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
      .with(headers: {
              "Accept" => "application/json",
              "Authorization" => "Bearer test_access_token",
              "Content-Type" => "application/json"
            })
      .to_return(status: 200, body: { invoices: [] }.to_json)

    @client.get("/v2/invoicing/invoices")
  end

  test "handles API error responses" do
    stub_paypal_auth

    stub_request(:post, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
      .to_return(
        status: 400,
        body: { message: "Invalid request" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raise(Paypal::APIError) do
      @client.post("/v2/invoicing/invoices", {})
    end
  end

  test "handles server error responses" do
    stub_paypal_auth

    stub_request(:get, "https://api.sandbox.paypal.com/v2/invoicing/invoices")
      .to_return(status: 500, body: "Internal Server Error")

    assert_raise(Paypal::APIError) do
      @client.get("/v2/invoicing/invoices")
    end
  end
end
