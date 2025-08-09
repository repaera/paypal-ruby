# frozen_string_literal: true

require "test_helper"

class WebhookTest < Test::Unit::TestCase
  include TestHelpers

  def setup
    Paypal.reset!
    setup_paypal_configuration
    stub_paypal_auth
  end

  def teardown
    WebMock.reset!
  end

  def sample_webhook_headers
    {
      "PAYPAL-AUTH-ALGO" => "SHA256withRSA",
      "PAYPAL-TRANSMISSION-ID" => "46330d40-23d8-11ee-be56-0242ac120002",
      "PAYPAL-CERT-ID" => "cert_id_123",
      "PAYPAL-TRANSMISSION-SIG" => "signature_123",
      "PAYPAL-TRANSMISSION-TIME" => "2023-07-15T10:30:00Z"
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
        status: "PAID",
        detail: sample_invoice_data[:detail]
      }
    }.to_json
  end

  test "webhook verification successful" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "SUCCESS" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers)

    assert webhook.verify_signature
  end

  test "webhook verification fails with invalid signature" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "FAILURE" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers)

    assert_false webhook.verify_signature
  end

  test "webhook verification fails without webhook_id" do
    # Temporarily remove webhook_id from configuration
    original_webhook_id = Paypal.configuration.webhook_id
    Paypal.configuration.webhook_id = nil

    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers, nil)

    assert_false webhook.verify_signature

    # Restore original webhook_id
    Paypal.configuration.webhook_id = original_webhook_id
  end

  test "parse_event returns parsed JSON" do
    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers)
    event = webhook.parse_event

    assert_equal "WH-12345678-12345678", event[:id]
    assert_equal "INVOICING.INVOICE.PAID", event[:event_type]
    assert_equal "INV2-XXXX-XXXX-XXXX-XXXX", event[:resource][:id]
  end

  test "parse_event raises error with invalid JSON" do
    webhook = Paypal::Webhook.new("invalid json", sample_webhook_headers)

    assert_raise(Paypal::WebhookError) do
      webhook.parse_event
    end
  end

  test "event_type returns correct event type" do
    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers)

    assert_equal "INVOICING.INVOICE.PAID", webhook.event_type
  end

  test "invoice_id returns resource id" do
    webhook = Paypal::Webhook.new(sample_webhook_body, sample_webhook_headers)

    assert_equal "INV2-XXXX-XXXX-XXXX-XXXX", webhook.invoice_id
  end

  test "verify_and_process with valid webhook" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "SUCCESS" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    processed_event = nil
    event = Paypal::Webhook.verify_and_process(sample_webhook_body, sample_webhook_headers) do |event|
      processed_event = event
    end

    assert_equal "INVOICING.INVOICE.PAID", event[:event_type]
    assert_equal event, processed_event
  end

  test "verify_and_process raises error with invalid webhook" do
    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/verify-webhook-signature")
      .to_return(
        status: 200,
        body: { verification_status: "FAILURE" }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    assert_raise(Paypal::WebhookError) do
      Paypal::Webhook.verify_and_process(sample_webhook_body, sample_webhook_headers)
    end
  end

  test "create_webhook" do
    webhook_response = {
      id: "WH-12345678",
      url: "https://example.com/webhooks",
      event_types: [
        { name: "INVOICING.INVOICE.PAID" },
        { name: "INVOICING.INVOICE.CANCELLED" }
      ]
    }

    stub_request(:post, "https://api.sandbox.paypal.com/v1/notifications/webhooks")
      .with(body: hash_including({
                                   "url" => "https://example.com/webhooks",
                                   "event_types" => [
                                     { "name" => "INVOICING.INVOICE.PAID" },
                                     { "name" => "INVOICING.INVOICE.CANCELLED" }
                                   ]
                                 }))
      .to_return(
        status: 201,
        body: webhook_response.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    result = Paypal::Webhook.create_webhook(
      "https://example.com/webhooks",
      ["INVOICING.INVOICE.PAID", "INVOICING.INVOICE.CANCELLED"]
    )

    assert_equal "WH-12345678", result["id"]
    assert_equal "https://example.com/webhooks", result["url"]
  end

  test "list_webhooks" do
    webhooks_response = {
      webhooks: [
        { id: "WH-1", url: "https://example.com/webhook1" },
        { id: "WH-2", url: "https://example.com/webhook2" }
      ]
    }

    stub_request(:get, "https://api.sandbox.paypal.com/v1/notifications/webhooks")
      .to_return(
        status: 200,
        body: webhooks_response.to_json,
        headers: { "Content-Type" => "application/json" }
      )

    result = Paypal::Webhook.list_webhooks

    assert_equal 2, result["webhooks"].length
  end

  test "delete_webhook" do
    stub_request(:delete, "https://api.sandbox.paypal.com/v1/notifications/webhooks/WH-123")
      .to_return(status: 204)

    result = Paypal::Webhook.delete_webhook("WH-123")

    assert result
  end
end
