# frozen_string_literal: true

require "test_helper"

class WebhookMiddlewareTest < Test::Unit::TestCase
  include TestHelpers
  include Rack::Test::Methods

  def setup
    Paypal.reset!
    setup_paypal_configuration
    stub_paypal_auth

    @app = lambda do |_env|
      [200, { "Content-Type" => "text/plain" }, ["App Response"]]
    end

    @handler_called = false
    @handler_event = nil
    @handler = lambda do |event|
      @handler_called = true
      @handler_event = event
    end

    @middleware = Paypal::WebhookMiddleware.new(@app, {
                                                  path: "/paypal/webhooks",
                                                  webhook_id: "test_webhook_id",
                                                  handler: @handler
                                                })
  end

  def app
    @middleware
  end

  def teardown
    WebMock.reset!
  end

  def sample_webhook_headers
    {
      "HTTP_PAYPAL_AUTH_ALGO" => "SHA256withRSA",
      "HTTP_PAYPAL_TRANSMISSION_ID" => "46330d40-23d8-11ee-be56-0242ac120002",
      "HTTP_PAYPAL_CERT_ID" => "cert_id_123",
      "HTTP_PAYPAL_TRANSMISSION_SIG" => "signature_123",
      "HTTP_PAYPAL_TRANSMISSION_TIME" => "2023-07-15T10:30:00Z"
    }
  end

  def sample_webhook_body
    {
      id: "WH-12345678-12345678",
      event_version: "1.0",
      create_time: "2023-07-15T10:30:00.000Z",
      resource_type: "invoice",
      event_type: "INVOICING.INVOICE.PAID",
      summary: "Invoice was paid",
      resource: {
        id: "INV2-XXXX-XXXX-XXXX-XXXX",
        status: "PAID"
      }
    }.to_json
  end

  test "processes webhook request successfully" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "SUCCESS" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    post "/paypal/webhooks", sample_webhook_body, sample_webhook_headers

    assert_equal 200, last_response.status
    assert_includes last_response.body, "success"
    assert @handler_called
    assert_equal "INVOICING.INVOICE.PAID", @handler_event[:event_type]
  end

  test "rejects webhook with invalid signature" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "FAILURE" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    post "/paypal/webhooks", sample_webhook_body, sample_webhook_headers

    assert_equal 400, last_response.status
    assert_includes last_response.body, "Invalid webhook signature"
    assert_false @handler_called
  end

  test "passes through non-webhook requests" do
    get "/other/path"

    assert_equal 200, last_response.status
    assert_equal "App Response", last_response.body
    assert_false @handler_called
  end

  test "handles webhook processing errors gracefully" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(status: 500)

    post "/paypal/webhooks", sample_webhook_body, sample_webhook_headers

    assert_equal 500, last_response.status
    assert_includes last_response.body, "Internal server error"
  end

  test "only processes POST requests to webhook path" do
    get "/paypal/webhooks"

    assert_equal 200, last_response.status
    assert_equal "App Response", last_response.body
    assert_false @handler_called
  end
end
