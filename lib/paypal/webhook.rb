# frozen_string_literal: true

require "openssl"
require "json"

module Paypal
  class Webhook
    attr_reader :event_body, :headers, :webhook_id

    def initialize(event_body, headers, webhook_id = nil)
      @event_body = event_body
      @headers = headers.transform_keys(&:upcase)
      @webhook_id = webhook_id || Paypal.configuration.webhook_id
    end

    class << self
      def verify_and_process(event_body, headers, webhook_id = nil)
        webhook = new(event_body, headers, webhook_id)

        raise WebhookError, "Invalid webhook signature" unless webhook.verify_signature

        event = webhook.parse_event
        yield(event) if block_given?
        event
      end

      def create_webhook(url, events = default_events)
        payload = {
          url: url,
          event_types: events.map { |event| { name: event } }
        }

        response = Paypal.client.post("/v1/notifications/webhooks", payload)
        response.parsed_response
      end

      def list_webhooks
        response = Paypal.client.get("/v1/notifications/webhooks")
        response.parsed_response
      end

      def delete_webhook(webhook_id)
        Paypal.client.delete("/v1/notifications/webhooks/#{webhook_id}")
        true
      end

      private

      def default_events
        [
          "INVOICING.INVOICE.PAID",
          "INVOICING.INVOICE.CANCELLED",
          "INVOICING.INVOICE.REFUNDED",
          "INVOICING.INVOICE.CREATED",
          "INVOICING.INVOICE.UPDATED"
        ]
      end
    end

    def verify_signature
      return false unless webhook_id && !webhook_id.empty?

      begin
        response = Paypal.client.post("/v1/notifications/verify-webhook-signature", {
                                        auth_algo: headers["PAYPAL-AUTH-ALGO"],
                                        cert_id: headers["PAYPAL-CERT-ID"],
                                        transmission_id: headers["PAYPAL-TRANSMISSION-ID"],
                                        transmission_sig: headers["PAYPAL-TRANSMISSION-SIG"],
                                        transmission_time: headers["PAYPAL-TRANSMISSION-TIME"],
                                        webhook_id: webhook_id,
                                        webhook_event: JSON.parse(event_body)
                                      })

        response.parsed_response["verification_status"] == "SUCCESS"
      rescue APIError => e
        # Re-raise API errors to let the middleware handle them appropriately
        raise e
      rescue StandardError => e
        raise WebhookError, "Failed to verify webhook signature: #{e.message}"
      end
    end

    def parse_event
      JSON.parse(event_body).with_indifferent_access
    rescue JSON::ParserError => e
      raise WebhookError, "Invalid JSON in webhook body: #{e.message}"
    end

    def event_type
      parse_event[:event_type]
    end

    def resource_type
      parse_event[:resource_type]
    end

    def invoice_id
      parse_event.dig(:resource, :id)
    end

    def invoice_data
      parse_event[:resource]
    end
  end

  # Rack middleware for handling PayPal webhooks
  class WebhookMiddleware
    def initialize(app, options = {})
      @app = app
      @path = options[:path] || "/paypal/webhooks"
      @webhook_id = options[:webhook_id]
      @handler = options[:handler]
    end

    def call(env)
      request = Rack::Request.new(env)

      if webhook_request?(request)
        handle_webhook(request)
      else
        @app.call(env)
      end
    end

    private

    def webhook_request?(request)
      request.path == @path && request.post?
    end

    def handle_webhook(request)
      Webhook.verify_and_process(
        request.body.read,
        request.env.select { |k, _| k.start_with?("HTTP_PAYPAL") },
        @webhook_id
      ) do |event|
        @handler&.call(event)
      end

      [200, { "Content-Type" => "application/json" }, [{ status: "success" }.to_json]]
    rescue WebhookError => e
      [400, { "Content-Type" => "application/json" }, [{ error: e.message }.to_json]]
    rescue APIError
      [500, { "Content-Type" => "application/json" }, [{ error: "Internal server error" }.to_json]]
    rescue StandardError
      [500, { "Content-Type" => "application/json" }, [{ error: "Internal server error" }.to_json]]
    end
  end
end
