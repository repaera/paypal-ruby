# frozen_string_literal: true

require "test_helper"

class PaypalTest < Test::Unit::TestCase
  include TestHelpers

  def setup
    Paypal.reset!
    setup_paypal_configuration
  end

  def teardown
    WebMock.reset!
  end

  test "VERSION is defined" do
    assert do
      ::Paypal.const_defined?(:VERSION)
    end
  end

  test "configuration can be set and retrieved" do
    Paypal.configure do |config|
      config.client_id = "test_id"
      config.client_secret = "test_secret"
      config.sandbox = false
    end

    assert_equal "test_id", Paypal.configuration.client_id
    assert_equal "test_secret", Paypal.configuration.client_secret
    assert_equal false, Paypal.configuration.sandbox
    assert_equal "https://api.paypal.com", Paypal.configuration.base_url
  end

  test "sandbox configuration returns sandbox base URL" do
    Paypal.configure do |config|
      config.sandbox = true
    end

    assert_equal "https://api.sandbox.paypal.com", Paypal.configuration.base_url
  end

  test "configuration is valid with client credentials" do
    assert Paypal.configuration.valid?
  end

  test "configuration is invalid without client credentials" do
    Paypal.configure do |config|
      config.client_id = nil
      config.client_secret = nil
    end

    assert_false Paypal.configuration.valid?
  end

  test "client is created with configuration" do
    assert_instance_of Paypal::Client, Paypal.client
  end

  test "reset! clears configuration and client" do
    original_client = Paypal.client
    Paypal.reset!

    # Reset clears configuration, so we need to set it up again
    setup_paypal_configuration
    new_client = Paypal.client

    refute_same original_client, new_client
  end
end
